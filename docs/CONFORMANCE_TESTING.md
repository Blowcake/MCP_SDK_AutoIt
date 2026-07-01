# Conformance Testing and Verification Guide

This document records the reproducible verification procedure for the AutoIt Model Context Protocol (MCP) SDK against the local integration suite and the official `@modelcontextprotocol/conformance` runner.

For component validation and reference server details, see:
- [SDK Framework Validation Matrix](SDK_FRAMEWORK_VALIDATION_MATRIX.md)
- [Reference Server Verification Guide](REFERENCE_SERVER_VERIFICATION.md)


Last verified: 2026-06-24  
Target MCP specification: `2025-11-25`  
Official conformance runner tested: `@modelcontextprotocol/conformance` `0.1.16`

---

## 1. Scope

The verification is split into two gates:

1. **Local SDK verification gate**: Au3Check, compilation, Doxygen generation, and project integration tests executed by `build.ps1`.
2. **Official MCP conformance gate**: the upstream `@modelcontextprotocol/conformance` server suite executed against `servers/everything/everything_server.au3` through the local stdio-to-HTTP/SSE bridge.

The local gate is currently green. The official upstream server suite (which lists 32 server scenarios for spec version 2025-11-25) is fully verified: the root and /sse full runs each execute 30 scenarios producing 39 SUCCESS checks, 1 INFO check, and 0 FAILED checks (with json-schema-2020-12 tested separately producing 4 SUCCESS checks, and server-sse-polling classified as INFO/not applicable with 0 failed checks).

---

## 2. Prerequisites

Run all commands from the repository root:

```powershell
[project_root]\
```

Required tools:

- AutoIt3 installed at `C:\Program Files (x86)\AutoIt3\`
- Doxygen available on `PATH` for API documentation generation from source comments. Preferred project reference: https://github.com/doxygen/doxygen
- Python 3 available on `PATH`
- Node.js and npm available on `PATH`
- Network access for first-time `npx` package resolution, unless `@modelcontextprotocol/conformance` is already cached

Useful version checks:

```powershell
node --version
npm --version
npx --yes @modelcontextprotocol/conformance --version
```

The 2026-06-24 audit machine reported Node `v24.15.0`, npm `11.17.0`, and conformance runner `0.1.16`.

---

## 3. Local SDK Verification Gate

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

Required result:

- Process exits with code `0`
- `SUCCESS: Au3Check passed on all files.`
- `SUCCESS: Doxygen documentation generated.`
- `SUCCESS: All integration tests passed.`
- `Build completed successfully.`

The script compiles the project binaries under `bin\`, including:

- `bin\everything_server_x64.exe`
- `bin\MCP-Client-Server-HTTP_test_x64.exe`
- `bin\MCP-Client-Server_test_x64.exe`

The 2026-06-24 verification run passed all local tests:

- `MCP-Protocol_test_x64.exe`
- `MCP-Protocol-Negative_test_x64.exe`
- `MCP-Client-Server_test_x64.exe`
- `MCP-Client-Server-HTTP_test_x64.exe`
- `filesystem_server_test_x64.exe`
- `filesystem_server_security_test_x64.exe`
- `autoit_server_test_x64.exe`
- `test_mcp_auth_e2e_x64.exe`

The auth E2E gate is backed by `Tests\test_mcp_auth_server.py`, which `build.ps1` starts on a dynamically selected loopback port. It verifies manual Bearer token header preparation, CR/LF and invalid-character rejection, missing-token `401`, wrong-token `403`, successful authenticated SSE initialize flow, structural observation checks, and reset of auth log-safety state after session close.

---

## 4. Official Server Conformance Procedure

The current official runner uses subcommands. Validate the CLI before testing:

```powershell
npx --yes @modelcontextprotocol/conformance --help
npx --yes @modelcontextprotocol/conformance server --help
npx --yes @modelcontextprotocol/conformance list --server --spec-version 2025-11-25
```

Start the local stdio-to-HTTP/SSE bridge in one terminal:

```powershell
python Tests\mcp_stdio_sse_bridge.py --command bin\everything_server_x64.exe --port 8099
```

Expected bridge startup line:

```text
Full-transport Bridge HTTP/SSE Server running on http://127.0.0.1:8099
```

In a second terminal, run the official server suite. Note that on Windows, Node.js has a known libuv teardown race condition that can cause process exit crashes (Assertion failed: !(handle->flags & UV_HANDLE_CLOSING), file src\win\async.c). To avoid exit code failures, we run all conformance tests using the provided wrapper script `Tests\run_conformance.ps1` which executes the runner, parses `checks.json` results to confirm 0 failures, and returns exit code 0 if all tests passed:

```powershell
powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099 --spec-version 2025-11-25 --output-dir bin\conformance-results --verbose
```

Alternative SSE endpoint form, also tested:

```powershell
powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099/sse --spec-version 2025-11-25 --output-dir bin\conformance-results --verbose
```

Stop the bridge with `Ctrl+C` after the run.

Audit artifacts and directory hygiene:

> [!IMPORTANT]
> **Directory Hygiene and Audit Validity**: The test runner generates timestamped subdirectories inside the specified output directory. If older/stale folders exist in the target directory, recursive checks analysis will include old results, invalidating the current audit. 
> 
> Therefore, **the target output directory must be completely cleared before starting any run**. The `run_conformance.ps1` wrapper script implements this automatically by recursively deleting and recreating the `--output-dir` before invoking the runner.

- Scenario result folders are written under `bin\conformance-results-root`, `bin\conformance-results-sse`, etc.
- Raw server and bridge logs are written under `bin\Logs\`
- `bin\` is ignored by Git, so preserve artifacts separately when packaging audit evidence

---

## 5. Latest Official Conformance Result

The official conformance runner version `0.1.16` lists 32 server scenarios for spec version `2025-11-25`. The verification is executed across the following runs using the `run_conformance.ps1` wrapper script:

### 5.1 Full Root Run
- **Command**:
  ```powershell
  powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099 --spec-version 2025-11-25 --output-dir bin\conformance-results-root --verbose
  ```
- **Output Directory**: `bin\conformance-results-root`
- **Result Metrics**: 30 scenario directories, 39 SUCCESS checks, 1 INFO check, 0 FAILED checks.
- **Excluded Scenarios**: `json-schema-2020-12` and `server-sse-polling` are not included in this run folder.

### 5.2 Full /sse Run
- **Command**:
  ```powershell
  powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099/sse --spec-version 2025-11-25 --output-dir bin\conformance-results-sse --verbose
  ```
- **Output Directory**: `bin\conformance-results-sse`
- **Result Metrics**: 30 scenario directories, 39 SUCCESS checks, 1 INFO check, 0 FAILED checks.
- **Excluded Scenarios**: `json-schema-2020-12` and `server-sse-polling` are not included in this run folder.

### 5.3 Supplemental json-schema-2020-12 Run
- **Command**:
  ```powershell
  powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099/sse --spec-version 2025-11-25 --scenario json-schema-2020-12 --output-dir bin\conformance-results-json-schema --verbose
  ```
- **Output Directory**: `bin\conformance-results-json-schema`
- **Result Metrics**: 1 scenario directory, 4 SUCCESS checks, 0 FAILED checks.
- **Check Details**:
  - `json-schema-2020-12-tool-found`: SUCCESS
  - `json-schema-2020-12-$schema`: SUCCESS
  - `json-schema-2020-12-$defs`: SUCCESS
  - `json-schema-2020-12-additionalProperties`: SUCCESS

### 5.4 Supplemental server-sse-polling Run
- **Command**:
  ```powershell
  powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099/sse --spec-version 2025-11-25 --scenario server-sse-polling --output-dir bin\conformance-results-sse-polling --verbose
  ```
- **Output Directory**: `bin\conformance-results-sse-polling`
- **Result Metrics**: 1 scenario directory, 0 SUCCESS checks, 3 INFO checks, 0 FAILED checks.
- **Classification**: `INFO_NOT_APPLICABLE`
- **Justification**: The bridge returns `application/json` for initialize/POST requests; the runner marks the POST-SSE priming event checks as not applicable (generating 3 INFO checks and 0 failures).

---

## 5.5 Automated Audit Evidence Verification Script

To audit and recompute the summary from raw `checks.json` files, run the following PowerShell command block from the repository root:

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

Interpretation:
- The AutoIt MCP Server UDF implementation has no failed checks across all executed applicable checks.
- The `server-sse-polling` scenario is recorded as INFO/not applicable for the current JSON POST bridge behavior, with 0 failed checks.

---

## 6. Client and HTTP/SSE Integration Verification

The local client transport and server-initiated callback behavior are verified by:

```powershell
bin\MCP-Client-Server-HTTP_test_x64.exe
```

Expected output:

```text
Mock server running on port 8091 in json mode
PASS: Test_HTTP_JSON_Mode
Mock server running on port 8092 in sse-post mode
PASS: Test_HTTP_SSE_POST_Mode
Mock server running on port 8093 in legacy-sse mode
PASS: Test_HTTP_Legacy_SSE_Fallback
Mock server running on port 8094 in server-initiated mode
PASS: Test_Server_Initiated_Features
PASS: Test_Client_Server_HTTP_All
```

This verifies project-level behavior for:

- JSON response mode
- POST-first SSE response mode
- Legacy GET-SSE fallback
- Server-initiated `roots/list`
- Server-initiated `sampling/createMessage`
- Server-initiated `elicitation/create`

Manual Bearer token behavior for HTTP/SSE client sessions is verified separately by:

```powershell
bin\test_mcp_auth_e2e_x64.exe
```

This test is normally launched by `build.ps1` after it starts the mock auth server and sets `MCP_TEST_SENTINEL_TOKEN`, `MCP_TEST_WRONG_TOKEN`, `MCP_TEST_RUN_ID`, and `MCP_TEST_AUTH_PORT` for the isolated run.

---

## 7. Audit Checklist

For an audit package, collect:

- Output of `powershell -ExecutionPolicy Bypass -File .\build.ps1`
- Output of `npx --yes @modelcontextprotocol/conformance --version`
- Output of `npx --yes @modelcontextprotocol/conformance list --server --spec-version 2025-11-25`
- Output of the official server conformance run
- The `bin\conformance-results*` directory from the audit run
- Relevant `bin\Logs\EverythingServer_*` files from the same timestamp
- The exact Git revision or archived workspace zip used for testing

Acceptance criteria:

- Local SDK gate: must pass with exit code `0`
- Official conformance gate: must be reported exactly as observed
- Tier-1 readiness claims require either 100% official conformance pass or an accepted expected-failures baseline approved by the target governance process
