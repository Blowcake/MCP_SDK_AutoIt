$ErrorActionPreference = "Stop"

$projectRoot = $PSScriptRoot
$projectJsonPath = Join-Path $projectRoot "project.json"

if (-not (Test-Path -LiteralPath $projectJsonPath)) {
    throw "project.json not found in $projectRoot"
}

$project = Get-Content -LiteralPath $projectJsonPath | ConvertFrom-Json
$projectName = if ($project.project_name) { [string]$project.project_name } else { "MCP_SDK_AutoIt" }

$distRoot = Join-Path $projectRoot "dist"
$targetRoot = Join-Path $distRoot "public_repo"

Write-Host "Preparing public repository export for $projectName..." -ForegroundColor Cyan
Write-Host "Target: $targetRoot" -ForegroundColor DarkGray

if (Test-Path -LiteralPath $targetRoot) {
    Remove-Item -LiteralPath $targetRoot -Recurse -Force
}

New-Item -ItemType Directory -Path $targetRoot -Force | Out-Null

function Copy-RepoFile {
    param(
        [Parameter(Mandatory = $true)][string]$RelativePath
    )

    $src = Join-Path $projectRoot $RelativePath
    if (-not (Test-Path -LiteralPath $src -PathType Leaf)) {
        throw "Required public file missing: $RelativePath"
    }

    $dst = Join-Path $targetRoot $RelativePath
    $dstDir = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $dstDir)) {
        New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
    }
    Copy-Item -LiteralPath $src -Destination $dst -Force
}

function Copy-RepoTree {
    param(
        [Parameter(Mandatory = $true)][string]$RelativePath,
        [string[]]$Include = @("*"),
        [string[]]$Exclude = @()
    )

    $srcRoot = Join-Path $projectRoot $RelativePath
    if (-not (Test-Path -LiteralPath $srcRoot -PathType Container)) {
        throw "Required public directory missing: $RelativePath"
    }

    Get-ChildItem -LiteralPath $srcRoot -Recurse -File -Force | ForEach-Object {
        $full = $_.FullName
        $relFromTree = $full.Substring($srcRoot.Length).TrimStart("\", "/")
        $rel = Join-Path $RelativePath $relFromTree

        $includeMatch = $false
        foreach ($pattern in $Include) {
            if ($_.Name -like $pattern -or $rel -like $pattern) {
                $includeMatch = $true
                break
            }
        }

        if (-not $includeMatch) {
            return
        }

        foreach ($pattern in $Exclude) {
            if ($_.Name -like $pattern -or $rel -like $pattern) {
                return
            }
        }

        $dst = Join-Path $targetRoot $rel
        $dstDir = Split-Path -Parent $dst
        if (-not (Test-Path -LiteralPath $dstDir)) {
            New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
        }
        Copy-Item -LiteralPath $full -Destination $dst -Force
    }
}

$rootFiles = @(
    ".gitattributes",
    ".gitignore",
    "README.md",
    "LICENSE",
    "CHANGELOG.md",
    "CONTRIBUTING.md",
    "SECURITY.md",
    "GOVERNANCE.md",
    "ROADMAP.md",
    "MIGRATION_GUIDE.md",
    "project.json",
    "Doxyfile",
    "build.ps1",
    "prepare_public_repo.ps1",
    "release.ps1",
    "publish_release.ps1",
    "bump.ps1",
    "backup.ps1"
)

foreach ($file in $rootFiles) {
    Copy-RepoFile $file
}

Copy-RepoTree ".github" -Include @("*.md", "*.yml", "*.yaml")

Copy-RepoFile "docs\CONFORMANCE_TESTING.md"
Copy-RepoFile "docs\CONFORMANCE_TESTING_GUIDE.md"
Copy-RepoFile "docs\REFERENCE_SERVER_VERIFICATION.md"
Copy-RepoFile "docs\SDK_FRAMEWORK_VALIDATION_MATRIX.md"
Copy-RepoFile "docs\THIRD_PARTY_LICENSES.md"
Copy-RepoTree "docs\inspector" -Include @("*.md", "*.png")

Copy-RepoTree "src" -Include @("*.au3")
Copy-RepoTree "servers" -Include @("*.au3", "*.md")
Copy-RepoTree "Tests" -Include @("*.au3", "*.py", "*.ps1") -Exclude @("*.exe", "*.log", "*observations*.json")
Copy-RepoTree "tools\inspector" -Include @("*.au3", "*.ps1", "*.md", "*.json") -Exclude @("*.exe", "*.log")

$forbiddenPatterns = @(
    "\\.git\\",
    "\\.agents\\",
    "\\.tmp\\",
    "\\bin\\",
    "\\dist\\",
    "\\docs_internal\\",
    "\\scratch\\",
    "\\docs\\doxygen\\",
    "\\Logs\\",
    "\\Data\\last_session\.json$",
    "build.*\.log$",
    "out\.log$",
    "task\.md$",
    "walkthrough\.md$",
    ("Co" + "dex" + "_.*\.md$"),
    "MCP_SDK_AutoIt_Code_Review\.md$",
    "MCP_SDK_Comparison_And_Status_Report\.md$",
    "OFFICIAL_TIER1_READINESS_AUDIT\.md$",
    "server_scenarios\.txt$",
    "runner_version\.txt$",
    "\.exe$",
    "\.a3x$",
    "\.log$"
)

$violations = @()
Get-ChildItem -LiteralPath $targetRoot -Recurse -Force | ForEach-Object {
    $rel = $_.FullName.Substring($targetRoot.Length).TrimStart("\", "/")
    foreach ($pattern in $forbiddenPatterns) {
        if ($rel -match $pattern) {
            $violations += $rel
            break
        }
    }
}

if ($violations.Count -gt 0) {
    Write-Host "ERROR: Forbidden files found in public export:" -ForegroundColor Red
    $violations | Sort-Object -Unique | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    throw "Public repository export failed forbidden-file validation."
}

$forbiddenContentLiterals = @(
    ("D:\" + "AI" + "Workspace"),
    ("D:/" + "AI" + "Workspace"),
    ("AI" + "Workspace"),
    ("Anti" + "gravity"),
    ("C:\" + "Users\"),
    ("C:/" + "Users/"),
    ("\Users\" + "Daniel\"),
    ("/Users/" + "Daniel/"),
    ("X" + ":\"),
    ("kempkes" + "-group.local"),
    ("Co" + "dex"),
    ("Chat" + "G" + "PT"),
    ("Gem" + "ini"),
    ("Open" + "AI " + "Co" + "dex"),
    ("G" + "PT-"),
    ("G" + "PT "),
    ("G" + "PT_")
)

$contentViolations = @()
Get-ChildItem -LiteralPath $targetRoot -Recurse -File -Force | ForEach-Object {
    $rel = $_.FullName.Substring($targetRoot.Length).TrimStart("\", "/")
    $text = Get-Content -LiteralPath $_.FullName -Raw -ErrorAction SilentlyContinue
    foreach ($literal in $forbiddenContentLiterals) {
        if ($text.Contains($literal)) {
            $contentViolations += "$rel ($literal)"
            break
        }
    }
}

if ($contentViolations.Count -gt 0) {
    Write-Host "ERROR: Forbidden local/private content found in public export:" -ForegroundColor Red
    $contentViolations | Sort-Object -Unique | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    throw "Public repository export failed forbidden-content validation."
}

$fileCount = (Get-ChildItem -LiteralPath $targetRoot -Recurse -File -Force | Measure-Object).Count
Write-Host "Public repository export created successfully." -ForegroundColor Green
Write-Host "Files copied: $fileCount" -ForegroundColor Green
Write-Host "Path: $targetRoot" -ForegroundColor Green
