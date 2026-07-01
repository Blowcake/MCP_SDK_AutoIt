Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = (Get-Item (Join-Path $ScriptDir "..\..")).FullName
Push-Location $ProjectRoot

Write-Host "=== MCP Inspector Screenshot Automation ===" -ForegroundColor Cyan

# 1. Kill any active inspector processes
Write-Host "Terminating active Inspector processes..." -ForegroundColor Yellow
$processes = Get-Process -Name mcp_inspector_x64 -ErrorAction SilentlyContinue
if ($processes) {
    $processes | Stop-Process -Force
    Start-Sleep -Seconds 1
}

# 2. Build the latest Inspector (skipping slow integration tests)
Write-Host "Building latest Inspector binary..." -ForegroundColor Yellow
$env:MCP_SKIP_TESTS = "1"
$buildResult = & .\build.ps1
Remove-Item Env:MCP_SKIP_TESTS -ErrorAction SilentlyContinue
Write-Host $buildResult
$inspectorPath = Join-Path $ProjectRoot "bin\mcp_inspector_x64.exe"
if (-not (Test-Path $inspectorPath)) {
    Write-Error "Failed to locate compiled inspector binary at $inspectorPath"
    Pop-Location
    Exit 1
}

# 3. Execute screenshot script
Write-Host "Executing screenshot generation script..." -ForegroundColor Yellow
$autoItExe = "C:\Program Files (x86)\AutoIt3\AutoIt3_x64.exe"
if (-not (Test-Path $autoItExe)) {
    Write-Error "AutoIt3 interpreter not found at $autoItExe"
    Pop-Location
    Exit 1
}

$screenshotScript = Join-Path $ScriptDir "generate_screenshots.au3"
$process = Start-Process -FilePath $autoItExe -ArgumentList "`"$screenshotScript`"" -PassThru -NoNewWindow -Wait

if ($process.ExitCode -ne 0) {
    Write-Error "Screenshot automation failed with exit code $($process.ExitCode)."
    Pop-Location
    Exit 1
}

# 4. Verify output files
$outputDir = Join-Path $ProjectRoot "docs\inspector\screenshots"
$expectedScreens = @(
    "win32_inspector_main.png",
    "win32_security_warning.png",
    "win32_inspector_connected.png",
    "win32_inspector_expanded.png",
    "win32_inspector_tool_selected.png",
    "win32_inspector_tool_executed.png",
    "win32_inspector_logs_tab.png",
    "win32_inspector_session_editor.png",
    "win32_inspector_run_console.png",
    "win32_inspector_about.png"
)

Write-Host "Verifying generated screenshots in $outputDir..." -ForegroundColor Yellow
$allPassed = $true
$now = Get-Date

foreach ($screen in $expectedScreens) {
    $filePath = Join-Path $outputDir $screen
    if (-not (Test-Path $filePath)) {
        Write-Host "FAIL: Missing screenshot: $screen" -ForegroundColor Red
        $allPassed = $false
    } else {
        $lastWrite = (Get-Item $filePath).LastWriteTime
        $ageSeconds = ($now - $lastWrite).TotalSeconds
        if ($ageSeconds -gt 180) {
            Write-Host "FAIL: Screenshot $screen has old timestamp ($lastWrite)" -ForegroundColor Red
            $allPassed = $false
        } else {
            Write-Host "PASS: Verified $screen (Updated: $lastWrite)" -ForegroundColor Green
        }
    }
}

Pop-Location

if ($allPassed) {
    Write-Host "SUCCESS: All documentation screenshots have been updated!" -ForegroundColor Green
    Exit 0
} else {
    Write-Error "Some screenshots failed to verify."
    Exit 1
}


