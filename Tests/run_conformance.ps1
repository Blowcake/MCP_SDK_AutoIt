# Tests\run_conformance.ps1
# Wrapper for @modelcontextprotocol/conformance to handle Node.js libuv teardown crashes on Windows.

$argsList = @()
$outputDir = $null

# Parse arguments to find --output-dir
for ($i = 0; $i -lt $args.Count; $i++) {
    $arg = $args[$i]
    $argsList += $arg
    if ($arg -eq "--output-dir" -and $i -lt $args.Count - 1) {
        $outputDir = $args[$i + 1]
    }
}

# Clean the output directory before running to prevent stale checks.json files
if ($outputDir) {
    if (Test-Path $outputDir) {
        Remove-Item -Path $outputDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
}

Write-Host "[WRAPPER] Executing: npx --yes @modelcontextprotocol/conformance $argsList" -ForegroundColor Cyan

# Start process and capture stdout and stderr separately
$stdoutFile = [System.IO.Path]::GetTempFileName()
$stderrFile = [System.IO.Path]::GetTempFileName()

try {
    # Run npx command via cmd.exe /c
    $fullArgs = @("/c", "npx", "--yes", "@modelcontextprotocol/conformance") + $argsList
    $p = Start-Process -FilePath "cmd.exe" -ArgumentList $fullArgs -NoNewWindow -PassThru -Wait -RedirectStandardOutput $stdoutFile -RedirectStandardError $stderrFile
    
    $exitCode = $p.ExitCode
} catch {
    Write-Host "[WRAPPER] Error executing npx command: $_" -ForegroundColor Red
    Remove-Item -Path $stdoutFile -Force -ErrorAction SilentlyContinue
    Remove-Item -Path $stderrFile -Force -ErrorAction SilentlyContinue
    exit 1
}

$stdout = Get-Content -Raw -Path $stdoutFile -ErrorAction SilentlyContinue
$stderr = Get-Content -Raw -Path $stderrFile -ErrorAction SilentlyContinue

# Clean up temp files
Remove-Item -Path $stdoutFile -Force -ErrorAction SilentlyContinue
Remove-Item -Path $stderrFile -Force -ErrorAction SilentlyContinue

# If exit code is non-zero, check if it was a libuv crash on process exit
$isLibuvCrash = $false
if ($stderr -match "Assertion failed: !\(handle->flags & UV_HANDLE_CLOSING\)") {
    $isLibuvCrash = $true
}

# 1. Parse checks.json files from the fresh run
$allPassed = $true
$hasChecks = $false

if ($outputDir) {
    $absOutputDir = Resolve-Path $outputDir -ErrorAction SilentlyContinue
    if (-not $absOutputDir) {
        $absOutputDir = Join-Path $PSScriptRoot "..\" $outputDir
    }
    
    $checksFiles = Get-ChildItem -Recurse -File -Filter "checks.json" -Path $absOutputDir -ErrorAction SilentlyContinue
    if ($checksFiles) {
        $hasChecks = $true
        foreach ($f in $checksFiles) {
            try {
                $jsonContent = Get-Content -Raw -Path $f.FullName | ConvertFrom-Json
                foreach ($check in $jsonContent) {
                    # A check failed if status is FAILED, FAILURE, or ERROR
                    if ($check.status -eq "FAILED" -or $check.status -eq "FAILURE" -or $check.status -eq "ERROR") {
                        Write-Host "[WRAPPER] Found failed check in $($f.FullName): $($check.id) - $($check.status)" -ForegroundColor Red
                        $allPassed = $false
                    }
                }
            } catch {
                Write-Host "[WRAPPER] Failed to parse JSON from $($f.FullName): $_" -ForegroundColor Red
                $allPassed = $false
            }
        }
    }
}

# 2. As fallback or reinforcement, parse stdout for success message
# Expecting output like: "Passed: X/Y, 0 failed, W warnings"
$stdoutPassed = $false
if ($stdout -match "Passed:.*,\s*0\s+failed") {
    $stdoutPassed = $true
}

# Handle success/failure status and clean stdout/stderr output if it was a successful run with a libuv crash
if ($isLibuvCrash) {
    $runSuccess = $false
    if ($hasChecks -and $allPassed) {
        $runSuccess = $true
    } elseif (-not $hasChecks -and $stdoutPassed) {
        $runSuccess = $true
    }

    if ($runSuccess) {
        # Clean raw assertion failed lines from output
        $stderr = $stderr -replace '(?mi)^Assertion failed:.*UV_HANDLE_CLOSING.*(?:\r?\n)?', ''
        $stdout = $stdout -replace '(?mi)^Assertion failed:.*UV_HANDLE_CLOSING.*(?:\r?\n)?', ''
        
        # Write clean output to console
        if ($stdout) { [Console]::Out.Write($stdout) }
        if ($stderr) { [Console]::Error.Write($stderr) }
        
        Write-Host "[WRAPPER] Note: Known Windows Node.js/libuv process exit anomaly occurred but was bypassed because all checks completed successfully." -ForegroundColor Yellow
        exit 0
    } else {
        # Real failure: write raw output and exit with error code
        if ($stdout) { [Console]::Out.Write($stdout) }
        if ($stderr) { [Console]::Error.Write($stderr) }
        Write-Host "[WRAPPER] FAILURE: Exit code was $exitCode, and test checks failed or checks.json was not generated." -ForegroundColor Red
        exit $exitCode
    }
} else {
    # Standard exit path (no libuv crash)
    if ($stdout) { [Console]::Out.Write($stdout) }
    if ($stderr) { [Console]::Error.Write($stderr) }
    exit $exitCode
}
