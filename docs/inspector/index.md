# AutoIt MCP Inspector

The AutoIt MCP Inspector is a native Win32 application for testing and debugging Model Context Protocol servers on Windows. It connects to servers over Stdio, SSE, or Streamable HTTP, performs the MCP initialization handshake, discovers tools/resources/prompts, executes requests, records JSON-RPC traffic, and runs repeatable session recipes.

![Main Inspector Window](screenshots/win32_inspector_main.png)

## Start Here

Build the project from the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

Launch the Inspector:

```text
bin\mcp_inspector_x64.exe
```

For a first connection, use the included Everything server:

```text
Transport:   Stdio
Command/URL: bin\everything_server_x64.exe
Arguments:   --root "Tests"
Auth Mode:   None
```

## Documentation

- [Tutorial](tutorial.md) - step-by-step walkthrough using the included reference servers.
- [Reference](reference.md) - complete behavior, transport, security, auth, and automation reference.

## Capabilities

- Stdio, SSE, and Streamable HTTP connections.
- Native Windows UI without a browser or Node proxy.
- Capability browsing for tools, resources, and prompts.
- Raw JSON parameter editing and response inspection.
- JSON-RPC log and stderr capture with secret redaction.
- Execution Preview for imported, restored, remote, auth-bearing, or risky profiles.
- Same-origin checks for network endpoints and redirects.
- Optional manual Bearer token auth for HTTP/SSE targets.
- Mock client callbacks for roots, sampling, and elicitation.
- Session recipe editor with assertions, delay, breakpoints, run console, and log export.

## Included Targets

The repository includes reference servers that are useful Inspector targets:

| Server | Binary | Use |
| --- | --- | --- |
| Everything | `bin\everything_server_x64.exe` | Full capability demo and conformance target. |
| Filesystem | `bin\filesystem_server_x64.exe` | Root-restricted filesystem tools. |
| AutoIt | `bin\autoit_server_x64.exe` | AutoIt toolchain wrapper for syntax checks, compilation, execution, and watchdog status. |

## Security Model

The Inspector is a developer tool, but server launch and imported configuration are treated as security-sensitive. Review the Execution Preview before launching imported profiles, remote URLs, cleartext HTTP targets, shell-wrapper commands, custom environment blocks, or auth-bearing sessions.

Manual Bearer tokens are transient input: they are validated before use, redacted from logs and exports, and not saved in session files.
