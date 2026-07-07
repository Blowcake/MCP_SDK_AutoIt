# Model Context Protocol SDK for AutoIt

The **AutoIt MCP SDK** is a self-contained AutoIt implementation of the Model Context Protocol (MCP). It lets AutoIt applications act as MCP servers or clients and includes reference servers, integration tests, conformance tooling, and a native Windows MCP Inspector.

The SDK targets the stable protocol version `2025-11-25` and keeps compatibility paths for older negotiated protocol versions where implemented by the client layer.

### 📢 Major Update (v1.2.0)
Version `1.2.0` introduces native **Windows Computer Use** automation and **Advanced au3Mythos syntax checking/diagnostics**:
* **Computer Use**: The reference server now supports inspecting control hierarchies (DOM-like DOM tree format) and window interaction callbacks (`inspect_window`, `manage_ui`), allowing state-of-the-art LLMs to automate tasks directly on Windows.
* **au3Mythos Diagnostics & Translation**: Integrates deep JSON diagnostics for compilation and syntax checking, alongside `au3check_lookup_line` to instantly trace preprocessed runtime statement lines back to original code snippets.

---

## Quick Start

Build and validate the project from the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

The build script performs the normal project gate:

- synchronizes the version from `project.json`;
- runs strict `Au3Check` validation;
- compiles tests, reference servers, and tools;
- generates Doxygen HTML documentation when Doxygen is available;
- runs the integration test suite.

Important build outputs:

```text
bin\everything_server_x64.exe
bin\filesystem_server_x64.exe
bin\autoit_server_x64.exe
bin\mcp_inspector_x64.exe
docs\doxygen\html\index.html
```

## Documentation Map

Start here depending on what you want to do:

| Goal | Documentation |
| --- | --- |
| Read the SDK API reference | `docs/doxygen/html/index.html` after running `build.ps1` |
| Use the native Inspector | `docs/inspector/index.md` |
| Learn the Inspector step by step | `docs/inspector/tutorial.md` |
| Look up Inspector behavior and security policy | `docs/inspector/reference.md` |
| Run conformance checks | `docs/CONFORMANCE_TESTING.md` and `docs/CONFORMANCE_TESTING_GUIDE.md` |
| Review framework validation status | `docs/SDK_FRAMEWORK_VALIDATION_MATRIX.md` |
| Check reference server verification | `docs/REFERENCE_SERVER_VERIFICATION.md` |
| Read release history | `CHANGELOG.md` |
| Contribute to the codebase | `CONTRIBUTING.md` |
| Open issues or pull requests | `.github/ISSUE_TEMPLATE/` and `.github/PULL_REQUEST_TEMPLATE.md` |
| Review third-party notices | `docs/THIRD_PARTY_LICENSES.md` |
| Review the project license | `LICENSE` |

## What Is Included

### SDK Libraries

The public UDF modules live in `src\Include`.

Core areas:

- `MCP.au3` - main SDK include wrapper.
- `MCP-Constants.au3` - protocol constants, versions, and log levels.
- `MCP-Core.au3` - shared JSON-RPC, sessions, framing, and helpers.
- `MCP-Server.au3` - server registration and request dispatch.
- `MCP-Client.au3` - client sessions and capability wrappers.
- `MCP-Transport-Stdio.au3` - Stdio transport.
- `MCP-Transport-SSE.au3` - SSE transport.
- `MCP-Transport-StreamableHTTP.au3` - Streamable HTTP transport.
- `MCP-Auth-OAuth.au3` - manual Bearer token auth support used by HTTP/SSE clients.
- `MCP-Validation.au3` - JSON Schema style parameter validation.
- `MCP-Logging.au3` - runtime logging and MCP log notifications.
- `MCP-LLM-Bridge.au3` - helper conversions for LLM tool schemas.

### Server Framework

The server framework supports:

- tool registration and `tools/call`;
- resource registration, resource templates, and resource reads;
- prompt registration and prompt retrieval;
- completions for supported prompt/resource arguments;
- server log and progress notifications;
- structured JSON-RPC errors;
- Stdio server operation for local MCP clients.

### Client Framework

The client framework supports:

- initialization and protocol negotiation;
- Stdio, SSE, and Streamable HTTP sessions;
- listing and calling tools;
- listing and reading resources;
- listing and getting prompts;
- request IDs, timeouts, and cancellation helpers;
- client callback hooks for `roots/list`, `sampling/createMessage`, and `elicitation/create`;
- optional auth data for HTTP/SSE requests.

Manual Bearer token auth is Phase A client-side support. Pass an auth map to `_MCP_Client_StartSSE()` or `_MCP_Client_StartStreamableHTTP()`:

```autoit
Local $mAuth[]
$mAuth["mode"] = "manual_bearer"
$mAuth["token"] = "your-rfc6750-b64token"

Local $mSession = _MCP_Client_StartStreamableHTTP("https://example.test/mcp", $mAuth)
```

The auth adapter validates RFC 6750 bearer-token characters, rejects CR/LF header injection, maps HTTP `401` and `403` responses to auth-specific client error constants, redacts secrets from SDK logs, and disables raw JSON log emission while auth-bearing sessions are active.

### Native MCP Inspector

The repository includes the **AutoIt MCP Inspector**, a native Win32 debugging and QA application built on top of the SDK client, protocol, transport, auth, and JSON layers.

It is treated as its own component inside the SDK repository because it has its own UI, security model, configuration import workflow, callback mocks, session automation, and release surface.

Inspector documentation:

- `docs/inspector/index.md`
- `docs/inspector/reference.md`
- `docs/inspector/tutorial.md`

Build output:

```text
bin\mcp_inspector_x64.exe
```

### Reference Servers

The repository includes practical MCP servers under `servers\`.

| Server | Path | Purpose |
| --- | --- | --- |
| Everything | `servers\everything` | Full capability demo with tools, resources, prompts, notifications, sampling, elicitation, and conformance assets. |
| Filesystem | `servers\filesystem` | Root-restricted filesystem server with read-only mode. |
| AutoIt | `servers\autoit` | AutoIt toolchain & automation wrapper for Au3Check, Aut2Exe, AutoIt3, inspect_window, manage_ui, and watchdog status. |

These servers are compiled by `build.ps1` and are used by the Inspector tutorial and integration tests.

## Repository Layout

```text
MCP_SDK_AutoIt\
|-- src\Include\                  SDK UDF modules
|-- servers\                      reference MCP servers
|-- Tests\                        unit and integration tests
|-- tools\inspector\              native MCP Inspector source and recipes
|-- docs\                         public documentation
|   |-- inspector\                Inspector component documentation
|   |-- doxygen\                  generated Doxygen output
|-- bin\                          compiled local build outputs
|-- Doxyfile                      Doxygen configuration
|-- build.ps1                     build, documentation, and test gate
|-- bump.ps1                      semantic version helper
|-- backup.ps1                    workspace backup helper
|-- project.json                  project metadata
```

## Build Requirements

Required:

- Windows.
- AutoIt installed under the standard path used by `build.ps1`.
- `Au3Check.exe`.
- `Aut2Exe_x64.exe`.
- `AutoIt3_x64.exe`.

Optional:

- Doxygen on `PATH`, or at `C:\Program Files\doxygen\bin\doxygen.exe`, for generated HTML API documentation.
- Python for bridge/test helpers that use Python scripts.

The build script compiles MCP servers as console applications because Stdio MCP communication requires working `stdin`, `stdout`, and `stderr` streams. The Inspector itself is compiled as a GUI application.

## Doxygen

Doxygen is configured through `Doxyfile`.

Current Doxygen input:

```text
src
README.md
docs/inspector/index.md
docs/inspector/reference.md
docs/inspector/tutorial.md
```

The generated entry point is:

```text
docs\doxygen\html\index.html
```

The README is used as the Doxygen main page, so this file should stay concise and navigation-oriented.

## Development Rules

Development standards are documented in `CONTRIBUTING.md`.

Important project rules:

- Use `Opt("MustDeclareVars", 1)`.
- Keep variables explicitly declared.
- Propagate failures with `SetError` where appropriate.
- Keep public functions documented with Doxygen-compatible headers.
- Compile Stdio MCP servers with `/console`.
- Run `build.ps1` before treating changes as complete.

## Third-Party UDFs

The AutoIt MCP SDK is released under the MIT License. See:

```text
LICENSE
```

The SDK vendors selected upstream AutoIt UDF dependencies in `src\Include` so the project remains self-contained.

| Dependency | Upstream project |
| --- | --- |
| `JSON.au3` | `https://github.com/Sylvan86/autoit-json-udf` |
| `WinHttp.au3`, `WinHttpConstants.au3` | `https://github.com/dragana-r/autoit-winhttp` |

License and attribution details are maintained in:

```text
docs\THIRD_PARTY_LICENSES.md
```

## Typical Workflows

### Build Everything

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

### Start The Inspector

```powershell
.\bin\mcp_inspector_x64.exe
```

### Run The Everything Server Through The Inspector

Use these Inspector settings:

```text
Transport:   Stdio
Command/URL: bin\everything_server_x64.exe
Arguments:   --root "Tests"
Auth Mode:   None
```

### Run Conformance Documentation

See:

```text
docs\CONFORMANCE_TESTING.md
```

### Test Manual Bearer Auth

The normal build gate starts the Python auth mock server and runs:

```text
bin\test_mcp_auth_e2e_x64.exe
```

This verifies token validation, missing/wrong/correct bearer flows, sanitized auth errors, and auth log-safety state reset.
