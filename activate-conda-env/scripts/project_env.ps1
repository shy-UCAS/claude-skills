param(
    [ValidateSet('Inspect', 'Set')][string]$Action = 'Inspect',
    [string]$Project,
    [string]$EnvironmentName
)
$ErrorActionPreference = 'Stop'

function Find-ProjectRoot([string]$ExplicitProject) {
    if ($ExplicitProject) {
        $resolved = (Resolve-Path -LiteralPath $ExplicitProject).Path
        if (-not (Test-Path -LiteralPath $resolved -PathType Container)) { throw 'Project must be a directory.' }
        return $resolved
    }
    $initial = (Get-Location).Path
    $current = Get-Item -LiteralPath $initial
    while ($null -ne $current) {
        if (Test-Path -LiteralPath (Join-Path $current.FullName '.conda-env') -PathType Leaf) { return $current.FullName }
        if (Test-Path -LiteralPath (Join-Path $current.FullName '.git')) { return $current.FullName }
        $current = $current.Parent
    }
    return $initial
}

function Read-Text([string]$Path) {
    # Strict UTF-8 first, then BOM-marked UTF-16, then the local legacy encoding.
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -ge 2 -and (($bytes[0] -eq 255 -and $bytes[1] -eq 254) -or ($bytes[0] -eq 254 -and $bytes[1] -eq 255))) {
        return [IO.File]::ReadAllText($Path)
    }
    try { return (New-Object Text.UTF8Encoding($false, $true)).GetString($bytes).TrimStart([char]0xFEFF) }
    catch { return [Text.Encoding]::Default.GetString($bytes) }
}

function Write-ProjectInstructions([string]$Path) {
    $begin = '<!-- activate-conda-env:begin -->'
    $end = '<!-- activate-conda-env:end -->'
    $block = @'
<!-- activate-conda-env:begin -->
## Project Python environment

Read `.conda-env` from this project root before running Python or installing packages.
The file contains this project's Conda environment name, not a global default.
Use `conda run -n <name> --no-capture-output python ...` and
`conda run -n <name> --no-capture-output python -m pip ...`.
Resolve the configuration before changing the command's working directory.
Never fall back to a skills installation directory or another project's environment.
If the file is missing, empty, or names an environment unavailable on this machine,
list local environments and ask the user to choose before environment-dependent work.
Do not silently switch to base or install into another interpreter.
<!-- activate-conda-env:end -->
'@
    $text = if (Test-Path -LiteralPath $Path) { Read-Text $Path } else { '' }
    $pattern = '(?s)' + [regex]::Escape($begin) + '.*?' + [regex]::Escape($end)
    if ($text.Contains($begin) -xor $text.Contains($end)) { throw "Incomplete managed block: $Path" }
    if ($text.Contains($begin)) {
        $replacement = $block
        $text = [regex]::Replace($text, $pattern, [Text.RegularExpressions.MatchEvaluator]{ param($match) $replacement })
    } else {
        $text = $text.TrimEnd() + "`n`n" + $block + "`n"
    }
    [IO.File]::WriteAllText($Path, $text.TrimStart("`r", "`n"), (New-Object Text.UTF8Encoding($false)))
}

$root = Find-ProjectRoot $Project
$configPath = Join-Path $root '.conda-env'
if ($Action -eq 'Inspect') {
    $name = if (Test-Path -LiteralPath $configPath -PathType Leaf) { (Read-Text $configPath).Trim() } else { '' }
    $status = if (-not $name) { 'needs_selection' } elseif ($name -notmatch '^[A-Za-z0-9_][A-Za-z0-9_.-]*$') { 'invalid_config' } else { 'configured' }
    @{ project = $root; config = $configPath; environment = $name; status = $status; environment_availability = 'not_checked' } | ConvertTo-Json
    return
}
if (-not $Project) { throw 'Set requires -Project with the confirmed project directory.' }
if ($EnvironmentName -notmatch '^[A-Za-z0-9_][A-Za-z0-9_.-]*$') { throw 'Use one Conda environment name, not a path or shell command.' }
if (-not (Get-Command conda -ErrorAction SilentlyContinue)) { throw 'Conda is unavailable; no project files were changed.' }
$envJson = conda env list --json
if ($LASTEXITCODE -ne 0) { throw 'Could not list Conda environments; no project files were changed.' }
$envData = ($envJson -join "`n") | ConvertFrom-Json
$basePrefix = (conda info --base | Select-Object -Last 1)
if ($LASTEXITCODE -ne 0 -or -not $basePrefix) { throw 'Could not identify the base environment.' }
$taskMatches = @($envData.envs | Where-Object {
    if ($EnvironmentName -eq 'base') { $_.TrimEnd([char[]]'\/') -eq $basePrefix.Trim().TrimEnd([char[]]'\/') }
    else { (Split-Path $_ -Leaf) -eq $EnvironmentName -and $_.TrimEnd([char[]]'\/') -ne $basePrefix.Trim().TrimEnd([char[]]'\/') }
})
if ($taskMatches.Count -ne 1) { throw 'Selected environment is missing or ambiguous on this machine; choose a valid name.' }
foreach ($file in @('AGENTS.md', 'CLAUDE.md')) {
    $path = Join-Path $root $file
    if (Test-Path -LiteralPath $path) {
        $text = Read-Text $path
        if ($text.Contains('<!-- activate-conda-env:begin -->') -xor $text.Contains('<!-- activate-conda-env:end -->')) { throw "Incomplete managed block: $path" }
    }
}
[IO.File]::WriteAllText($configPath, $EnvironmentName + "`n", (New-Object Text.UTF8Encoding($false)))
Write-ProjectInstructions (Join-Path $root 'AGENTS.md')
Write-ProjectInstructions (Join-Path $root 'CLAUDE.md')
@{ project = $root; config = $configPath; environment = $EnvironmentName; status = 'saved'; hook_installed = $false } | ConvertTo-Json
