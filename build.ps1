$ErrorActionPreference = "Stop"
$projDir = $PSScriptRoot
$jsonPath = Join-Path $projDir "project.json"

if (-not (Test-Path $jsonPath)) {
    Write-Host "ERROR: project.json not found in $projDir." -ForegroundColor Red
    exit 1
}

$config = Get-Content $jsonPath | ConvertFrom-Json
$outputName = $config.project_name
$valVersion = $config.version

Write-Host "Build starting for $outputName version $valVersion..." -ForegroundColor Cyan

# --- Version Sync ---
if (-not [string]::IsNullOrWhiteSpace($valVersion)) {
    # We will search in src/Include/ for any .au3 file containing @SYNC_VERSION@ and update it
    $includeDir = Join-Path $projDir "src\Include"
    if (Test-Path $includeDir) {
        $files = Get-ChildItem -Path $includeDir -Filter "*.au3"
        foreach ($file in $files) {
            $text = [System.IO.File]::ReadAllText($file.FullName)
            $rx = '(?mi)^(\s*(?:Global\s+)?(?:Const\s+)?\$\w+\s*=).*?(;\s*@SYNC_VERSION@.*?)$'
            $newText = [regex]::Replace($text, $rx, "`${1} `"$valVersion`" `$2")
            if ($text -cne $newText) {
                $utf8Bom = New-Object System.Text.UTF8Encoding($true)
                [System.IO.File]::WriteAllText($file.FullName, $newText, $utf8Bom)
                Write-Host "Synced version to $($file.Name)" -ForegroundColor Green
            }
        }
    }
}

# --- Tooling Verification ---
$au3check = "C:\Program Files (x86)\AutoIt3\Au3Check.exe"
$aut2exe = "C:\Program Files (x86)\AutoIt3\Aut2Exe\Aut2Exe_x64.exe"
$autoit3 = "C:\Program Files (x86)\AutoIt3\AutoIt3_x64.exe"

if (-not (Test-Path $au3check)) {
    Write-Host "ERROR: Au3Check not found at $au3check" -ForegroundColor Red
    exit 1
}

$doxygenCmd = Get-Command doxygen -ErrorAction SilentlyContinue
if (-not $doxygenCmd) {
    $stdDoxygen = "C:\Program Files\doxygen\bin\doxygen.exe"
    if (Test-Path $stdDoxygen) {
        $doxygenCmd = $stdDoxygen
    }
}

# --- Syntax Validation (Au3Check) ---
Write-Host "Running syntax check (Au3Check)..." -ForegroundColor Cyan

$hasErrors = $false
$checkFiles = @()

# We check our main UDF wrapper if it exists
$mainUdf = Join-Path $projDir "src\Include\MCP.au3"
if (Test-Path $mainUdf) {
    $checkFiles += $mainUdf
} else {
    # If no wrapper, check all .au3 files in src/Include/
    $checkFiles += Get-ChildItem -Path (Join-Path $projDir "src\Include") -Filter "*.au3" | Select-Object -ExpandProperty FullName
}

# Also check test files
$testsDir = Join-Path $projDir "Tests"
if (Test-Path $testsDir) {
    $checkFiles += Get-ChildItem -Path $testsDir -Filter "*.au3" | Select-Object -ExpandProperty FullName
}

# Also check example servers
$serversDir = Join-Path $projDir "servers"
if (Test-Path $serversDir) {
    $checkFiles += Get-ChildItem -Path $serversDir -Filter "*.au3" -Recurse | Select-Object -ExpandProperty FullName
}

# Also check tools
$toolsDir = Join-Path $projDir "tools"
if (Test-Path $toolsDir) {
    $checkFiles += Get-ChildItem -Path $toolsDir -Filter "*.au3" -Recurse | Select-Object -ExpandProperty FullName
}

foreach ($f in $checkFiles) {
    # Exclude copied dependencies and safety backups from direct syntax checks
    $fileName = Split-Path $f -Leaf
    if ($fileName -eq "WinHttp.au3" -or $fileName -eq "WinHttpConstants.au3" -or $fileName.EndsWith("_safetybackup.au3")) {
        continue
    }

    Write-Host "Checking: $fileName" -ForegroundColor DarkGray
    # Run au3check with standard strict flags
    # -d (declare variables) -w 1 (already declared check) -w 2 (already declared check) -w 3 (func signature check)
    # -w 4 (local var used check) -w 5 (local var declared not used check) -w 6 (warn on dim check) -w 7 (warn on passing const)
    $oldEAP = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $output = & $au3check -d -w 1 -w 2 -w 3 -w 4 -w 5 -w 6 -w 7 "$f" 2>&1
    $ErrorActionPreference = $oldEAP
    
    $isError = $false
    if ($output -match '(?m):\s*error:' -or $output -match '-\s+[1-9]\d*\s+error\(s\)') {
        $isError = $true
    }
    
    if ($isError) {
        Write-Host "SYNTAX ERROR in $fileName" -ForegroundColor Red
        Write-Host $output -ForegroundColor Red
        $hasErrors = $true
    } elseif ($LASTEXITCODE -ne 0) {
        Write-Host "Warnings in $fileName (Compilation Succeeded):" -ForegroundColor Yellow
        Write-Host $output -ForegroundColor Yellow
    }
}

if ($hasErrors) {
    Write-Host "ERROR: Au3Check failed. Build aborted." -ForegroundColor Red
    exit 1
}
Write-Host "SUCCESS: Au3Check passed on all files." -ForegroundColor Green

# --- Compile Tests (Optional validation step) ---
$binDir = Join-Path $projDir "bin"
if (-not (Test-Path $binDir)) {
    New-Item -ItemType Directory -Path $binDir -Force | Out-Null
}

if (Test-Path $testsDir) {
    $testFiles = Get-ChildItem -Path $testsDir -Filter "*.au3"
    foreach ($tf in $testFiles) {
        if ($tf.Name.EndsWith("_safetybackup.au3")) { continue }
        $outFile = Join-Path $binDir ($tf.BaseName + "_x64.exe")
        Write-Host "Compiling test: $($tf.Name) -> $(Split-Path $outFile -Leaf)" -ForegroundColor Cyan
        
        # Stop process if it's running
        Stop-Process -Name ($tf.BaseName + "_x64") -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 100

        $oldEAP = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        $compCmd = "`"$aut2exe`" /in `"$($tf.FullName)`" /out `"$outFile`" /nopack /comp 2 /x64 /console"
        $output = cmd /c $compCmd 2>&1
        $compileExit = $LASTEXITCODE
        $ErrorActionPreference = $oldEAP
        if ($compileExit -ne 0) {
            Write-Host "ERROR: Compilation of $($tf.Name) failed." -ForegroundColor Red
            Write-Host $output -ForegroundColor Red
            exit 1
        }
    }
}

if (Test-Path $serversDir) {
    $serverFiles = Get-ChildItem -Path $serversDir -Filter "*.au3" -Recurse
    foreach ($sf in $serverFiles) {
        if ($sf.Name.EndsWith("_safetybackup.au3")) { continue }
        $outFile = Join-Path $binDir ($sf.BaseName + "_x64.exe")
        Write-Host "Compiling server: $($sf.Name) -> $(Split-Path $outFile -Leaf)" -ForegroundColor Cyan
        
        # Stop process if it's running
        Stop-Process -Name ($sf.BaseName + "_x64") -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 100

        $oldEAP = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        $compCmd = "`"$aut2exe`" /in `"$($sf.FullName)`" /out `"$outFile`" /nopack /comp 2 /x64 /console"
        $output = cmd /c $compCmd 2>&1
        $compileExit = $LASTEXITCODE
        $ErrorActionPreference = $oldEAP
        if ($compileExit -ne 0) {
            Write-Host "ERROR: Compilation of $($sf.Name) failed." -ForegroundColor Red
            Write-Host $output -ForegroundColor Red
            exit 1
        }
    }
}

# --- Compile Tools ---
$toolsDir = Join-Path $projDir "tools"
if (Test-Path $toolsDir) {
    $toolsFiles = Get-ChildItem -Path $toolsDir -Filter "*.au3" -Recurse
    foreach ($tf in $toolsFiles) {
        if ($tf.Name.EndsWith("_safetybackup.au3")) { continue }
        $outFile = Join-Path $binDir ($tf.BaseName + "_x64.exe")
        Write-Host "Compiling tool: $($tf.Name) -> $(Split-Path $outFile -Leaf)" -ForegroundColor Cyan
        
        # Stop process if it's running
        Stop-Process -Name ($tf.BaseName + "_x64") -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 100

        $oldEAP = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        $consoleFlag = "/console"
        if ($tf.Name -eq "mcp_inspector.au3") {
            $consoleFlag = ""
        }
        $compCmd = "`"$aut2exe`" /in `"$($tf.FullName)`" /out `"$outFile`" /nopack /comp 2 /x64 $consoleFlag"
        $output = cmd /c $compCmd 2>&1
        $compileExit = $LASTEXITCODE
        $ErrorActionPreference = $oldEAP
        if ($compileExit -ne 0) {
            Write-Host "ERROR: Compilation of $($tf.Name) failed." -ForegroundColor Red
            Write-Host $output -ForegroundColor Red
            exit 1
        }
    }
}

# --- Doxygen Documentation ---
$doxyFile = Join-Path $projDir "Doxyfile"
if (Test-Path $doxyFile) {
    if ($doxygenCmd) {
        Write-Host "Running Doxygen..." -ForegroundColor Cyan
        $docsDir = Join-Path $projDir "docs/doxygen"
        if (-not (Test-Path $docsDir)) {
            New-Item -ItemType Directory -Path $docsDir -Force | Out-Null
        }
        
        $oldEAP = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        $output = & $doxygenCmd "$doxyFile" 2>&1
        $ErrorActionPreference = $oldEAP
        if ($LASTEXITCODE -eq 0) {
            Write-Host "SUCCESS: Doxygen documentation generated." -ForegroundColor Green
        } else {
            Write-Host "WARNING: Doxygen failed with exit code $LASTEXITCODE." -ForegroundColor Yellow
            Write-Host $output -ForegroundColor Yellow
        }
    } else {
        Write-Host "WARNING: doxygen.exe not found. Skipping documentation generation." -ForegroundColor Yellow
    }
}

# --- Run E2E Integration Tests ---
$testsFailed = $false
if ($env:MCP_SKIP_TESTS -eq "1") {
    Write-Host "Skipping E2E Integration Tests as requested by MCP_SKIP_TESTS=1." -ForegroundColor Yellow
} else {
    Write-Host "Running E2E Integration Tests..." -ForegroundColor Cyan

    # Backup environment variables
    $oldToken = $env:MCP_TEST_SENTINEL_TOKEN
    $oldWrongToken = $env:MCP_TEST_WRONG_TOKEN
    $oldRunId = $env:MCP_TEST_RUN_ID
    $oldPort = $env:MCP_TEST_AUTH_PORT

    # Generate fresh runtime environment variables
    $mcpToken = -join ((65..90) + (97..122) + (48..57) | Get-Random -Count 16 | ForEach-Object {[char]$_})
    $mcpWrongToken = -join ((65..90) + (97..122) + (48..57) | Get-Random -Count 16 | ForEach-Object {[char]$_})
    $mcpRunId = -join ((65..90) + (97..122) + (48..57) | Get-Random -Count 8 | ForEach-Object {[char]$_})

    # Find free port dynamically
    $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $freePort = $listener.LocalEndpoint.Port
    $listener.Stop()

    $env:MCP_TEST_SENTINEL_TOKEN = $mcpToken
    $env:MCP_TEST_WRONG_TOKEN = $mcpWrongToken
    $env:MCP_TEST_RUN_ID = $mcpRunId
    $env:MCP_TEST_AUTH_PORT = $freePort.ToString()

    $authServerJob = $null

    try {
        if (Test-Path "$projDir\Tests\test_mcp_auth_server.py") {
            Write-Host "Starting mock E2E auth server on port $freePort..." -ForegroundColor Cyan
            $authServerJob = Start-Process -FilePath "python" -ArgumentList "$projDir\Tests\test_mcp_auth_server.py" -NoNewWindow -PassThru -ErrorAction SilentlyContinue
            
            # Wait for port to become active (simple retry loop up to 5s)
            $ready = $false
            $timeout = 5
            $elapsed = 0
            while (-not $ready -and $elapsed -lt $timeout) {
                if ($authServerJob.HasExited) {
                    Write-Host "ERROR: Mock E2E auth server exited immediately at startup." -ForegroundColor Red
                    break
                }
                try {
                    $tcpClient = New-Object System.Net.Sockets.TcpClient
                    $connect = $tcpClient.BeginConnect("127.0.0.1", $freePort, $null, $null)
                    $success = $connect.AsyncWaitHandle.WaitOne(500)
                    if ($success) {
                        $tcpClient.EndConnect($connect)
                        $ready = $true
                    }
                    $tcpClient.Close()
                } catch {
                    # Ignore and retry
                }
                Start-Sleep -Milliseconds 250
                $elapsed += 0.25
            }
            
            if (-not $ready) {
                Write-Host "ERROR: Mock E2E auth server did not become ready on port $freePort within $timeout seconds." -ForegroundColor Red
                exit 1
            }
            Write-Host "Mock E2E auth server is ready." -ForegroundColor Green
        }

        # Execute all tests in bin directory matching the pattern *_test_x64.exe
        $binPath = Join-Path $projDir "bin"
        
        # Standard SDK test suite runner (ensures strict execution sequencing)
        $testBinaries = @(
            "MCP-Protocol_test_x64.exe",
            "MCP-Protocol-Negative_test_x64.exe",
            "MCP-Client-Server_test_x64.exe",
            "MCP-Client-Server-HTTP_test_x64.exe",
            "filesystem_server_test_x64.exe",
            "filesystem_server_security_test_x64.exe",
            "autoit_server_test_x64.exe",
            "test_mcp_auth_e2e_x64.exe"
        )

        foreach ($bin in $testBinaries) {
            $testPath = Join-Path $binPath $bin
            if (Test-Path $testPath) {
                Write-Host "Executing test: $bin" -ForegroundColor Cyan
                $p = Start-Process -FilePath $testPath -NoNewWindow -PassThru -Wait
                if ($p.ExitCode -ne 0) {
                    Write-Host "ERROR: Test $bin failed with exit code $($p.ExitCode)." -ForegroundColor Red
                    $testsFailed = $true
                } else {
                    Write-Host "SUCCESS: Test $bin passed." -ForegroundColor Green
                }
            } else {
                Write-Host "WARNING: Test binary $bin not found. Skipping." -ForegroundColor Yellow
            }
        }
    } finally {
        if ($authServerJob) {
            Write-Host "Stopping mock E2E auth server..." -ForegroundColor Cyan
            Stop-Process -Id $authServerJob.Id -Force -ErrorAction SilentlyContinue
        }
        
        # Read observations JSON if exists and output to build logs
        if ($projDir) {
            $tempDir = [System.IO.Path]::GetTempPath()
            $obsFile = Join-Path $tempDir "mcp_auth_observations_${mcpRunId}.json"
            if (Test-Path $obsFile) {
                Remove-Item $obsFile -Force -ErrorAction SilentlyContinue
            }
        }
        
        if ($oldToken) { $env:MCP_TEST_SENTINEL_TOKEN = $oldToken } else { Remove-Item Env:MCP_TEST_SENTINEL_TOKEN -ErrorAction SilentlyContinue }
        if ($oldWrongToken) { $env:MCP_TEST_WRONG_TOKEN = $oldWrongToken } else { Remove-Item Env:MCP_TEST_WRONG_TOKEN -ErrorAction SilentlyContinue }
        if ($oldRunId) { $env:MCP_TEST_RUN_ID = $oldRunId } else { Remove-Item Env:MCP_TEST_RUN_ID -ErrorAction SilentlyContinue }
        if ($oldPort) { $env:MCP_TEST_AUTH_PORT = $oldPort } else { Remove-Item Env:MCP_TEST_AUTH_PORT -ErrorAction SilentlyContinue }
    }

    if ($testsFailed) {
        Write-Host "ERROR: One or more integration tests failed." -ForegroundColor Red
        exit 1
    } else {
        Write-Host "SUCCESS: All integration tests passed." -ForegroundColor Green
    }
}

if ($env:MCP_KEEP_BUILD_LOGS -ne "1") {
    $buildLogsDir = Join-Path $binDir "Logs"
    if (Test-Path $buildLogsDir) {
        Remove-Item -LiteralPath $buildLogsDir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "Cleaned local build logs from bin\\Logs. Set MCP_KEEP_BUILD_LOGS=1 to keep them." -ForegroundColor DarkGray
    }
}

Write-Host "Build completed successfully." -ForegroundColor Green

