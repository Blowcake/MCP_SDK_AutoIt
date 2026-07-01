# Reference Server Verification Guide

This document defines the step-by-step verification procedures for auditing and checking all three reference servers included in the AutoIt MCP SDK project.

## 1. Summary of Verification Gate

| Reference Server | Verification Type | Execution Command | Required Test Artifact | Expected Outcome | Limitation / Notes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Everything** | Official Conformance Run | `npx @modelcontextprotocol/conformance server` | `bin/conformance-results-root/` and `bin/conformance-results-sse/` | PASS (30/30/1/1, 82 SUCCESS, 5 INFO, 0 FAILED) | Relies on stdio-to-SSE bridge helper; `server-sse-polling` is INFO. |
| **Filesystem** | Local Integration Tests | `bin/filesystem_server_test_x64.exe` | Stdio client handshake & E2E tool calls | PASS | Restricts access to target `--root`. |
| **Filesystem** | Local Security Validation | `bin/filesystem_server_security_test_x64.exe` | Traversal block, readonly block, missing/invalid param checks | PASS | Enforces read-only mode and path traversal block. |
| **AutoIt Toolchain** | Local Integration Tests | `bin/autoit_server_test_x64.exe` | Stdio client handshake & tool execution checks | PASS (or SKIP for missing binaries) | Logs warnings and SKIPs gracefully if AutoIt compilers are not found. |

---

## 2. Verification Steps

### Step 2.1: Run Local Build
Execute `build.ps1` to compile the server binaries and local test suite:
```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```
Verify that the output displays:
```text
SUCCESS: Au3Check passed on all files.
SUCCESS: All integration tests passed.
Build completed successfully.
```

### Step 2.2: Verify Filesystem and AutoIt Servers
The local integration tests executed by `build.ps1` include:
- `filesystem_server_test_x64.exe` (handshake, read/write/list/info E2E calls)
- `filesystem_server_security_test_x64.exe` (traversal escape blocks, readonly block, empty/missing param checks)
- `autoit_server_test_x64.exe` (au3check, aut2exe, autoit3 execution, and watchdog status; checks are skipped gracefully with `SKIP` logs if compiler binaries are missing under `C:\Program Files (x86)\AutoIt3\`).

### Step 2.3: Run Everything Server Conformance Runs
Start the bridge daemon in a separate terminal:
```powershell
python Tests\mcp_stdio_sse_bridge.py --command bin\everything_server_x64.exe --port 8099
```

In the main terminal, execute the four conformance runs using the wrapper script:
```powershell
# Run A: Full Root Run
powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099 --spec-version 2025-11-25 --output-dir bin\conformance-results-root --verbose

# Run B: Full /sse Run
powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099/sse --spec-version 2025-11-25 --output-dir bin\conformance-results-sse --verbose

# Run C: Supplemental json-schema-2020-12
powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099/sse --spec-version 2025-11-25 --scenario json-schema-2020-12 --output-dir bin\conformance-results-json-schema --verbose

# Run D: Supplemental server-sse-polling
powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099/sse --spec-version 2025-11-25 --scenario server-sse-polling --output-dir bin\conformance-results-sse-polling --verbose
```

### Step 2.4: Conformance Evidence Verification
Run the following audit command block to parse and verify checks from the result folders:
```powershell
$dirs = @(
  'bin\conformance-results-root',
  'bin\conformance-results-sse',
  'bin\conformance-results-json-schema',
  'bin\conformance-results-sse-polling'
)
foreach ($dir in $dirs) {
  $files = Get-ChildItem -Recurse -File -Filter checks.json $dir -ErrorAction SilentlyContinue
  $success = 0; $info = 0; $failed = 0; $other = 0
  foreach ($f in $files) {
    $checks = Get-Content -Raw -LiteralPath $f.FullName | ConvertFrom-Json
    foreach ($c in $checks) {
      if ($c.status -eq 'SUCCESS') { $success++ }
      elseif ($c.status -eq 'INFO') { $info++ }
      elseif ($c.status -eq 'FAILED' -or $c.status -eq 'FAILURE' -or $c.status -eq 'ERROR') { $failed++ }
      else { $other++ }
    }
  }
  [pscustomobject]@{ Dir=$dir; CheckFiles=$files.Count; Success=$success; Info=$info; Failed=$failed; Other=$other }
}
```
**Required Audit Verdict**:
- Directory counts match exactly: `30` root scenarios, `30` sse scenarios, `1` json-schema scenario, and `1` polling scenario.
- Total check grouping must yield exactly: `82 SUCCESS`, `5 INFO`, `0 FAILURE` (0 FAILED, 0 ERROR).
- Stop the bridge process (`Ctrl+C`) after verification.
