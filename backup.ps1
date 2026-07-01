param (
    [switch]$Verbose
)

$ErrorActionPreference = "Continue"

$workspace = Split-Path -Path $PSScriptRoot -Parent
$backupRoot = Join-Path $workspace "_Backups"
if (!(Test-Path $backupRoot)) { New-Item -ItemType Directory -Path $backupRoot | Out-Null }

$projDir = $PSScriptRoot
$jsonPath = Join-Path $projDir "project.json"

if (-not (Test-Path $jsonPath)) {
    Write-Host "ERROR: project.json not found in $projDir." -ForegroundColor Red
    exit 1
}

$config = Get-Content $jsonPath -Raw | ConvertFrom-Json
$projName = $config.project_name
if ([string]::IsNullOrWhiteSpace($projName)) { $projName = (Get-Item $projDir).Name }

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

# Determine Index
$index = 1
while ($true) {
    $idxStr = $index.ToString("00")
    $zipName = "${projName}_${timestamp}_${idxStr}.zip"
    $zipPath = Join-Path $backupRoot $zipName
    if (-not (Test-Path $zipPath)) { break }
    $index++
}

# Collect Files to Zip (Absolute paths mapped to relative Workspace paths)
$filesToZip = New-Object System.Collections.Generic.HashSet[string]

# 1. Add all project files except ignore list
$ignoreList = @("*\bin\*", "*\_Backups\*", "*\.git\*", "*\node_modules\*", "*\temp\*", "*_safetybackup*")
$projFiles = Get-ChildItem -Path $projDir -Recurse -File | Where-Object {
    $path = $_.FullName
    $allow = $true
    foreach ($ig in $ignoreList) { if ($path -like $ig) { $allow = $false; break } }
    $allow
}
foreach ($f in $projFiles) { $filesToZip.Add($f.FullName) | Out-Null }

# 2. Add custom includes (Resolving #include '...') from Entrypoint
$entrypointStr = $config.entrypoint
if (![string]::IsNullOrWhiteSpace($entrypointStr)) {
    $entrypointPath = [System.IO.Path]::GetFullPath((Join-Path $projDir $entrypointStr))
    
    function Get-CustomIncludes($file, $found) {
        if (-not (Test-Path $file)) { return }
        $dir = Split-Path $file
        $lines = Get-Content $file -ErrorAction SilentlyContinue | Select-String -Pattern '(?i)^\s*#include\s+[''"]([^''"]+)[''"]'
        foreach ($l in $lines) {
            $incName = $l.Matches.Groups[1].Value
            try {
                $incPath = Join-Path $dir $incName
                $incResolved = [System.IO.Path]::GetFullPath($incPath)
                if (-not $found.Contains($incResolved) -and (Test-Path $incResolved)) {
                    $found.Add($incResolved) | Out-Null
                    Get-CustomIncludes $incResolved $found
                }
            } catch {}
        }
    }
    
    if (Test-Path $entrypointPath) {
        $filesToZip.Add($entrypointPath) | Out-Null
        Get-CustomIncludes $entrypointPath $filesToZip
    }
}

# Create Zip safely
try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zipArchive = [System.IO.Compression.ZipFile]::Open($zipPath, 'Create')
    
    foreach ($f in $filesToZip) {
        if ($f -match "^$([regex]::Escape($workspace))\\(.*)$") {
            $relPath = $matches[1]
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zipArchive, $f, $relPath) | Out-Null
        } else {
            # Put external files in '_External' safely mapped
            $safeName = $f -replace ':', '_' -replace '\\', '_'
            $relPath = "_External\$safeName"
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zipArchive, $f, $relPath) | Out-Null
        }
    }
    $zipArchive.Dispose()
    Write-Host "Backup success: " -NoNewline
    Write-Host $zipPath -ForegroundColor Green
} catch {
    Write-Host "Error creating Zip: $_" -ForegroundColor Red
}
