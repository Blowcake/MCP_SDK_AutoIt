param (
    [Parameter(Position=0)]
    [ValidateSet("patch", "minor", "major", "set")]
    [string]$Type = "patch",

    [Parameter(Position=1)]
    [string]$ManualVersion = ""
)

$ErrorActionPreference = "Stop"
$projDir = $PSScriptRoot
$jsonPath = Join-Path $projDir "project.json"

if (-not (Test-Path $jsonPath)) {
    Write-Host "ERROR: project.json not found in $projDir." -ForegroundColor Red
    exit 1
}

$content = Get-Content $jsonPath -Raw
$config = $content | ConvertFrom-Json
$currentVersion = $config.version

if ([string]::IsNullOrWhiteSpace($currentVersion)) {
    $currentVersion = "1.0.0"
}

# Parse semantic version (X.Y.Z)
$rx = '^(\d+)\.(\d+)\.(\d+)$'
if ($currentVersion -notmatch $rx) {
    Write-Host "WARNING: Current version '$currentVersion' is not strictly X.Y.Z. Resetting to 1.0.0 to enforce SemVer." -ForegroundColor Yellow
    $major = 1; $minor = 0; $patch = 0
} else {
    $major = [int]$matches[1]
    $minor = [int]$matches[2]
    $patch = [int]$matches[3]
}

switch ($Type) {
    "patch" {
        $patch += 1
    }
    "minor" {
        $minor += 1
        $patch = 0
    }
    "major" {
        $major += 1
        $minor = 0
        $patch = 0
    }
    "set" {
        if ($ManualVersion -notmatch $rx) {
            Write-Host "ERROR: Manual version must be in X.Y.Z format (e.g. 2.1.0)" -ForegroundColor Red
            exit 1
        }
        $major = [int]$matches[1]
        $minor = [int]$matches[2]
        $patch = [int]$matches[3]
    }
}

$newVersion = "$major.$minor.$patch"
$config.version = $newVersion

# Write JSON natively keeping formatting
$jsonContent = $config | ConvertTo-Json -Depth 10
Set-Content -Path $jsonPath -Value $jsonContent

Write-Host "Version bumped successfully: " -NoNewline
Write-Host "$currentVersion " -ForegroundColor DarkGray -NoNewline
Write-Host "-> " -NoNewline
Write-Host "$newVersion" -ForegroundColor Green

Write-Host "`nRun " -NoNewline
Write-Host ".\build.ps1" -ForegroundColor Cyan -NoNewline
Write-Host " to automatically sync the codebase and compile the new binary."
