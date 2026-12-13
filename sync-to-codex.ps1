<#
.SYNOPSIS
    将 Claude 全局 skills 镜像同步到 Codex。

.DESCRIPTION
    ~/.claude/skills 是 git 仓库，作为唯一事实来源；
    ~/.codex/skills 是真实目录副本，需要显式同步，否则会各自漂移。

    同步规则：
      - Claude 侧有、Codex 侧没有的 skill  -> 新增
      - 两边内容不一致的 skill             -> 覆盖为 Claude 版本，并清除 Codex 侧多余文件
      - 两边内容一致的 skill               -> 跳过
      - 排除 .git 等版本控制产物
        （guizang-ppt-skill 是 submodule，其 .git 是指针文件，拷过去会破坏目标目录）
      - 不触碰 Codex 独有的 skill（如 ppt-master）和内置的 .system 目录

.PARAMETER Source
    Claude skills 目录，默认 ~/.claude/skills

.PARAMETER Destination
    Codex skills 目录，默认 ~/.codex/skills

.PARAMETER DryRun
    只报告差异，不做任何写入

.EXAMPLE
    .\sync-to-codex.ps1 -DryRun

    先看会改哪些，再决定是否执行。

.EXAMPLE
    .\sync-to-codex.ps1

    执行同步。
#>
[CmdletBinding()]
param(
    [string]$Source      = (Join-Path $env:USERPROFILE '.claude\skills'),
    [string]$Destination = (Join-Path $env:USERPROFILE '.codex\skills'),
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $Source))      { throw "源目录不存在: $Source" }
if (-not (Test-Path -LiteralPath $Destination)) { throw "目标目录不存在: $Destination" }
$Source      = (Resolve-Path -LiteralPath $Source).Path
$Destination = (Resolve-Path -LiteralPath $Destination).Path

# 不参与同步的目录：
#   .git / .claude —— 仓库自身，不是 skill
#   ppt-master     —— 外部大仓的本地镜像（已 gitignore）。Codex 侧同名目录是完整上游仓库，
#                     镜像过去会把仓库根下 skill 子目录以外的文件全部清掉，绝不能同步
$skipDirs = @('.git', '.claude', 'ppt-master')

# 计算一个 skill 目录的内容指纹，忽略 .git（submodule 指针 / 版本库）
function Get-SkillHash {
    param([Parameter(Mandatory)][string]$Path)
    $files = Get-ChildItem -LiteralPath $Path -Recurse -File -Force |
        Where-Object {
            $_.Name -ne '.git' -and
            $_.FullName -notmatch '\\\.git\\' -and
            $_.FullName -notmatch '\\__pycache__\\'
        }
    $lines = @($files | ForEach-Object {
        $rel = $_.FullName.Substring($Path.Length).TrimStart('\')
        '{0}|{1}' -f $rel, (Get-FileHash -LiteralPath $_.FullName -Algorithm MD5).Hash
    } | Sort-Object)
    $md5 = [System.Security.Cryptography.MD5]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes(($lines -join "`n"))
        return ([BitConverter]::ToString($md5.ComputeHash($bytes))).Replace('-', '')
    }
    finally { $md5.Dispose() }
}

# .git 是 submodule 指针文件或版本库目录，不参与同步
function Test-GitPath {
    param([string]$Base, [string]$FullName)
    $rel = $FullName.Substring($Base.Length).TrimStart('\')
    return ($rel -eq '.git') -or $rel.StartsWith('.git\')
}

# 不往 Codex 复制的内容：.git，以及 Python 字节码缓存 __pycache__（任意层级）。
# 只在"复制"阶段排除；"清理"阶段仍会处理它们，从而把目标侧已有的字节码删掉。
function Test-IgnoredPath {
    param([string]$Base, [string]$FullName)
    if (Test-GitPath -Base $Base -FullName $FullName) { return $true }
    $rel = $FullName.Substring($Base.Length).TrimStart('\')
    return (($rel -split '\\') -contains '__pycache__')
}

function Invoke-Mirror {
    param([string]$From, [string]$To)

    # 刻意不用 robocopy：它只按"大小 + 时间戳"判断差异，对"内容不同但大小和时间戳
    # 恰好相同"的文件会静默跳过（已实测，加 /IS 也无效）。同步工具漏文件是最糟的
    # 失败模式，所以这里做无条件全量复制，再清理目标侧多余的文件和空目录。
    if ($DryRun) {
        Write-Host "    (dry-run) 将镜像 $From -> $To" -ForegroundColor DarkGray
        return
    }

    if (-not (Test-Path -LiteralPath $To)) {
        New-Item -ItemType Directory -Force -Path $To | Out-Null
    }

    # 1) 无条件全量覆盖，保证内容与 Claude 侧逐字节一致
    foreach ($f in (Get-ChildItem -LiteralPath $From -Recurse -File -Force)) {
        if (Test-IgnoredPath -Base $From -FullName $f.FullName) { continue }
        $rel    = $f.FullName.Substring($From.Length).TrimStart('\')
        $target = Join-Path $To $rel
        $parent = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Force -Path $parent | Out-Null
        }
        Copy-Item -LiteralPath $f.FullName -Destination $target -Force
    }

    # 2) 清理目标侧多余文件（Claude 侧已删掉的）
    foreach ($f in (Get-ChildItem -LiteralPath $To -Recurse -File -Force)) {
        if (Test-GitPath -Base $To -FullName $f.FullName) { continue }
        $rel = $f.FullName.Substring($To.Length).TrimStart('\')
        if (-not (Test-Path -LiteralPath (Join-Path $From $rel))) {
            Remove-Item -LiteralPath $f.FullName -Force
        }
    }

    # 3) 清理目标侧空目录。按路径长度降序 = 由深到浅，
    #    保证子目录先于父目录处理（子路径必然比父路径长）
    foreach ($d in (Get-ChildItem -LiteralPath $To -Recurse -Directory -Force |
                    Where-Object { -not (Test-GitPath -Base $To -FullName $_.FullName) } |
                    Sort-Object { $_.FullName.Length } -Descending)) {
        if (-not (Get-ChildItem -LiteralPath $d.FullName -Force)) {
            Remove-Item -LiteralPath $d.FullName -Force
        }
    }
}

# 目标侧的 Python 字节码缓存要清掉。内容指纹忽略 __pycache__，所以一个
# 内容"已一致"的 skill 不会走镜像流程，得单独扫一遍，否则残留会一直留着。
# 返回清除的目录数。
function Remove-BytecodeCache {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return 0 }
    $dirs = @(Get-ChildItem -LiteralPath $Path -Recurse -Directory -Force -ErrorAction SilentlyContinue |
              Where-Object { $_.Name -eq '__pycache__' })
    if ($dirs.Count -eq 0) { return 0 }
    if ($DryRun) {
        Write-Host ("    (dry-run) 将清除 {0} 个 __pycache__" -f $dirs.Count) -ForegroundColor DarkGray
        return $dirs.Count
    }
    foreach ($d in $dirs) {
        try { [System.IO.Directory]::Delete($d.FullName, $true) } catch { }
    }
    return $dirs.Count
}

$skills = Get-ChildItem -LiteralPath $Source -Directory -Force |
    Where-Object { $_.Name -notin $skipDirs } |
    Sort-Object Name

Write-Host "源   : $Source"
Write-Host "目标 : $Destination"
if ($DryRun) { Write-Host '模式 : DRY RUN（只报告，不写入）' -ForegroundColor Yellow }
Write-Host ''

$results = foreach ($skill in $skills) {
    $target = Join-Path $Destination $skill.Name
    if (-not (Test-Path -LiteralPath $target)) {
        $status = 'NEW'
    }
    elseif ((Get-SkillHash $skill.FullName) -ne (Get-SkillHash $target)) {
        $status = 'UPDATE'
    }
    else {
        $status = 'OK'
    }

    if ($status -ne 'OK') { Invoke-Mirror $skill.FullName $target }

    $stripped = Remove-BytecodeCache $target
    if ($status -eq 'OK' -and $stripped -gt 0) { $status = 'CLEAN' }

    $color = switch ($status) {
        'NEW'    { 'Green' }
        'UPDATE' { 'Cyan' }
        'CLEAN'  { 'Yellow' }
        default  { 'DarkGray' }
    }
    Write-Host ("  [{0,-6}] {1}" -f $status, $skill.Name) -ForegroundColor $color

    [pscustomobject]@{ Skill = $skill.Name; Status = $status }
}

$codexOnly = Get-ChildItem -LiteralPath $Destination -Directory -Force |
    Where-Object { $_.Name -notin $skills.Name -and $_.Name -ne '.system' } |
    Select-Object -ExpandProperty Name

Write-Host ''
$new    = @($results | Where-Object Status -eq 'NEW').Count
$update = @($results | Where-Object Status -eq 'UPDATE').Count
$clean  = @($results | Where-Object Status -eq 'CLEAN').Count
$ok     = @($results | Where-Object Status -eq 'OK').Count
Write-Host ("合计: 新增 {0} / 更新 {1} / 清理字节码 {2} / 已一致 {3}" -f $new, $update, $clean, $ok)
if ($codexOnly) {
    Write-Host ("Codex 独有（本次未触碰）: {0}" -f ($codexOnly -join ', ')) -ForegroundColor DarkGray
}

if (-not $DryRun -and ($new + $update + $clean) -gt 0) {
    Write-Host ''
    Write-Host '复验一致性...' -ForegroundColor DarkGray
    $bad = @($skills | Where-Object {
        $t = Join-Path $Destination $_.Name
        -not (Test-Path -LiteralPath $t) -or (Get-SkillHash $_.FullName) -ne (Get-SkillHash $t)
    })
    if ($bad.Count -eq 0) {
        Write-Host '全部 skill 已与 Claude 侧一致。' -ForegroundColor Green
    }
    else {
        Write-Host ("仍不一致: {0}" -f (($bad | Select-Object -ExpandProperty Name) -join ', ')) -ForegroundColor Red
        exit 1
    }
}
