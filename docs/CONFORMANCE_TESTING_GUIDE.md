# AutoIt MCP SDK Conformance Testing & Verification Audit Guide

This document serves as an exhaustive, step-by-step verification guide for auditors and maintainers to reproduce and audit the Model Context Protocol (MCP) UDF SDK for AutoIt against the official MCP conformance suite.

For component validation and reference server details, see:
- [SDK Framework Validation Matrix](SDK_FRAMEWORK_VALIDATION_MATRIX.md)
- [Reference Server Verification Guide](REFERENCE_SERVER_VERIFICATION.md)
 

Following this guide, an independent auditor will be able to set up the environment, build the binaries, run the conformance test suite, and achieve identical results (0 failed checks across all executed applicable checks; server-sse-polling is classified as INFO/not applicable) for the 2025-11-25 specification.

---

## 1. Conformance Verification Context

* Target SDK: Model Context Protocol (MCP) UDF SDK for AutoIt (v1.0.2)
* Target Spec Version: 2025-11-25
* Test Runner Version: @modelcontextprotocol/conformance 0.1.16
* Audit Environment: Windows 10/11 x64
* Audited Conformance Result: PASS (0 failed checks across all executed applicable checks; server-sse-polling is classified as INFO/not applicable for the current JSON POST bridge behavior)

### Conformance Testing Architecture
The official @modelcontextprotocol/conformance runner tests server implementations by acting as an MCP client and initiating connections via HTTP/SSE. 

Since the native AutoIt Everything Server executes on local standard I/O (Stdio), we deploy a multi-threaded Stdio-to-SSE Bridge Helper (mcp_stdio_sse_bridge.py). This bridge acts as the SSE web server endpoint for the test runner, spawning the compiled AutoIt server binary as a child process and routing all JSON-RPC frames bidirectionally between HTTP/SSE and Stdio.

```mermaid
graph LR
    Runner[Official Conformance Runner] -- HTTP POST / SSE GET --> Bridge[Python Stdio-SSE Bridge]
    Bridge -- Stdio stdin/stdout --> Server[AutoIt Everything Server]
```

---

## 2. Prerequisites & Environment Setup

Ensure the following runtimes and compilers are installed on the audit machine:

### 2.1 Compiler and UDF SDK
* AutoIt3: Complete suite installed at C:\Program Files (x86)\AutoIt3\.
  * Ensure the compiler Aut2Exe_x64.exe and syntax checking tool Au3Check.exe are present.
* Doxygen (Optional): Standard documentation generator, used to build reference API docs from source comments. Preferred project reference: https://github.com/doxygen/doxygen

### 2.2 Test Runner & Runtimes
* Node.js & npm: Node.js v18.0.0 or later.
* Python 3.x: Added to system PATH (used for the Stdio-to-SSE bridge and mock testing).

Verify the runner and runtimes are accessible from your terminal:
```powershell
node --version
npm --version
python --version
npx --yes @modelcontextprotocol/conformance --version
```

---

## 3. Reference Tools, Helpers, and Test Files

All file paths are relative to the project root: `[project_root]\`

### 3.1 SDK Core Sources
* src/Include/MCP.au3 - Primary header file.
* src/Include/MCP-Core.au3 - JSON-RPC framing and core session management.
* src/Include/MCP-Server.au3 - Server method dispatching and registration.
* src/Include/MCP-Client.au3 - Client session management and callback triggers.
* src/Include/MCP-Transport-Stdio.au3 - Standard I/O stream handler.
* src/Include/MCP-Transport-StreamableHTTP.au3 - POST-first HTTP / SSE client transport handler.
* src/Include/MCP-Auth-OAuth.au3 - Manual Bearer token auth adapter for HTTP/SSE client sessions.

### 3.2 Reference Servers and Mock Helpers
* servers/everything/everything_server.au3 - The compiled server containing all standard tools, resources, templates, prompts, progress indicators, sampling requests, and custom settings.
* Tests/mcp_stdio_sse_bridge.py - A multi-threaded, robust Python helper that bridges Stdio to/from an HTTP/SSE interface. It handles Mcp-Session-Id resolution via query parameters and headers, ensuring no request collisions.
* Tests/mcp_http_test_server.py - A mock Python server providing configurable JSON-RPC, SSE, and server-initiated responses for client-side testing.
* Tests/test_mcp_auth_server.py - A mock Python auth server used by the manual Bearer token E2E test.

---

## 4. Step-by-Step Verification Procedure

Execute the following steps in sequence:

### Step 1: Clean & Build the Project
Open a PowerShell console in the project root and execute the build script to compile all test and server binaries:

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

**Auditor Verification Checkpoint**:
1. The build script must run successfully and exit with code 0.
2. The stdout must display:
   * SUCCESS: Au3Check passed on all files.
   * SUCCESS: Doxygen documentation generated. (if Doxygen is installed)
   * SUCCESS: All integration tests passed.
   * Build completed successfully.
3. Verify that the compiled target executable bin\everything_server_x64.exe exists and is non-empty.

---

### Step 2: Start the Stdio-to-SSE Bridge Daemon
The official runner connects to the server via SSE. Start the bridge daemon to wrap the compiled server binary:

```powershell
python Tests\mcp_stdio_sse_bridge.py --command bin\everything_server_x64.exe --port 8099
```

**Auditor Verification Checkpoint**:
1. The console must print:
   ```text
   Full-transport Bridge HTTP/SSE Server running on http://127.0.0.1:8099
   ```
2. The process stays active in the background, listening for HTTP requests on port 8099.

---

### Step 3: Run the Conformance Verification Runs

> [!IMPORTANT]
> **Directory Hygiene and Audit Validity**: The test runner generates timestamped subdirectories inside the specified output directory. If older/stale folders exist in the target directory, recursive checks analysis will include old results, invalidating the current audit. 
> 
> Therefore, **the target output directory must be completely cleared before starting any run**. The `run_conformance.ps1` wrapper script implements this automatically by recursively deleting and recreating the `--output-dir` before invoking the runner.

The runner version 0.1.16 lists 32 server scenarios for 2025-11-25. Note that on Windows, Node.js has a known libuv teardown race condition that can cause process exit crashes (Assertion failed: !(handle->flags & UV_HANDLE_CLOSING), file src\win\async.c). To avoid exit code failures, we run all conformance tests using the provided wrapper script `Tests\run_conformance.ps1` which executes the runner, parses `checks.json` results to confirm 0 failures, and returns exit code 0 if all tests passed. Because some scenarios require specific transport profiles, we run the suite in separate, explicit steps:

#### Run A: Full Root Run
Executes the main conformance suite against the root URL:
```powershell
powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099 --spec-version 2025-11-25 --output-dir bin\conformance-results-root --verbose
```
**Auditor Verification Checkpoint**:
- Creates 30 result folders under bin\conformance-results-root\.
- Total check metrics: 39 SUCCESS checks, 1 INFO check, 0 FAILED checks.
- Missing from this folder: json-schema-2020-12 and server-sse-polling.

#### Run B: Full /sse Run
Executes the main conformance suite against the SSE path:
```powershell
powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099/sse --spec-version 2025-11-25 --output-dir bin\conformance-results-sse --verbose
```
**Auditor Verification Checkpoint**:
- Creates 30 result folders under bin\conformance-results-sse\.
- Total check metrics: 39 SUCCESS checks, 1 INFO check, 0 FAILED checks.
- Missing from this folder: json-schema-2020-12 and server-sse-polling.

#### Run C: Supplemental json-schema-2020-12 Scenario
Executes the specific JSON Schema draft 2020-12 validation scenario:
```powershell
powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099/sse --spec-version 2025-11-25 --scenario json-schema-2020-12 --output-dir bin\conformance-results-json-schema --verbose
```
**Auditor Verification Checkpoint**:
- Creates 1 result folder under bin\conformance-results-json-schema\.
- Total check metrics: 4 SUCCESS checks, 0 FAILED checks.
- Verifies draft-2020-12 schema validation constraints: JsonSchema2020_12ToolFound, JsonSchema2020_12$Schema, JsonSchema2020_12$Defs, and JsonSchema2020_12AdditionalProperties.

#### Run D: Supplemental server-sse-polling Scenario
Executes the polling reconnection checks:
```powershell
powershell -ExecutionPolicy Bypass -File Tests\run_conformance.ps1 server --url http://127.0.0.1:8099/sse --spec-version 2025-11-25 --scenario server-sse-polling --output-dir bin\conformance-results-sse-polling --verbose
```
**Auditor Verification Checkpoint**:
- Creates 1 result folder under bin\conformance-results-sse-polling\.
- Total check metrics: 0 SUCCESS checks, 3 INFO checks, 0 FAILED checks.
- Classified as INFO_NOT_APPLICABLE: The bridge returns application/json responses on initialize POST requests, so priming event tests are skipped. This is normal and correct for this setup.

Once all runs are completed, terminate the Python bridge process with Ctrl+C.

---

### Step 4: Run E2E Integration and Callback Tests
Verify client-side connectivity, SSE fallbacks, and server-initiated callbacks (roots/sampling/elicitation):

```powershell
bin\MCP-Client-Server-HTTP_test_x64.exe
```

**Auditor Verification Checkpoint**:
1. The console output must print exactly:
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
2. The binary exits with code 0.

---

### Step 5: Run Manual Bearer Auth E2E Verification

The normal `build.ps1` gate starts `Tests\test_mcp_auth_server.py` on a dynamic loopback port, injects run-scoped test tokens through environment variables, and executes:

```powershell
bin\test_mcp_auth_e2e_x64.exe
```

This verifies:

- RFC 6750 bearer-token header formatting.
- CR/LF, null-byte, whitespace, colon, empty, and over-length token rejection.
- Missing-token `401` and wrong-token `403` error mapping.
- Successful authenticated SSE connection and initialize POST.
- Structural mock-server observations for the isolated run ID.
- Reset of auth log-safety state after the authenticated session closes.

When running this binary outside `build.ps1`, provide `MCP_TEST_SENTINEL_TOKEN`, `MCP_TEST_WRONG_TOKEN`, `MCP_TEST_RUN_ID`, and `MCP_TEST_AUTH_PORT`, and start the Python auth server first.

---

## 6. Audit Checklist for Artifact Verification

To compile a verification archive for compliance packaging, gather the following artifacts:

1. **Build Log**: Save the terminal output of build.ps1.
2. **Audit Summary JSON**: Verify that bin\conformance-results-audit-summary.json exists and accurately represents the runs.
3. **Conformance Results Directories**: Zip the root, sse, json-schema, and sse-polling folders under bin\.
4. **Bridge Console Log**: Confirm that the bridge stderr log does not contain any Python tracebacks for client disconnects, only clean log entries.
5. **Git Revision**: Record the exact Git commit SHA:
   ```powershell
   git rev-parse HEAD
   ```
