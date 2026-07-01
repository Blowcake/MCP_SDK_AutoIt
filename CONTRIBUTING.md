# Contributing to AutoIt MCP SDK

Thank you for contributing to the AutoIt Model Context Protocol (MCP) SDK. This document describes the standards, commands, and verification gates expected for code and documentation changes.

---

## 1. Development Environment Setup

Use a Windows development machine. The normal project gate is `build.ps1`, so contributors should install the same tools it expects.

Required for the build gate:

- **AutoIt3** installed under `C:\Program Files (x86)\AutoIt3\`.
- `Au3Check.exe`.
- `Aut2Exe_x64.exe`.
- `AutoIt3_x64.exe`.
- **Python 3** on `PATH`, used by HTTP/SSE and auth E2E mock servers.

Current validated AutoIt toolchain:

- AutoIt3 `3.3.18.0`
- Au3Check `3.3.18.0`
- Aut2Exe_x64 `3.3.18.0`

Other AutoIt versions may work, but they are not currently part of the validated contributor environment.

Optional but recommended:

- **Doxygen** on `PATH`, or at `C:\Program Files\doxygen\bin\doxygen.exe`, for generated HTML API documentation.
- **Node.js/npm** when running the official `@modelcontextprotocol/conformance` suite documented under `docs\CONFORMANCE_TESTING*.md`.

---

## 2. Coding Standards and Guidelines

All AutoIt source files (`.au3`) in this project must adhere strictly to these coding standards:

### 2.1 Strict Scope and Scoping (`MustDeclareVars`)
- Every executable script and test file must use `Opt("MustDeclareVars", 1)`.
- Include-only UDF files must remain compatible with strict declaration checks run by `Au3Check -d`.
- All variables inside functions MUST be declared with `Local` scope.
- Global variable declarations inside functions are strictly prohibited unless you are modifying a documented singleton or shared state.

### 2.2 Hungarian Notation
You must prefix all variable names to indicate their type, preventing `Variant Type Mismatch` runtime errors:
- `$sName` (String)
- `$iCount` (Integer / Count)
- `$bStatus` (Boolean)
- `$aList` (Array)
- `$mMap` (Map)
- `$hWin` (Handle)
- `$oObject` (Object)
- `$fVal` (Float / Double)

### 2.3 Error Propagation (`SetError`)
Functions must propagate errors explicitly instead of returning only simple `False` values.
- **Failure Pattern**: `Return SetError(iErrorCode, iExtendedCode, vReturnValue)`
- Callers must check `@error` immediately after calling functions that document failure modes:
  ```autoit
  Local $hSession = _MCP_Client_StartStreamableHTTP("http://127.0.0.1:8099/mcp")
  If @error Then
      ; Handle error based on @error and @extended.
  EndIf
  ```

### 2.4 Documentation Headers (Doxygen)
All public functions must have a standard Doxygen-compatible comment header block:
```autoit
; #FUNCTION# ====================================================================================================================
; Name...........: _MCP_FunctionName
; Description ...: Summary of what the function does.
; Syntax.........: _MCP_FunctionName($sParam1[, $iParam2 = 0])
; Parameters ....: $sParam1 - Purpose of the first parameter.
;                  $iParam2 - Purpose of the second parameter.
; Return values .: True on success, False on failure and sets:
;                  |@error = 1 - Parameter validation failed
;                  |@error = 2 - Transport error
; Author ........: Harald Frank
; Modified.......:
; ===============================================================================================================================
```

### 2.5 Security-Sensitive Code

When touching transports, process launch, filesystem access, auth, logging, or Inspector session/config handling:

- Redact secrets before writing logs, copied logs, exports, or diagnostic output.
- Reject CR/LF header injection and other control-character injection paths.
- Preserve same-origin checks for SSE and Streamable HTTP redirects/endpoints.
- Keep path checks rooted and canonicalized for filesystem operations.
- Add or update negative tests for rejected inputs, not only success-path tests.

---

## 3. Project Lifecycle Commands

We use three standard PowerShell scripts to manage the project lifecycle:

- **Build and Validate**: Run `.\build.ps1` in the project root.
  - Synchronizes version constants from `project.json` where `@SYNC_VERSION@` markers exist.
  - Runs strict syntax checks (`Au3Check -d -w 1 -w 2 -w 3 -w 4 -w 5 -w 6 -w 7`) on SDK, tests, servers, and tools, excluding vendored WinHttp files.
  - Compiles tests, reference servers, and tools to `bin\`.
  - Generates Doxygen HTML documentation when Doxygen is available.
  - Starts the auth mock server and runs the ordered E2E integration test suite.
  - Fails on `Au3Check` errors, compilation failures, or test failures. Warnings are printed and should be resolved before release-quality work is treated as complete.
- **Bump Version**: Run `.\bump.ps1 [patch|minor|major]` to safely increment the SemVer version in `project.json`. Do not edit the version manually.
- **Backup**: Run `.\backup.ps1` to create an intelligent, timestamped project archive in the workspace parent `_Backups` folder.

Useful build environment flags:

- `MCP_SKIP_TESTS=1` skips the E2E test execution phase after compilation.
- `MCP_KEEP_BUILD_LOGS=1` preserves local logs under `bin\Logs`; otherwise `build.ps1` removes them at the end.

---

## 4. Testing Guidelines

When adding new tests or features:
- Test scripts must reside in the `Tests\` directory.
- AutoIt test scripts are compiled as console executables under `bin\`.
- Test scripts must output standardized prefixes via `ConsoleWrite`:
  - Success: `PASS: [TestName]`
  - Failure: `FAIL: [TestName] - [Reason]`
- Test scripts must exit with a non-zero exit code (e.g. `Exit 1`) if any assertions fail, and `Exit 0` on success.

The current ordered local integration gate runs:

- `MCP-Protocol_test_x64.exe`
- `MCP-Protocol-Negative_test_x64.exe`
- `MCP-Client-Server_test_x64.exe`
- `MCP-Client-Server-HTTP_test_x64.exe`
- `filesystem_server_test_x64.exe`
- `filesystem_server_security_test_x64.exe`
- `autoit_server_test_x64.exe`
- `test_mcp_auth_e2e_x64.exe`

Auth E2E tests are normally launched by `build.ps1`, which starts `Tests\test_mcp_auth_server.py` on a dynamic loopback port and sets `MCP_TEST_SENTINEL_TOKEN`, `MCP_TEST_WRONG_TOKEN`, `MCP_TEST_RUN_ID`, and `MCP_TEST_AUTH_PORT` for the run. If you execute `bin\test_mcp_auth_e2e_x64.exe` manually, start the Python auth server and provide those variables yourself.

Official MCP conformance testing is separate from the local build gate. Follow `docs\CONFORMANCE_TESTING.md` and `docs\CONFORMANCE_TESTING_GUIDE.md` when changing protocol behavior or the Everything reference server.

---

## 5. Documentation Guidelines

Update documentation in the same change when behavior, public APIs, security policy, test procedures, release notes, or user workflows change.

Common documentation targets:

- `README.md` for project overview, public modules, and common workflows.
- `docs\inspector\*.md` and `tools\inspector\README.md` for Inspector UI or security behavior.
- `docs\CONFORMANCE_TESTING.md` and `docs\CONFORMANCE_TESTING_GUIDE.md` for verification procedure changes.
- `docs\SDK_FRAMEWORK_VALIDATION_MATRIX.md` for validation coverage changes.
- `CHANGELOG.md` for release-facing changes.
