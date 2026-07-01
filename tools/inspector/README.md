# Native Win32 MCP Inspector

The Native Win32 MCP Inspector is a native developer GUI tool for testing and debugging Model Context Protocol (MCP) servers. It runs entirely on the Windows Win32 API without external web browser dependencies, JavaScript runtimes, or Node/npx proxies.

This tool acts as a test client that connects to an MCP server over Stdio, SSE, or Streamable HTTP transport, runs the initialization handshake, queries capabilities, and allows interactive execution of tools, resources, and prompts.

---

## 1. Features

* **Multi-Transport Selection**: Supports Stdio (spawning local server processes via stdin/stdout redirection), SSE, and Streamable HTTP transports.
* **Handshake Negotiation**: Auto-negotiates protocol versions and capabilities on startup.
* **Capabilities Browser**: Populates a visual TreeView displaying discovered Tools, Resources, and Prompts.
* **JSON Parameter Console**: Renders JSON parameter templates based on tool schemas, allowing you to edit and send raw JSON request parameters.
* **Server Logs Notification**: Intercepts server-sent logging notifications (`notifications/message`) and progress logs (`notifications/progress`), rendering them in real-time.
* **Interactive Client Callbacks**: Automatically responds to server-initiated requests (`roots/list`, `sampling/createMessage`, `elicitation/create`) with mocked callback responses.
* **Manual Bearer Token Auth**: Adds optional `Authorization: Bearer <token>` headers for SSE and Streamable HTTP targets without persisting token values in saved sessions.
* **Raw JSON-RPC Stream & Stderr**: Shows all outgoing/incoming packets and process stderr data in a scrollable console.

---

## 2. Requirements

* Windows OS.
* Compiled or executable MCP server target (e.g. `bin\everything_server_x64.exe`).

---

## 3. How to Build

To compile the inspector, run the unified build script in the project root:

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

This compiles `tools\inspector\mcp_inspector.au3` to `bin\mcp_inspector_x64.exe` using `Aut2Exe_x64.exe`.

---

## 4. Usage Guide

1. Launch `bin\mcp_inspector_x64.exe`.
2. Enter the executable path of your target server (e.g., `bin\everything_server_x64.exe`) in the **Server Command** input field.
3. Enter startup parameters (e.g., `--root "Tests"`) in the **Arguments** field.
4. Click **Start Server**.
5. Once connected, select an item in the left-side TreeView panel (e.g. under `Tools`).
6. View the description, edit the pre-populated JSON template in the **JSON Parameters** console, and click **Execute**.
7. View the server's return payload in the **Output** panel.
8. Switch to the **JSON-RPC Logs & Stderr** tab to inspect raw client/server communications.
9. Click **Stop Server** to terminate the child process cleanly.

For SSE or Streamable HTTP targets that require a bearer token, set **Auth Mode** to `Bearer Token (Manual)` and enter the token before starting the connection. The Inspector validates the token before launch, redacts it from previews/logs/exports, and never writes it to saved session files.

---

## 5. Security Hardening & Trust Boundaries

The Win32 MCP Inspector is hardened with several safety and isolation features to protect developers against malicious or unverified third-party MCP servers:

* **Execution Preview & Fingerprinting**: If a server profile comes from an auto-detected configuration, custom file, or restored session, or if it violates normal boundaries (e.g. requires shell execution, has system environment variable overrides, uses remote endpoints, or has callback exposures), a modal **Execution Preview** dialog pops up. The developer must inspect and manually authorize the launch parameters. Fingerprints of authorized configurations are cached securely in-memory for the duration of the runtime session.
* **Same-Origin & Redirection Policy**: For network-based transports (SSE and Streamable HTTP), the client enforces a strict Same-Origin policy. Any server-directed redirects to absolute URLs are validated against the connection origin (scheme, host, and port). Any redirection attempting to pivot from a loopback address to a remote target is strictly blocked.
* **Insecure HTTP Mitigation**: Cleartext `http://` URLs are permitted for remote targets, but they trigger a security warning in the Execution Preview dialog requiring manual confirmation from the developer due to unencrypted traffic vulnerabilities.
* **Environment Variable Restorations**: Custom environment variable blocks are injected temporarily to the process environment scope and immediately restored/cleared right after launching the child process, preventing environmental pollution of the inspector process.
* **Auth Secret Handling**: Manual bearer tokens are treated as transient input, validated against the allowed bearer-token character set, redacted from logs and exported configs, and omitted from session persistence.

---

## 6. Client Callback Mocks

The Inspector exposes mock client capabilities to the server:
* **Roots Listing**: Allows the server to query local workspace paths.
* **Sampling**: Mock handler for LLM generation requests from the server (`sampling/createMessage`).
* **Elicitation**: Mock handler for user inputs (`elicitation/create`).

> [!IMPORTANT]
> These callback behaviors are designed strictly as developer mocks for testing server responses. They do **not** represent production client policy. The Options menu provides visual toggles to enable/disable these callbacks individually and to customize the exposed roots directory.

---

## 7. Session Recipe Schema (v1)

Session recipes are saved in a structured, validated schema version 1 format:
* **Schema Version**: `schema_version: 1`
* **Kind**: `inspector_automation_recipe`
* **Steps**: A strict list of steps representing methods (`initialize`, `ping`, `tools/list`, `tools/call`, `resources/list`, `resources/read`, `prompts/list`, `prompts/get`, `logging/setLevel`) with target identifiers, parameter structures, and assertions.
Any loaded or imported session recipe file is subjected to strict schema validation upon import.
