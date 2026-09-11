$ErrorActionPreference = 'Stop'
$scriptUnderTest = Join-Path $PSScriptRoot '..\scripts\project_env.ps1'
$fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('project-conda-test-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($fixtureRoot) | Out-Null
function Assert-True($Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
function conda {
    $global:LASTEXITCODE = 0
    if ($args[0] -eq 'env') { return '{"envs":["C:/test-conda","C:/test-conda/envs/env-a","C:/test-conda/envs/env-b"]}' }
    if ($args[0] -eq 'info') { return 'C:/test-conda' }
    throw 'Unexpected Conda invocation'
}
try {
    $projectA = Join-Path $fixtureRoot 'project-a'
    $projectB = Join-Path $fixtureRoot 'project-b'
    foreach ($project in @($projectA,$projectB)) { [IO.Directory]::CreateDirectory($project) | Out-Null }
    $result = & $scriptUnderTest -Action Inspect -Project $projectA | ConvertFrom-Json
    Assert-True ($result.status -eq 'needs_selection') 'Missing project config should request selection'
    Assert-True (@(Get-ChildItem -LiteralPath $projectA -Force).Count -eq 0) 'Inspect must not write files'
    [IO.File]::WriteAllText((Join-Path $projectA 'AGENTS.md'), '# Existing rules: preserve me')
    & $scriptUnderTest -Action Set -Project $projectA -EnvironmentName 'env-a' | Out-Null
    & $scriptUnderTest -Action Set -Project $projectB -EnvironmentName 'env-b' | Out-Null
    $a = & $scriptUnderTest -Action Inspect -Project $projectA | ConvertFrom-Json
    $b = & $scriptUnderTest -Action Inspect -Project $projectB | ConvertFrom-Json
    Assert-True ($a.environment -eq 'env-a' -and $b.environment -eq 'env-b') 'Projects must keep separate environments'
    & $scriptUnderTest -Action Set -Project $projectA -EnvironmentName 'env-b' | Out-Null
    $rules = [IO.File]::ReadAllText((Join-Path $projectA 'AGENTS.md'))
    Assert-True ($rules.Contains('preserve me')) 'Existing rules must survive'
    Assert-True (([regex]::Matches($rules, '<!-- activate-conda-env:begin -->')).Count -eq 1) 'Set must be idempotent'
    $before = [IO.File]::ReadAllText((Join-Path $projectA '.conda-env'))
    $rejected = $false
    try { & $scriptUnderTest -Action Set -Project $projectA -EnvironmentName 'missing' | Out-Null } catch { $rejected = $true }
    Assert-True $rejected 'Missing environment must be rejected'
    Assert-True ([IO.File]::ReadAllText((Join-Path $projectA '.conda-env')) -eq $before) 'Rejected selection must preserve config'
    $child = Join-Path $projectA 'child'
    [IO.Directory]::CreateDirectory($child) | Out-Null
    Push-Location $child
    try { $inherited = & $scriptUnderTest -Action Inspect | ConvertFrom-Json } finally { Pop-Location }
    Assert-True ($inherited.project -eq $projectA) 'Subdirectory must locate project configuration'
    [IO.Directory]::CreateDirectory((Join-Path $child '.git')) | Out-Null
    Push-Location $child
    try { $nested = & $scriptUnderTest -Action Inspect | ConvertFrom-Json } finally { Pop-Location }
    Assert-True ($nested.status -eq 'needs_selection' -and $nested.project -eq $child) 'Nested repository must not borrow parent environment'
    $moved = Join-Path $fixtureRoot 'moved-project'
    # Source and destination are fixed children of the verified temporary fixture root.
    Assert-True ((Resolve-Path -LiteralPath $projectB).Path.StartsWith($fixtureRoot + '\')) 'Move source escapes fixture'
    Assert-True ([IO.Path]::GetFullPath($moved).StartsWith($fixtureRoot + '\')) 'Move target escapes fixture'
    Move-Item -LiteralPath $projectB -Destination $moved
    $relocated = & $scriptUnderTest -Action Inspect -Project $moved | ConvertFrom-Json
    Assert-True ($relocated.environment -eq 'env-b') 'Moving project must preserve environment name'
    Write-Output 'PASS: read-only discovery, project isolation, idempotent rules, invalid selection, subdirectory lookup, repository boundary, project relocation.'
} finally {
    $resolved = (Resolve-Path -LiteralPath $fixtureRoot).Path
    if ($resolved -eq [IO.Path]::GetFullPath($fixtureRoot) -and (Split-Path $resolved -Leaf).StartsWith('project-conda-test-')) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
