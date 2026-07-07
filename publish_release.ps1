param(
    [string]$Owner = "Blowcake",
    [string]$Repo = "MCP_SDK_AutoIt",
    [string]$ReleaseDir = "dist\release",
    [switch]$Draft,
    [switch]$Prerelease
)

$ErrorActionPreference = "Stop"

# Force TLS 1.2 protocol for GitHub API requests on systems where TLS 1.2 is not the default
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

$projectRoot = $PSScriptRoot
$projectJsonPath = Join-Path $projectRoot "project.json"

if (-not (Test-Path -LiteralPath $projectJsonPath -PathType Leaf)) {
    throw "project.json not found in $projectRoot"
}

$project = Get-Content -LiteralPath $projectJsonPath -Raw | ConvertFrom-Json
$version = if ($project.version) { [string]$project.version } else { throw "project.json is missing version" }
$tagName = "v$version"
$releaseName = "MCP SDK AutoIt $tagName"

$token = [Environment]::GetEnvironmentVariable("GH_TOKEN")
if ([string]::IsNullOrWhiteSpace($token)) {
    $token = [Environment]::GetEnvironmentVariable("GITHUB_TOKEN")
}
if ([string]::IsNullOrWhiteSpace($token)) {
    throw "Set GH_TOKEN or GITHUB_TOKEN to a GitHub token with contents:write permission."
}

$releaseRoot = Join-Path $projectRoot $ReleaseDir
if (-not (Test-Path -LiteralPath $releaseRoot -PathType Container)) {
    throw "Release directory not found: $releaseRoot. Run .\release.ps1 first."
}

$assetNames = @(
    "MCP_SDK_AutoIt-v$version-source.zip",
    "MCP_SDK_AutoIt-v$version-win-x64.zip",
    "MCP_SDK_AutoIt-Inspector-v$version-win-x64.zip",
    "SHA256SUMS.txt"
)

$assets = @()
foreach ($name in $assetNames) {
    $path = Join-Path $releaseRoot $name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Required release asset missing: $path"
    }
    $assets += Get-Item -LiteralPath $path
}

$headers = @{
    "Authorization" = "Bearer $token"
    "Accept" = "application/vnd.github+json"
    "X-GitHub-Api-Version" = "2022-11-28"
    "User-Agent" = "MCP-SDK-AutoIt-release-publisher"
}

$releaseBody = @"
AutoIt MCP SDK v1.2.0 release.

This release introduces native Windows Computer Use capabilities and advanced au3Mythos compiler diagnostics:

- **Windows Computer Use**: Support for control DOM hierarchy scanning (`inspect_window`) and UI interaction callbacks (`manage_ui`), allowing SOTA LLMs to drive automation on Windows.
- **au3Mythos Diagnostics**: Integration of au3Mythos JSON validation output with plain text fallback, alongside statement line translation (`au3check_lookup_line`).

Assets:
- Source package
- Windows x64 package with Inspector and reference servers
- Inspector-only Windows x64 package
- SHA-256 checksums

The Windows binaries are unsigned. Verify downloaded archives with SHA256SUMS.txt.
"@

$releaseApi = "https://api.github.com/repos/$Owner/$Repo/releases"
$release = $null

try {
    $release = Invoke-RestMethod -Method Get -Uri "$releaseApi/tags/$tagName" -Headers $headers
    Write-Host "Release $tagName already exists. Uploading missing or replacing existing assets..." -ForegroundColor Yellow
} catch {
    $statusCode = $null
    if ($_.Exception.Response) {
        $statusCode = [int]$_.Exception.Response.StatusCode
    }
    if ($statusCode -ne 404) {
        throw
    }

    $payload = @{
        tag_name = $tagName
        target_commitish = "main"
        name = $releaseName
        body = $releaseBody
        draft = [bool]$Draft
        prerelease = [bool]$Prerelease
    } | ConvertTo-Json -Depth 4

    $release = Invoke-RestMethod -Method Post -Uri $releaseApi -Headers $headers -ContentType "application/json" -Body $payload
    Write-Host "Created release $tagName." -ForegroundColor Green
}

foreach ($asset in $assets) {
    $existing = @($release.assets | Where-Object { $_.name -eq $asset.Name })
    foreach ($item in $existing) {
        Invoke-RestMethod -Method Delete -Uri $item.url -Headers $headers | Out-Null
        Write-Host "Deleted existing asset $($asset.Name)." -ForegroundColor DarkGray
    }

    $encodedName = [System.Uri]::EscapeDataString($asset.Name)
    $uploadUri = "https://uploads.github.com/repos/$Owner/$Repo/releases/$($release.id)/assets?name=$encodedName"
    $contentType = if ($asset.Extension -eq ".zip") { "application/zip" } else { "text/plain" }

    $bytes = [System.IO.File]::ReadAllBytes($asset.FullName)
    Invoke-RestMethod -Method Post -Uri $uploadUri -Headers $headers -ContentType $contentType -Body $bytes | Out-Null
    Write-Host "Uploaded asset $($asset.Name)." -ForegroundColor Green
}

Write-Host "Release published: https://github.com/$Owner/$Repo/releases/tag/$tagName" -ForegroundColor Green
