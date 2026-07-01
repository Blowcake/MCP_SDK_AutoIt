# Comprehensive Conformance Reference Server (everything)

This directory contains the Everything MCP Server, a comprehensive reference implementation of the Model Context Protocol (MCP) server capabilities in AutoIt using the `MCP_SDK_AutoIt` UDF library.

---

## 1. Purpose

The Everything server serves as a full-coverage test asset to demonstrate, validate, and verify the complete protocol features supported by the SDK. It is designed to work with the official `@modelcontextprotocol/conformance` test suite.

---

## 2. Transport Model

The server supports two communication transport configurations:

1. **Native Standard I/O (Stdio)**: The server listens directly on standard input and writes standard output using standard newline-terminated raw JSON-RPC frames.
2. **HTTP/SSE Bridge**: For testing against external HTTP/SSE clients (such as the conformance runner), a Python bridge (`Tests/mcp_stdio_sse_bridge.py`) wraps the compiled executable, translating bidirectional requests between HTTP/SSE and standard I/O.

---

## 3. Compilation and Startup

### 3.1 Compilation (Aut2Exe)
The reference server must be compiled as a native 64-bit console application. You can compile it using `Aut2Exe_x64.exe` from the command line:

```powershell
& "C:\Program Files (x86)\AutoIt3\Aut2Exe\Aut2Exe_x64.exe" /in "servers\everything\everything_server.au3" /out "bin\everything_server_x64.exe" /nopack /comp 2 /x64 /console
```

* **`/x64`**: Compiles the binary to target native 64-bit environments, preventing memory structure mismatches.
* **`/console`**: Compiles the binary as a Console-mode application. This is **absolutely required** because the Model Context Protocol stdio transport depends on standard streams (`stdout`/`stdin`) to exchange JSON-RPC messages. Compiling in GUI mode will silence these streams and cause communication to stall.

### 3.2 IDE Integration Considerations (SciTE)
When developing or exploring this reference server using the SciTE AutoIt editor, please note that executing (F5) or compiling (F7) the source file directly via default editor configurations is not recommended. 

By default, SciTE may compile the script as a 32-bit GUI application. This silences the console streams, breaking the standard I/O communication channel required by the MCP host. To prevent execution hangs or architecture mismatches, always compile using the command-line parameters listed in Section 3.1, or run the project-wide `build.ps1` script.

### 3.3 Direct Stdio Execution
Once compiled, you can start the server binary directly:
```powershell
& "bin\everything_server_x64.exe" --root "Tests"
```

### 3.4 Stdio-to-SSE Bridge Execution
To wrap the Everything server in the HTTP/SSE bridge on port 8099:
```powershell
python Tests\mcp_stdio_sse_bridge.py --command bin\everything_server_x64.exe --port 8099
```

For complete step-by-step instructions on setting up and running conformance audits, see the [Conformance Testing Guide](../../docs/CONFORMANCE_TESTING_GUIDE.md).

---

## 4. Feature Coverage List

The Everything server registers and implements the following protocol capabilities:

- **Tools**: `echo` (basic text), `add` (numbers), `progress_demo` (progress token tracking), `log_demo` (logging levels).
- **Resources**: Static text resources, base64-encoded binary blob resources, and dynamic URI-based resource templates (e.g., `file:///{path}`).
- **Prompts**: Prompt templates (with/without arguments) and auto-completion callbacks for prompt inputs.
- **Notifications**: Logging notification routing and progress notification updates.
- **Server-Initiated Requests**: Server-to-client sampling requests (`sampling/createMessage`) and parameter elicitation prompts (`elicitation/create`).
- **JSON Schema Validation**: Standard parameter validation, including supplemental draft-2020-12 constraints.

---

## 5. Conformance Status

- **Audited Metrics**: The server successfully passes the official conformance runs under spec version 2025-11-25. The root and /sse runs produce 30 scenario folders each with 39 SUCCESS checks and 1 INFO check (and 0 FAILED checks).
- **Supplemental Runs**: `json-schema-2020-12` produces 4 SUCCESS checks; `server-sse-polling` is classified as `INFO_NOT_APPLICABLE` (0 failed) due to JSON POST response semantics.
- **Links**: Refer to the following documentation files for audit logs and validation details:
  - [Conformance Testing Details](../../docs/CONFORMANCE_TESTING.md)
  - [Auditor Verification Guide](../../docs/CONFORMANCE_TESTING_GUIDE.md)
  - [SDK Validation Matrix](../../docs/SDK_FRAMEWORK_VALIDATION_MATRIX.md)

---

## 6. Non-Goals

- **Not a Production Template**: This server is heavily loaded with testing and diagnostic endpoints and is not intended to serve as a secure, minimal production server. Use `filesystem` or `autoit` servers as starting points for simple production servers.
- **No Downstream Certification**: Successful conformance certification of this reference server does not automatically certify downstream servers implemented by SDK users. Downstream implementations must be validated independently.
