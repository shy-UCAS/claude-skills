<#
.SYNOPSIS
    把 ~/.claude/skills（唯一编辑源）单向分发到 Codex / Antigravity，并镜像外部大仓。

.DESCRIPTION
    分发规则见仓库根目录 sync.json：
      targets          目标别名 -> 目录。~/.agents/skills 同时被 Codex 与 Antigravity 扫描，
                       所以默认只发往 agents；~/.codex/skills 只放 Codex 独有的技能
      default_targets  未命中 routes 的技能发往哪些目标
      routes           通配名 -> 目标列表（[] 表示不分发）
      external         外部大仓：上游独立克隆，只镜像其 skill 子目录；targets 可含 claude
                       （镜像回本仓库根目录，已 gitignore）；overrides/<name>.md 作为本地补丁注入

    安全机制：
      - 每个目标根目录有 .sync-state.json，记录本脚本管理的技能和上次写入时的内容指纹。
        未登记且与本仓库技能不同名的目录（Codex 的 .system、其他工具自装的技能）一律不碰。
      - 副本自上次同步后被改过（DRIFT）：跳过并提示，加 -Force 才覆盖。
      - 目标已有未登记的同名目录：内容一致直接接管；不一致报 CONFLICT，加 -Adopt 才接管。
        未登记、与本仓库技能同名、但不该出现在该目标的旧副本报 STALE，-Adopt 时移入回收站。
      - Junction / 符号链接、含 .git 的目录（上游仓库本体）一律拒绝写入或删除。
      - 本仓库技能逐文件全量复制再清理多余文件：robocopy 按"大小+时间戳"判断，
        会漏掉内容变了但大小和时间戳恰好相同的文件（已实测）。
      - 外部大仓按 HEAD + 子目录是否有改动 + 补丁指纹判断，未变化秒级跳过，变化时 robocopy /MIR。
      - 删除一律移入回收站。

.PARAMETER DryRun
    只报告，不写入。
.PARAMETER Force
    副本被改动过也覆盖（DRIFT），或删除被改动过的不再分发的副本。
.PARAMETER Adopt
    接管目标侧未登记、内容不同的同名目录（CONFLICT），并清理不该存在的旧副本（STALE）。
.PARAMETER SkipLint
    跳过 tools/lint_skills.py 检查。
.PARAMETER Quiet
    只输出有变化或有问题的条目（git hook 使用）。

.EXAMPLE
    .\tools\sync-skills.ps1 -DryRun
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$Force,
    [switch]$Adopt,
    [switch]$SkipLint,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
$Root      = Split-Path -Parent $PSScriptRoot
$cfg       = Get-Content -LiteralPath (Join-Path $Root 'sync.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$Utf8      = New-Object System.Text.UTF8Encoding($false)
$StateFile = '.sync-state.json'
$Anchor    = '> **Local Overrides**: 本机补充规则见 [LOCAL_OVERRIDES.md](./LOCAL_OVERRIDES.md)，执行前先读。'
$script:problems = 0
$script:changes  = 0

# ---------------------------------------------------------------- 工具函数

function Expand-HomePath([string]$p) {
    if ($p.StartsWith('~')) { return Join-Path $HOME $p.Substring(1).TrimStart('/', '\') }
    return $p
}

function Write-Status([string]$status, [string]$target, [string]$name, [string]$note = '') {
    if ($status -in 'DRIFT', 'CONFLICT', 'STALE', 'REFUSE', 'ERROR') { $script:problems++ }
    elseif ($status -notin 'OK', 'SKIP') { $script:changes++ }
    if ($Quiet -and $status -in 'OK', 'SKIP') { return }
    $color = switch ($status) {
        { $_ -in 'NEW', 'UPDATE', 'ADOPT', 'MIRROR', 'CLONE' } { 'Green'; break }
        { $_ -in 'REMOVE', 'PRUNE', 'CLEAN' }                  { 'Cyan'; break }
        { $_ -in 'DRIFT', 'CONFLICT', 'STALE', 'REFUSE', 'ERROR' } { 'Red'; break }
        default { 'DarkGray' }
    }
    $line = '  [{0,-8}] {1,-8} {2}' -f $status, $target, $name
    if ($DryRun -and $status -notin 'OK', 'SKIP') { $note = ('dry-run ' + $note).Trim() }
    if ($note) { $line += "  ($note)" }
    Write-Host $line -ForegroundColor $color
}

# 技能目录的内容指纹：忽略 .git（submodule 指针 / 版本库）与 __pycache__
function Get-SkillHash([string]$Path) {
    $lines = @(Get-ChildItem -LiteralPath $Path -Recurse -File -Force |
        Where-Object { $_.Name -ne '.git' -and $_.FullName -notmatch '\\\.git\\' -and $_.FullName -notmatch '\\__pycache__\\' } |
        ForEach-Object {
            '{0}|{1}' -f $_.FullName.Substring($Path.Length).TrimStart('\'), (Get-FileHash -LiteralPath $_.FullName -Algorithm MD5).Hash
        } | Sort-Object)
    $md5 = [System.Security.Cryptography.MD5]::Create()
    try { return ([BitConverter]::ToString($md5.ComputeHash($Utf8.GetBytes($lines -join "`n")))).Replace('-', '') }
    finally { $md5.Dispose() }
}

function Test-GitPath([string]$Base, [string]$FullName) {
    $rel = $FullName.Substring($Base.Length).TrimStart('\')
    return ($rel -eq '.git') -or $rel.StartsWith('.git\')
}

function Test-IgnoredPath([string]$Base, [string]$FullName) {
    if (Test-GitPath $Base $FullName) { return $true }
    return (($FullName.Substring($Base.Length).TrimStart('\') -split '\\') -contains '__pycache__')
}

# 无条件全量复制，再清理目标侧多余文件与空目录
function Invoke-Mirror([string]$From, [string]$To) {
    if (-not (Test-Path -LiteralPath $To)) { New-Item -ItemType Directory -Force -Path $To | Out-Null }
    foreach ($f in (Get-ChildItem -LiteralPath $From -Recurse -File -Force)) {
        if (Test-IgnoredPath $From $f.FullName) { continue }
        $target = Join-Path $To $f.FullName.Substring($From.Length).TrimStart('\')
        $parent = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        Copy-Item -LiteralPath $f.FullName -Destination $target -Force
    }
    foreach ($f in (Get-ChildItem -LiteralPath $To -Recurse -File -Force)) {
        if (Test-GitPath $To $f.FullName) { continue }
        if (-not (Test-Path -LiteralPath (Join-Path $From $f.FullName.Substring($To.Length).TrimStart('\')))) {
            Remove-Item -LiteralPath $f.FullName -Force
        }
    }
    foreach ($d in (Get-ChildItem -LiteralPath $To -Recurse -Directory -Force |
                    Where-Object { -not (Test-GitPath $To $_.FullName) } |
                    Sort-Object { $_.FullName.Length } -Descending)) {
        if (-not (Get-ChildItem -LiteralPath $d.FullName -Force)) { Remove-Item -LiteralPath $d.FullName -Force }
    }
}

# 清掉目标侧的 Python 字节码缓存，返回清除的目录数
function Remove-BytecodeCache([string]$Path) {
    $dirs = @(Get-ChildItem -LiteralPath $Path -Recurse -Directory -Force -ErrorAction SilentlyContinue |
              Where-Object { $_.Name -eq '__pycache__' })
    if (-not $DryRun) { foreach ($d in $dirs) { try { [System.IO.Directory]::Delete($d.FullName, $true) } catch { } } }
    return $dirs.Count
}

function Remove-ToRecycleBin([string]$Path) {
    Add-Type -AssemblyName Microsoft.VisualBasic
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($Path, 'OnlyErrorDialogs', 'SendToRecycleBin')
}

# 拒绝触碰的目标目录：返回原因；可以处理时返回 $null
function Get-RefuseReason([string]$Dir) {
    $item = Get-Item -LiteralPath $Dir -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return '是 Junction/符号链接，请先手动移除链接' }
    if (Test-Path -LiteralPath (Join-Path $Dir '.git')) { return '含 .git，疑似上游仓库本体' }
    return $null
}

function Read-State([string]$Dir) {
    $h = @{}
    $f = Join-Path $Dir $StateFile
    if (Test-Path -LiteralPath $f) {
        $obj = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($p in $obj.skills.PSObject.Properties) { $h[$p.Name] = $p.Value }
    }
    return $h
}

function Save-State([string]$Dir, [hashtable]$Skills) {
    $ordered = [ordered]@{}
    foreach ($k in ($Skills.Keys | Sort-Object)) { $ordered[$k] = $Skills[$k] }
    $json = [ordered]@{ note = '由 ~/.claude/skills/tools/sync-skills.ps1 维护，勿手改'; skills = $ordered } |
        ConvertTo-Json -Depth 5
    [IO.File]::WriteAllText((Join-Path $Dir $StateFile), $json, $Utf8)
}

function Get-Route([string]$Name) {
    if ($cfg.routes) {
        foreach ($p in $cfg.routes.PSObject.Properties) { if ($Name -like $p.Name) { return , @($p.Value) } }
    }
    return , @($cfg.default_targets)
}

# 技能内 Markdown 的 ../<其他技能>/ 引用 = 依赖，必须发往同一目标
function Get-SkillDeps([IO.DirectoryInfo]$Skill) {
    $deps = @{}
    foreach ($md in (Get-ChildItem -LiteralPath $Skill.FullName -Recurse -File -Filter *.md -Force |
                     Where-Object { $_.FullName -notmatch '\\\.git\\' })) {
        $text = [IO.File]::ReadAllText($md.FullName)
        if (-not $text) { continue }
        foreach ($m in [regex]::Matches($text, '(?:\.\./)+[A-Za-z0-9_.-]+/')) {
            $full = [IO.Path]::GetFullPath((Join-Path $md.DirectoryName $m.Value)).TrimEnd('\')
            $leaf = Split-Path -Leaf $full
            if ((Split-Path -Parent $full) -eq $Root -and $leaf -ne $Skill.Name -and $leaf -in $localNames) { $deps[$leaf] = $true }
        }
    }
    return @($deps.Keys)
}

# 外部技能：把 overrides/<name>.md 复制为 LOCAL_OVERRIDES.md，并在 SKILL.md frontmatter 后注入锚点
function Add-Overrides([string]$Dst, [string]$Override) {
    if (-not (Test-Path -LiteralPath $Override)) { return }
    Copy-Item -LiteralPath $Override -Destination (Join-Path $Dst 'LOCAL_OVERRIDES.md') -Force
    $skill = Join-Path $Dst 'SKILL.md'
    $text  = [IO.File]::ReadAllText($skill)
    if ($text.Contains('LOCAL_OVERRIDES.md')) { return }
    $m = [regex]::Match($text, '\A---\r?\n.*?\r?\n---\r?\n', 'Singleline')
    if (-not $m.Success) { throw "无法定位 frontmatter: $skill" }
    [IO.File]::WriteAllText($skill, $text.Insert($m.Length, "`n$Anchor`n"), $Utf8)
}

# ---------------------------------------------------------------- 准备

$externals     = @(if ($cfg.external) { $cfg.external })
$externalNames = @($externals | ForEach-Object { $_.name })
$local         = @(Get-ChildItem -LiteralPath $Root -Directory -Force |
                   Where-Object { $_.Name -notin $externalNames -and (Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md')) } |
                   Sort-Object Name)
$localNames    = @($local | ForEach-Object { $_.Name })

$targets = [ordered]@{}
foreach ($p in $cfg.targets.PSObject.Properties) { $targets[$p.Name] = Expand-HomePath $p.Value }

if (-not $Quiet) {
    Write-Host "源   : $Root"
    foreach ($k in $targets.Keys) { Write-Host ("目标 : {0,-7} {1}" -f $k, $targets[$k]) }
    if ($DryRun) { Write-Host '模式 : DRY RUN（只报告，不写入）' -ForegroundColor Yellow }
    Write-Host ''
}

# 1) 技能规范检查
if (-not $SkipLint) {
    $py = Get-Command python -ErrorAction SilentlyContinue
    if (-not $py) { Write-Warning '未找到 python，跳过技能检查' }
    else {
        $lintArgs = @('-I', '-X', 'utf8', (Join-Path $PSScriptRoot 'lint_skills.py'), $Root) + @($externalNames | ForEach-Object { '--skip'; $_ })
        $prevEnc = [Console]::OutputEncoding
        try { [Console]::OutputEncoding = $Utf8; $out = & $py.Source @lintArgs 2>&1 }
        finally { [Console]::OutputEncoding = $prevEnc }
        if ($LASTEXITCODE -eq 3) { Write-Warning "技能检查不可用：$out" }
        elseif ($LASTEXITCODE -ne 0) { $out | ForEach-Object { Write-Host $_ -ForegroundColor Red }; throw '技能检查未通过：修复后重试，或加 -SkipLint' }
    }
}

# 2) 路由与依赖校验
$routes = @{}
foreach ($s in $local) {
    $routes[$s.Name] = Get-Route $s.Name
    foreach ($t in $routes[$s.Name]) { if (-not $targets.Contains($t)) { throw "sync.json 路由了未定义的目标 '$t'（$($s.Name)）" } }
}
foreach ($s in $local) {
    foreach ($d in (Get-SkillDeps $s)) {
        foreach ($t in $routes[$s.Name]) {
            if ($routes[$d] -notcontains $t) { throw "$($s.Name) 引用了 ../$d/，但 $d 没有发往 '$t'：请在 sync.json 里让两者同路由" }
        }
    }
}

# 3) 外部大仓：缺失则浅克隆，计算变化指纹
$extInfo = @{}
foreach ($e in $externals) {
    $dir = Expand-HomePath $e.dir
    if (-not (Test-Path -LiteralPath (Join-Path $dir '.git'))) {
        if ($DryRun) { Write-Status 'CLONE' 'external' $e.name "将浅克隆到 $dir"; continue }
        git clone --depth 1 $e.repo $dir
        if ($LASTEXITCODE) { throw "clone 失败: $($e.repo)" }
        Write-Status 'CLONE' 'external' $e.name $dir
    }
    $src = Join-Path $dir $e.subpath
    if (-not (Test-Path -LiteralPath (Join-Path $src 'SKILL.md'))) { throw "外部技能缺少 SKILL.md: $src" }
    $head  = (git -C $dir rev-parse HEAD).Trim()
    $dirty = @(git -C $dir status --porcelain -- $e.subpath)
    $ovr   = Join-Path $Root "overrides\$($e.name).md"
    $ovrHash = if (Test-Path -LiteralPath $ovr) { (Get-FileHash -LiteralPath $ovr -Algorithm MD5).Hash } else { '' }
    # 上游子目录有未提交改动时无法用 HEAD 判断内容，每次都重新镜像
    $key = if ($dirty.Count) { "dirty-$([DateTime]::UtcNow.Ticks)" } else { "$head|$ovrHash" }
    if ($dirty.Count -and -not $Quiet) { Write-Warning "$($e.name) 上游 $($e.subpath) 有未提交改动，每次都会重新镜像；本地改动请放到 overrides/" }
    $extInfo[$e.name] = @{ src = $src; key = $key; ovr = $ovr }
}

# 4) 逐个目标分发
$allTargets = [ordered]@{}
foreach ($k in $targets.Keys) { $allTargets[$k] = $targets[$k] }
if (@($externals | Where-Object { $_.targets -contains 'claude' }).Count) { $allTargets['claude'] = $Root }

$srcHash = @{}
foreach ($s in $local) { $srcHash[$s.Name] = Get-SkillHash $s.FullName }

foreach ($t in $allTargets.Keys) {
    $tdir = $allTargets[$t]
    if (-not (Test-Path -LiteralPath $tdir)) {
        if ($DryRun) { Write-Host "  (将创建目录 $tdir)" -ForegroundColor DarkGray }
        else { New-Item -ItemType Directory -Force -Path $tdir | Out-Null }
    }
    $state     = Read-State $tdir
    $wantLocal = @(if ($t -ne 'claude') { $local | Where-Object { $routes[$_.Name] -contains $t } })
    $wantExt   = @($externals | Where-Object { $_.targets -contains $t })
    $wanted    = @($wantLocal | ForEach-Object { $_.Name }) + @($wantExt | ForEach-Object { $_.name })

    # 4a) 本仓库技能
    foreach ($s in $wantLocal) {
        $name = $s.Name; $dst = Join-Path $tdir $name; $entry = $state[$name]
        if (Test-Path -LiteralPath $dst) {
            $why = Get-RefuseReason $dst
            if ($why) { Write-Status 'REFUSE' $t $name $why; continue }
            $dstHash = Get-SkillHash $dst
            if ($dstHash -eq $srcHash[$name]) {
                $state[$name] = @{ kind = 'local'; hash = $dstHash }
                Write-Status ($(if (Remove-BytecodeCache $dst) { 'CLEAN' } else { 'OK' })) $t $name
                continue
            }
            if (-not $entry) {
                if (-not $Adopt) { Write-Status 'CONFLICT' $t $name '目标已有未登记且内容不同的同名目录；确认可覆盖后加 -Adopt'; continue }
                $status = 'ADOPT'
            }
            elseif ($dstHash -ne $entry.hash -and -not $Force) {
                Write-Status 'DRIFT' $t $name '副本自上次同步后被改过；先把改动搬回源目录，或加 -Force 覆盖'
                continue
            }
            else { $status = 'UPDATE' }
        }
        else { $status = 'NEW' }

        if ($DryRun) { Write-Status $status $t $name; continue }
        Invoke-Mirror $s.FullName $dst
        Remove-BytecodeCache $dst | Out-Null
        $after = Get-SkillHash $dst
        if ($after -ne $srcHash[$name]) { Write-Status 'ERROR' $t $name '复制后内容仍不一致'; continue }
        $state[$name] = @{ kind = 'local'; hash = $after }
        Write-Status $status $t $name
    }

    # 4b) 外部大仓
    foreach ($e in $wantExt) {
        $name = $e.name; $x = $extInfo[$name]; $dst = Join-Path $tdir $name; $entry = $state[$name]
        if (-not $x) { continue }   # dry-run 下尚未克隆
        if (Test-Path -LiteralPath $dst) {
            $why = Get-RefuseReason $dst
            if ($why) { Write-Status 'REFUSE' $t $name $why; continue }
            if ($entry -and $entry.key -eq $x.key) { Write-Status 'OK' $t $name; continue }
        }
        if ($DryRun) { Write-Status 'MIRROR' $t $name; continue }
        robocopy $x.src $dst /MIR /XD .git __pycache__ /XF *.pyc .env /MT:16 /R:1 /W:1 /NFL /NDL /NP /NJH /NJS | Out-Null
        if ($LASTEXITCODE -ge 8) { Write-Status 'ERROR' $t $name "robocopy 退出码 $LASTEXITCODE"; continue }
        Add-Overrides $dst $x.ovr
        $state[$name] = @{ kind = 'external'; key = $x.key }
        Write-Status 'MIRROR' $t $name
    }

    # 4c) 已登记但不再分发的技能
    foreach ($name in @($state.Keys)) {
        if ($name -in $wanted) { continue }
        $dst = Join-Path $tdir $name
        if (Test-Path -LiteralPath $dst) {
            $why = Get-RefuseReason $dst
            if ($why) { Write-Status 'REFUSE' $t $name $why; continue }
            $entry = $state[$name]
            if ($entry.kind -eq 'local' -and (Get-SkillHash $dst) -ne $entry.hash -and -not $Force) {
                Write-Status 'DRIFT' $t $name '已不再分发，但副本被改过，未删除；确认后加 -Force'
                continue
            }
            if ($DryRun) { Write-Status 'REMOVE' $t $name '移入回收站'; continue }
            Remove-ToRecycleBin $dst
            $note = '已移入回收站'
        }
        else { $note = '目录已不存在，注销登记' }
        if (-not $DryRun) { $state.Remove($name) }
        Write-Status 'REMOVE' $t $name $note
    }

    # 4d) 未登记、与本仓库技能同名、却不该出现在此目标的旧副本
    if ($t -ne 'claude') {
        foreach ($d in @(Get-ChildItem -LiteralPath $tdir -Directory -Force)) {
            $n = $d.Name
            if ($n -in $wanted -or $state.ContainsKey($n)) { continue }
            if ($n -notin $localNames -and $n -notin $externalNames) { continue }   # 其他工具自己的目录
            $why = Get-RefuseReason $d.FullName
            if ($why) { Write-Status 'SKIP' $t $n "同名但$why，不处理"; continue }
            if (-not $Adopt) { Write-Status 'STALE' $t $n '不该在此目标的旧副本；加 -Adopt 移入回收站'; continue }
            if ($DryRun) { Write-Status 'PRUNE' $t $n '移入回收站'; continue }
            Remove-ToRecycleBin $d.FullName
            Write-Status 'PRUNE' $t $n '已移入回收站'
        }
    }

    if (-not $DryRun) { Save-State $tdir $state }
}

# 5) 首次运行时启用仓库内的 git hooks（提交 / 拉取后自动同步）
$hooksPath = git -C $Root config --get core.hooksPath
if ($hooksPath -ne '.githooks') {
    if ($DryRun) { Write-Host '  (将设置 core.hooksPath = .githooks)' -ForegroundColor DarkGray }
    else { git -C $Root config core.hooksPath .githooks; Write-Host '已启用 .githooks：之后 commit / pull 会自动同步' -ForegroundColor Green }
}

if (-not $Quiet -or $script:problems -or $script:changes) {
    Write-Host ''
    Write-Host ("合计：变更 {0} / 待处理问题 {1}" -f $script:changes, $script:problems) -ForegroundColor $(if ($script:problems) { 'Red' } else { 'Green' })
}
if ($script:problems) { exit 1 }
