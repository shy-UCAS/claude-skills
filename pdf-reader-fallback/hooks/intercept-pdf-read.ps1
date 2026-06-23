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

# Locate the reader script
$scriptPath = Join-Path $env:USERPROFILE ".claude\skills\pdf-reader-fallback\assets\read_pdf.py"
if (-not (Test-Path $scriptPath)) {
    # Script missing — let Read tool try anyway
    exit 0
}

# Determine Python invocation: conda env or bare python
$pythonCmd = "python"
if (Test-Path ".conda-env") {
    $envName = (Get-Content ".conda-env" -Raw).Trim()
    $pythonCmd = "conda run -n $envName --no-capture-output python"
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
