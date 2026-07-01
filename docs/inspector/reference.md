# AutoIt MCP Inspector Reference

Official component reference for the native Win32 MCP Inspector.

![Main Inspector Window](screenshots/win32_inspector_main.png)

## Overview

The AutoIt MCP Inspector is a native Windows GUI application for Model Context Protocol server development. It is built on the AutoIt MCP SDK, but it is a separate component with its own user interface, security model, configuration workflow, session automation, callback mocks, and release surface.

The Inspector connects to MCP servers, performs the initialization handshake, discovers advertised capabilities, lets you execute tools/resources/prompts, records JSON-RPC traffic, and can run repeatable assertion-based session recipes.

It covers the core MCP debugging workflow while adding Windows-native behavior and Inspector-specific QA features:

| Area | Browser/proxy-style inspector workflow | AutoIt MCP Inspector |
| --- | --- | --- |
| Runtime | browser/proxy-based toolchain | compiled native Win32 executable |
| Main target | general MCP server debugging | Windows-first server debugging and reference client behavior |
| Local launch | command supplied to the Node tool | command, args, working directory, environment, and config profile controlled in the GUI |
| Network transports | SSE / Streamable HTTP | SSE / Streamable HTTP through the SDK WinHTTP client |
| Auth focus | Inspector web/proxy authentication | optional manual Bearer token for the target MCP server |
| Automation | manual exploration | Session Editor, Run Console, assertions, delay, breakpoints, run exports |
| Safety | depends on the launcher and browser workflow | Execution Preview, launch fingerprinting, CWD validation, secret redaction, same-origin checks |
| Client callbacks | implementation-specific | visible debugger mocks for roots, sampling, and elicitation |

Use this Inspector when you need to test an MCP server under the same launch conditions used by real clients, inspect exact JSON-RPC traffic, verify security-sensitive behavior, or turn manual checks into repeatable recipes.

The SDK relationship is architectural: the Inspector consumes SDK client, protocol, transport, auth, and JSON functionality. The Inspector documentation describes the application behavior that sits above those reusable libraries.

## Build And Launch

From the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

The build creates the Inspector binary:

```text
bin\mcp_inspector_x64.exe
```

Launch that executable from Explorer or PowerShell. The Inspector also supports `/silent` and `/headless` for automated startup checks where modal restore or preview prompts must not block a test runner.

## Interface

The Inspector is organized around one connection pane and four working tabs.

### Connection Pane

The connection pane defines the current MCP target.

| Control | Purpose |
| --- | --- |
| `Transport` | Selects `Stdio`, `SSE`, or `Streamable HTTP`. |
| `Command/URL` | Executable path for Stdio, endpoint URL for SSE or Streamable HTTP. |
| `Arguments` | Command-line arguments for Stdio servers. |
| `Working Dir` | Optional process working directory for Stdio launches. |
| `Env (JSON)` | Optional JSON object of environment variables injected during launch. |
| `Auth Mode` | `None` or `Bearer Token (Manual)` for network targets. |
| `Start Server` / `Stop Server` / `Restart` | Target lifecycle controls. |
| `Export Config` | Copies a redacted MCP server config block. |
| `Save` / `Load` | Saves or restores Inspector connection sessions. |
| Config source/profile controls | Loads detected or custom MCP client profiles. |

![Connected Inspector](screenshots/win32_inspector_connected.png)

### Capabilities & Execution

This is the primary manual testing tab.

- The left TreeView groups discovered `Tools`, `Resources`, and `Prompts`.
- The details pane shows descriptions, schema information, and selected item metadata.
- The JSON editor contains the request parameters for the selected item.
- The action button executes a tool, reads a resource, or gets a prompt.
- The output pane shows the result returned by the server.

The Inspector deliberately exposes raw JSON instead of hiding everything behind generated forms. This makes malformed input, missing fields, wrong types, boundary values, and nested structures easy to test.

![Expanded Capabilities](screenshots/win32_inspector_expanded.png)

### JSON-RPC Logs & Stderr

This tab records the debugging evidence.

Filters:

- `Requests`
- `Responses`
- `Notifications`
- `Stderr`

Controls:

- `Clear Logs`
- `Copy Logs`
- `Server Log Level`

The log level selector sends `logging/setLevel` to the active server. The tab also displays server log notifications, progress notifications, raw request/response traffic, and child-process stderr for Stdio sessions.

![Logs Tab](screenshots/win32_inspector_logs_tab.png)

### Session Editor

The Session Editor creates and edits reusable automation recipes. A recipe is a schema-versioned JSON file with ordered steps.

Supported step types:

- `initialize`
- `ping`
- `tools/list`
- `tools/call`
- `resources/list`
- `resources/read`
- `resources/subscribe`
- `resources/unsubscribe`
- `prompts/list`
- `prompts/get`
- `logging/setLevel`

The editor supports creating, loading, saving, adding, editing, deleting, and reordering steps.

![Session Editor](screenshots/win32_inspector_session_editor.png)

### Run Console

The Run Console executes recipes.

Controls:

- `Run All`
- `Step Next`
- `Pause`
- `Stop`
- `Export Log`
- `Delay (ms)`

The detail panes show the request, response, and assertion log for the active step. Double-clicking a step toggles a breakpoint. A run pauses before a breakpoint step so you can inspect server state and logs.

![Run Console](screenshots/win32_inspector_run_console.png)

## Transports

### Stdio

Use Stdio when the server communicates through stdin/stdout and should be launched by the client.

Example:

```text
Transport:   Stdio
Command/URL: bin\everything_server_x64.exe
Arguments:   --root "Tests"
Working Dir:
Env (JSON):  {}
```

Stdio launch behavior:

1. The Inspector validates the command path.
2. If a working directory is supplied, it must exist.
3. `FileChangeDir()` must succeed before launch.
4. Environment variables from `Env (JSON)` are injected only for launch.
5. The original process environment and working directory are restored.
6. The server is started with stdin/stdout/stderr redirected.
7. The Inspector performs initialization and capability discovery.

If an explicit working directory is invalid, launch is rejected before the server process is spawned.

### SSE

Use SSE when the MCP server exposes an event stream endpoint.

Example:

```text
Transport:   SSE
Command/URL: http://127.0.0.1:8000/sse
Auth Mode:   None
```

Behavior:

1. Start the server yourself.
2. Enter the SSE endpoint URL.
3. The Inspector opens the stream.
4. It waits for the server endpoint event.
5. It sends JSON-RPC POST requests to the server-provided endpoint after same-origin validation.

### Streamable HTTP

Use Streamable HTTP for HTTP MCP servers.

Example:

```text
Transport:   Streamable HTTP
Command/URL: http://127.0.0.1:8000/mcp
Auth Mode:   None
```

Enter the actual MCP endpoint, not just the web server root. For many Python/FastMCP servers, a log line that says the web server listens on `http://127.0.0.1:8000` does not mean the MCP endpoint is `/`; it is often `/mcp`.

## Manual Bearer Token Auth

For HTTP/SSE targets that expect:

```text
Authorization: Bearer <token>
```

set:

```text
Auth Mode:    Bearer Token (Manual)
Bearer Token: <token>
```

Security behavior:

- Tokens are validated before headers are prepared.
- Header-injection characters such as CR/LF are rejected.
- Spaces, colons, null bytes, and invalid bearer-token characters are rejected.
- The token is never saved in Inspector session files.
- The token is redacted from logs and exports.
- The Execution Preview shows that auth is active but does not display the token value.

## Imported Client Configurations

The Inspector can load MCP server profiles from known client configuration locations and from custom files.

Supported sources include:

- Claude Desktop
- VS Code Cline
- Cursor Cline
- LM Studio
- Windsurf
- Continue JSON
- Continue YAML
- Custom JSON/TOML/YAML files

The purpose is to test the same command, arguments, working directory, environment, and transport settings used by real clients. Imported profiles cross a trust boundary; review the Execution Preview carefully before launch.

## Execution Preview

The Execution Preview is the Inspector's launch-safety gate.

It appears for risky or imported profiles, including:

- auto-detected external client profiles;
- custom config files;
- restored sessions;
- remote URLs;
- cleartext `http://` URLs;
- shell wrappers or command indirection;
- sensitive environment-variable overrides;
- active manual bearer auth;
- enabled mock callback exposure;
- suspicious or invalid CWD values.

![Execution Preview](screenshots/win32_security_warning.png)

The dialog shows:

- transport type;
- command or URL;
- arguments;
- working directory status;
- environment variables with secrets redacted;
- auth status with token redacted;
- enabled callback mocks;
- risk-specific warnings.

After approval, a structured launch fingerprint is cached in memory for the current Inspector process. Identical approved configurations do not repeatedly prompt during that runtime session. The cache is not persisted.

## Security Model

The Inspector is a developer tool, but it treats MCP server launch as security-sensitive.

Implemented protections:

- Stdio CWD fail-fast validation.
- Environment backup and restoration after Stdio launch.
- Secret redaction in UI logs, copied logs, and exported run logs.
- Log and payload size limits to reduce UI and memory exhaustion risk.
- Same-origin validation for network redirects and SSE endpoint resolution.
- Remote cleartext HTTP warning with manual confirmation.
- Manual Bearer token validation and non-persistence.
- Execution Preview for imported, restored, remote, auth-bearing, or risky profiles.
- Visible debugger labels for mock client callback responses.

These protections reduce accidental execution of surprising commands and make debugging evidence safer to share.

## Client Callback Mocks

Some MCP servers send requests back to the client. The Inspector provides debugger mocks for:

- `roots/list`
- `sampling/createMessage`
- `elicitation/create`

Use `Options > Mock Callbacks` to enable or disable each mock and to set a custom roots folder.

These are not production client policies. They are controlled test responses for server development, and logs label them as debugger mocks.

## Session Files

Connection sessions restore Inspector setup. They are not secret stores.

Saved session data includes:

- `schema_version`;
- transport;
- command or URL;
- arguments;
- working directory;
- redacted environment map;
- config source/profile/path metadata;
- auth mode.

Manual bearer token values are not persisted. When a session with manual bearer mode is loaded, the token field is empty and must be filled again.

## Session Recipe Schema

Automation recipes use schema version 1.

Example shape:

```json
{
  "schema_version": 1,
  "kind": "inspector_automation_recipe",
  "session_id": "session_conformance_checks",
  "name": "conformance_checks",
  "description": "Model Context Protocol full conformance unit tests",
  "steps": []
}
```

Each step contains:

- `uuid`
- `name`
- `type`
- `target`
- `description`
- `params`
- `assert`

The included example recipe is:

```text
tools\inspector\Sessions\conformance_checks.json
```

After build output is prepared, this recipe is also available under:

```text
bin\Sessions\conformance_checks.json
```

## Assertions

Assertions are simple checks against the response/result structure.

Common examples:

```json
{
  "status": "success",
  "has_key": "tools"
}
```

```json
{
  "status": "error"
}
```

Supported patterns include expecting success, expecting protocol/tool errors, checking that a key exists, and checking exact values for selected properties. The Run Console displays assertion output per step and includes it in redacted exports.

## Included Reference Servers

The SDK includes practical targets for Inspector testing.

| Server | Binary | Purpose |
| --- | --- | --- |
| Everything | `bin\everything_server_x64.exe` | Full capability demo: tools, resources, prompts, progress, logging, sampling, elicitation, conformance assets. |
| Filesystem | `bin\filesystem_server_x64.exe` | Root-restricted filesystem tools with optional read-only mode. |
| AutoIt | `bin\autoit_server_x64.exe` | Toolchain wrapper for Au3Check, Aut2Exe, AutoIt3, and watchdog status. |

Everything server examples:

- `echo` with `{"message":"Hello from Inspector"}`
- `add` with `{"a":2,"b":3}`
- `progress_demo` with `{"steps":5}`
- `log_demo` with `{"level":"info","message":"Inspector log test"}`
- `test_simple_text` with `{}`
- `test_tool_with_logging` with `{}`
- `test_tool_with_progress` with `{}`
- `test_sampling` with `{"prompt":"Summarize this test."}`
- `test_elicitation` with `{"message":"Please provide a sample value."}`

Resources include `file:///demo.txt`, `file:///demo.bin`, `test://static-text`, `test://static-binary`, and templates. Prompts include `style_prompt`, `test_simple_prompt`, and conformance prompt variants.

## Exporting Configuration

`Export Config` copies a redacted MCP server configuration block for the current target.

Stdio exports include:

- command;
- args;
- CWD when set;
- environment variables with secret values redacted.

Network exports include:

- transport type;
- URL.

Manual bearer tokens are not exported.

## Troubleshooting

### Stdio Server Does Not Start

Check the executable path, arguments, CWD, environment JSON, and whether the binary was compiled as a console executable. If CWD is invalid, the Inspector rejects launch before spawning the process.

### HTTP/SSE Connects To The Wrong Place

Use the MCP endpoint, not just the server root. A common Streamable HTTP endpoint is:

```text
http://127.0.0.1:8000/mcp
```

### SSE Connects But Calls Fail

Verify that the server sends a valid endpoint event and that the resulting POST endpoint is same-origin with the SSE stream URL.

### Bearer Auth Fails

Check that manual bearer mode is enabled, the token field is non-empty, the token uses valid bearer-token characters, and the server expects the standard Authorization header.

### Logs Are Missing Or Too Noisy

Use the filters and `Server Log Level`. Some servers ignore `logging/setLevel`; in that case, adjust server-side logging configuration.

### A Recipe Step Fails

Open the Run Console and inspect request, response, assertion log, duration, and surrounding JSON-RPC logs.

## Source Notes

This document describes the AutoIt MCP Inspector component. Its technical claims are derived from the local Inspector source code, SDK helper modules used by the Inspector, example servers, included session recipe, and screenshots in this documentation workspace.
