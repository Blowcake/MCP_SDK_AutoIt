$ErrorActionPreference = "Stop"

$projectRoot = $PSScriptRoot
$projectJsonPath = Join-Path $projectRoot "project.json"

if (-not (Test-Path -LiteralPath $projectJsonPath)) {
    throw "project.json not found in $projectRoot"
}

$project = Get-Content -LiteralPath $projectJsonPath | ConvertFrom-Json
$projectName = if ($project.project_name) { [string]$project.project_name } else { "MCP_SDK_AutoIt" }
$version = if ($project.version) { [string]$project.version } else { throw "project.json is missing version" }

$distRoot = Join-Path $projectRoot "dist"
$publicRepo = Join-Path $distRoot "public_repo"
$releaseRoot = Join-Path $distRoot "release"
$stageRoot = Join-Path $releaseRoot "stage"

$sourceName = "$projectName-v$version-source"
$winName = "$projectName-v$version-win-x64"
$inspectorName = "$projectName-Inspector-v$version-win-x64"

Write-Host "Preparing release assets for $projectName v$version..." -ForegroundColor Cyan

if (-not (Test-Path -LiteralPath $publicRepo -PathType Container)) {
    Write-Host "Public repo export missing. Running prepare_public_repo.ps1..." -ForegroundColor Yellow
    & (Join-Path $projectRoot "prepare_public_repo.ps1")
}

if (Test-Path -LiteralPath $releaseRoot) {
    Remove-Item -LiteralPath $releaseRoot -Recurse -Force
}

New-Item -ItemType Directory -Path $releaseRoot -Force | Out-Null
New-Item -ItemType Directory -Path $stageRoot -Force | Out-Null

function Assert-File {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Required release file missing: $Path"
    }
}

function Copy-FileTo {
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$Destination
    )
    Assert-File $Source
    $dir = Split-Path -Parent $Destination
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    Copy-Item -LiteralPath $Source -Destination $Destination -Force
}

function Copy-TreeTo {
    param(
        [Parameter(Mandatory = $true)][string]$SourceDir,
        [Parameter(Mandatory = $true)][string]$DestinationDir,
        [string[]]$Include = @("*")
    )
    if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) {
        throw "Required release directory missing: $SourceDir"
    }
    Get-ChildItem -LiteralPath $SourceDir -Recurse -File -Force | ForEach-Object {
        $includeMatch = $false
        foreach ($pattern in $Include) {
            if ($_.Name -like $pattern) {
                $includeMatch = $true
                break
            }
        }
        if (-not $includeMatch) { return }

        $rel = $_.FullName.Substring($SourceDir.Length).TrimStart("\", "/")
        $dst = Join-Path $DestinationDir $rel
        $dstDir = Split-Path -Parent $dst
        if (-not (Test-Path -LiteralPath $dstDir)) {
            New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
        }
        Copy-Item -LiteralPath $_.FullName -Destination $dst -Force
    }
}

function New-ZipFromDirectory {
    param(
        [Parameter(Mandatory = $true)][string]$SourceDirectory,
        [Parameter(Mandatory = $true)][string]$ZipPath
    )
    if (Test-Path -LiteralPath $ZipPath) {
        Remove-Item -LiteralPath $ZipPath -Force
    }
    Compress-Archive -LiteralPath $SourceDirectory -DestinationPath $ZipPath -CompressionLevel Optimal
}

function Assert-NoForbiddenReleaseFiles {
    param([Parameter(Mandatory = $true)][string]$Directory)

    $forbidden = @(
        "\\docs_internal\\",
        "\\scratch\\",
        "\\.agents\\",
        "\\.tmp\\",
        "\\docs\\doxygen\\",
        "\\Logs\\",
        "\\Data\\last_session\.json$",
        "conformance-results",
        "inspector_run\.log$",
        ".*_test_x64\.exe$",
        "test_.*_x64\.exe$",
        "generate_screenshots_x64\.exe$",
        "task\.md$",
        "walkthrough\.md$",
        ("Co" + "dex" + "_.*\.md$"),
        "server_scenarios\.txt$",
        "runner_version\.txt$",
        "\.log$"
    )

    $violations = @()
    Get-ChildItem -LiteralPath $Directory -Recurse -Force | ForEach-Object {
        $rel = $_.FullName.Substring($Directory.Length).TrimStart("\", "/")
        foreach ($pattern in $forbidden) {
            if ($rel -match $pattern) {
                $violations += $rel
                break
            }
        }
    }

    if ($violations.Count -gt 0) {
        Write-Host "ERROR: Forbidden files found in release staging directory:" -ForegroundColor Red
        $violations | Sort-Object -Unique | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
        throw "Release packaging failed forbidden-file validation."
    }
}

# Source package from clean public export. Copy only working tree files, not the local Git database.
$sourceStage = Join-Path $stageRoot $sourceName
Get-ChildItem -LiteralPath $publicRepo -Recurse -File -Force | Where-Object {
    $_.FullName -notmatch "\\.git\\"
} | ForEach-Object {
    $rel = $_.FullName.Substring($publicRepo.Length).TrimStart("\", "/")
    $dst = Join-Path $sourceStage $rel
    $dstDir = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $dstDir)) {
        New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
    }
    Copy-Item -LiteralPath $_.FullName -Destination $dst -Force
}
Assert-NoForbiddenReleaseFiles $sourceStage
New-ZipFromDirectory $sourceStage (Join-Path $releaseRoot "$sourceName.zip")

# Full Windows x64 package.
$winStage = Join-Path $stageRoot $winName
New-Item -ItemType Directory -Path $winStage -Force | Out-Null

$publicBinaries = @(
    "mcp_inspector_x64.exe",
    "everything_server_x64.exe",
    "filesystem_server_x64.exe",
    "autoit_server_x64.exe"
)

foreach ($exe in $publicBinaries) {
    Copy-FileTo (Join-Path $projectRoot "bin\$exe") (Join-Path $winStage "bin\$exe")
}

Copy-FileTo (Join-Path $projectRoot "bin\Sessions\conformance_checks.json") (Join-Path $winStage "bin\Sessions\conformance_checks.json")
Copy-TreeTo (Join-Path $projectRoot "docs\inspector") (Join-Path $winStage "docs\inspector") -Include @("*.md", "*.png")
Copy-FileTo (Join-Path $projectRoot "docs\THIRD_PARTY_LICENSES.md") (Join-Path $winStage "docs\THIRD_PARTY_LICENSES.md")
Copy-FileTo (Join-Path $projectRoot "docs\CONFORMANCE_TESTING.md") (Join-Path $winStage "docs\CONFORMANCE_TESTING.md")
Copy-FileTo (Join-Path $projectRoot "docs\CONFORMANCE_TESTING_GUIDE.md") (Join-Path $winStage "docs\CONFORMANCE_TESTING_GUIDE.md")
Copy-TreeTo (Join-Path $projectRoot "servers") (Join-Path $winStage "servers") -Include @("README.md")
Copy-FileTo (Join-Path $projectRoot "README.md") (Join-Path $winStage "README.md")
Copy-FileTo (Join-Path $projectRoot "LICENSE") (Join-Path $winStage "LICENSE")
Copy-FileTo (Join-Path $projectRoot "CHANGELOG.md") (Join-Path $winStage "CHANGELOG.md")
Copy-FileTo (Join-Path $projectRoot "SECURITY.md") (Join-Path $winStage "SECURITY.md")
Assert-NoForbiddenReleaseFiles $winStage
New-ZipFromDirectory $winStage (Join-Path $releaseRoot "$winName.zip")

# Inspector-only Windows x64 package.
$inspectorStage = Join-Path $stageRoot $inspectorName
New-Item -ItemType Directory -Path $inspectorStage -Force | Out-Null

Copy-FileTo (Join-Path $projectRoot "bin\mcp_inspector_x64.exe") (Join-Path $inspectorStage "mcp_inspector_x64.exe")
Copy-FileTo (Join-Path $projectRoot "bin\Sessions\conformance_checks.json") (Join-Path $inspectorStage "Sessions\conformance_checks.json")
Copy-TreeTo (Join-Path $projectRoot "docs\inspector") (Join-Path $inspectorStage "docs") -Include @("*.md", "*.png")
Copy-FileTo (Join-Path $projectRoot "LICENSE") (Join-Path $inspectorStage "LICENSE")
Copy-FileTo (Join-Path $projectRoot "CHANGELOG.md") (Join-Path $inspectorStage "CHANGELOG.md")
Copy-FileTo (Join-Path $projectRoot "SECURITY.md") (Join-Path $inspectorStage "SECURITY.md")
Set-Content -LiteralPath (Join-Path $inspectorStage "README.md") -Encoding ASCII -Value @"
# AutoIt MCP Inspector

This package contains the native Win32 MCP Inspector from the AutoIt MCP SDK.

Start:

```text
mcp_inspector_x64.exe
```

Documentation:

```text
docs\index.md
docs\reference.md
docs\tutorial.md
```

This binary package is unsigned unless the GitHub Release notes explicitly state otherwise. Verify downloaded archives with the published SHA-256 checksums.
"@
Assert-NoForbiddenReleaseFiles $inspectorStage
New-ZipFromDirectory $inspectorStage (Join-Path $releaseRoot "$inspectorName.zip")

# Checksums.
$checksumPath = Join-Path $releaseRoot "SHA256SUMS.txt"
if (Test-Path -LiteralPath $checksumPath) {
    Remove-Item -LiteralPath $checksumPath -Force
}

Get-ChildItem -LiteralPath $releaseRoot -File -Filter "*.zip" | Sort-Object Name | ForEach-Object {
    $hash = Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256
    Add-Content -LiteralPath $checksumPath -Value ("{0}  {1}" -f $hash.Hash.ToLowerInvariant(), $_.Name)
}

if (Test-Path -LiteralPath $stageRoot) {
    Remove-Item -LiteralPath $stageRoot -Recurse -Force
}

Write-Host "Release assets created successfully:" -ForegroundColor Green
Get-ChildItem -LiteralPath $releaseRoot -File | Sort-Object Name | ForEach-Object {
    Write-Host ("  {0} ({1:N0} bytes)" -f $_.Name, $_.Length) -ForegroundColor Green
}
