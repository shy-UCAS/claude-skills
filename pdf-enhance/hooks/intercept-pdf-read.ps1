# PreToolUse hook: intercept Read tool calls on PDF files
# Redirects to pymupdf reader for reliable PDF text extraction.
# IMPORTANT: ASCII-only comments — PowerShell 5.1 chokes on non-ASCII in
# UTF-8-without-BOM scripts.
$in = [Console]::In.ReadToEnd() | ConvertFrom-Json

if ($in.tool_name -ne "Read") {
    exit 0
}

$filePath = $in.tool_input.file_path
if (-not $filePath) {
    exit 0
}

# Only intercept .pdf files (case-insensitive)
if ($filePath -notmatch '\.pdf$') {
    exit 0
}

# Locate the reader script (use pdf-enhance's own assets)
$scriptPath = Join-Path $PSScriptRoot "..\assets\read_pdf.py"
if (-not (Test-Path $scriptPath)) {
    # Script missing — let Read tool try anyway
    exit 0
}

# Use only the calling project's environment, never a skills-global fallback.
$pythonCmd = "python"
$taskCwd = if ($in.cwd) { [string]$in.cwd } else { (Get-Location).Path }
$taskDirectory = Get-Item -LiteralPath $taskCwd -ErrorAction SilentlyContinue
while ($null -ne $taskDirectory -and $taskDirectory.PSIsContainer) {
    $taskConfig = Join-Path $taskDirectory.FullName ".conda-env"
    if (Test-Path -LiteralPath $taskConfig -PathType Leaf) {
        $envName = (Get-Content -LiteralPath $taskConfig -Raw -Encoding UTF8).Trim()
        if ($envName -notmatch '^[A-Za-z0-9_][A-Za-z0-9_.-]*$') {
            Write-Error "Invalid project .conda-env; select a valid project environment first."
            exit 1
        }
        $pythonCmd = "conda run -n $envName --no-capture-output python"
        break
    }
    if (Test-Path -LiteralPath (Join-Path $taskDirectory.FullName '.git')) { break }
    $taskDirectory = $taskDirectory.Parent
}

Write-Host ""
Write-Host "============================================================"
Write-Host "  BLOCKED: Read tool has known issues with PDF files."
Write-Host "  Use pymupdf (fitz) reader instead."
Write-Host "============================================================"
Write-Host ""
Write-Host "Read the full PDF:"
Write-Host "  $pythonCmd `"$scriptPath`" `"$filePath`""
Write-Host ""
Write-Host "Read specific pages (e.g. pages 1-5):"
Write-Host "  $pythonCmd `"$scriptPath`" `"$filePath`" 1 5"
Write-Host ""
Write-Host "Show PDF metadata only:"
Write-Host "  $pythonCmd `"$scriptPath`" `"$filePath`" --info"
Write-Host ""
Write-Host "If pymupdf is not installed:"
Write-Host "  $pythonCmd -m pip install pymupdf"
Write-Host ""

exit 1
