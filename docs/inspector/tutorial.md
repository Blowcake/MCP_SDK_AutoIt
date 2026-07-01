# AutoIt MCP Inspector Tutorial

A practical walkthrough for first-time users of the native Win32 MCP Inspector.

The Inspector is its own debugging application built on the AutoIt MCP SDK. This tutorial uses the included example servers so you can learn the Inspector without preparing a separate MCP project first. By the end, you will have connected to a server, called tools, inspected resources and prompts, reviewed JSON-RPC logs, tested notifications, enabled callback mocks, and executed an automated session recipe.

## Before You Start

Build the project from the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

This creates the Inspector and example server binaries under `bin\`.

Open:

```text
bin\mcp_inspector_x64.exe
```

You should see the native Inspector window.

![Main Inspector Window](screenshots/win32_inspector_main.png)

## Tutorial 1: Connect To The Everything Server

The Everything server is the best first target because it exposes tools, resources, prompts, logging, progress notifications, and callback test cases.

In the connection pane, enter:

```text
Transport:   Stdio
Command/URL: bin\everything_server_x64.exe
Arguments:   --root "Tests"
Working Dir:
Env (JSON):  {}
Auth Mode:   None
```

Click `Start Server`.

If the Execution Preview appears, review it and confirm only if the command, arguments, CWD, environment, and callback exposure match what you expect.

![Execution Preview](screenshots/win32_security_warning.png)

After connection, the Inspector initializes the server and loads the capability tree.

![Connected Inspector](screenshots/win32_inspector_connected.png)

## Tutorial 2: Call A Simple Tool

Expand `Tools` and select `echo`.

The right side shows the tool details and its input schema. In the JSON parameter editor, use:

```json
{
  "message": "Hello from the AutoIt MCP Inspector"
}
```

Click `Execute Tool`.

The output pane should show the echoed text. This confirms that Stdio launch, initialization, capability discovery, JSON parameter handling, `tools/call`, and response rendering are working.

![Tool Selected](screenshots/win32_inspector_tool_selected.png)

![Tool Executed](screenshots/win32_inspector_tool_executed.png)

Now select `add` and use:

```json
{
  "a": 2,
  "b": 3
}
```

The result should be `5`.

## Tutorial 3: Read Resources And Get Prompts

Expand `Resources` and select:

```text
test://static-text
```

Click the resource action button. The output pane should show the resource content returned by the server.

Now expand `Prompts` and select:

```text
test_simple_prompt
```

Click the prompt action button. The output pane should show the generated prompt messages.

For an argument-based prompt, select `style_prompt` and use:

```json
{
  "style": "concise"
}
```

This shows how the same tab covers all three MCP capability groups: tools, resources, and prompts.

![Expanded Capabilities](screenshots/win32_inspector_expanded.png)

## Tutorial 4: Inspect JSON-RPC Logs

Switch to `JSON-RPC Logs & Stderr`.

Enable the filters you care about:

- `Requests` to see what the Inspector sent.
- `Responses` to see what the server returned.
- `Notifications` to see server log/progress notifications.
- `Stderr` to see child-process stderr for Stdio servers.

Run the `log_demo` tool with:

```json
{
  "level": "info",
  "message": "Visible from the Inspector log tab"
}
```

Then run `progress_demo` with:

```json
{
  "steps": 5
}
```

Return to the log tab and review the notification traffic.

![Logs Tab](screenshots/win32_inspector_logs_tab.png)

If debug logs are missing, use `Server Log Level` and send a more verbose level. If the server ignores `logging/setLevel`, change logging in the server itself.

## Tutorial 5: Test Client Callback Mocks

Some servers call back into the client. This Inspector makes those debugger mocks visible and controllable.

Open:

```text
Options > Mock Callbacks
```

Enable:

- Roots Listing
- Sampling
- Elicitation

For roots, set a folder you are willing to expose to the test server.

Now select `test_sampling` and use:

```json
{
  "prompt": "Summarize why callback mocks are useful for MCP server testing."
}
```

Then select `test_elicitation` and use:

```json
{
  "message": "Please provide a sample username and email."
}
```

Inspect the output and logs. The callback responses are labeled as debugger mocks. Treat them as test behavior, not production client policy.

## Tutorial 6: Use The Session Recipe Runner

Open the `Session Editor` tab.

Load the included recipe:

```text
tools\inspector\Sessions\conformance_checks.json
```

If you are using the built output copy, load:

```text
bin\Sessions\conformance_checks.json
```

The recipe contains steps for initialization, ping, tool listing, a simple tool call, an expected error tool call, resource listing, resource reading, prompt listing, and prompt retrieval.

![Session Editor](screenshots/win32_inspector_session_editor.png)

Switch to `Run Console` and click `Run All`.

Watch the status column:

- `Passed` means the request and assertion succeeded.
- `Failed` means the response or assertion did not match expectations.
- `Running` marks the active step.
- `Queued` marks steps not yet executed.

Select a step to inspect its request, response, and assertion log.

![Run Console](screenshots/win32_inspector_run_console.png)

Useful controls:

- `Step Next` executes one step at a time.
- `Delay (ms)` slows the run so notifications are easier to observe.
- Double-click a step to toggle a breakpoint.
- `Export Log` saves a redacted run report.

This turns the Inspector from a manual debugger into a lightweight regression runner.

## Tutorial 7: Test The Filesystem Server Safely

Stop the Everything server.

Start the Filesystem server in read-only mode:

```text
Transport:   Stdio
Command/URL: bin\filesystem_server_x64.exe
Arguments:   --root "Tests" --readonly
Auth Mode:   None
```

Click `Start Server`.

Select `list_directory` and use:

```json
{
  "path": "Tests"
}
```

Then select `get_file_info` and use:

```json
{
  "path": "Tests"
}
```

Because the server is started with `--readonly`, `write_file` should reject write attempts. This is useful when testing whether a server returns controlled errors instead of performing unsafe filesystem operations.

## Tutorial 8: Connect To An SSE Server

For SSE, the Inspector does not launch the server. Start the server or bridge separately.

One SDK bridge useful for local testing is:

```powershell
python Tests\mcp_stdio_sse_bridge.py --command bin\everything_server_x64.exe --port 8099
```

Then configure the Inspector:

```text
Transport:   SSE
Command/URL: http://127.0.0.1:8099/sse
Auth Mode:   None
```

Click `Start Server`.

The Inspector opens the event stream, waits for the server endpoint event, validates same-origin behavior, and then uses the server-provided POST endpoint for JSON-RPC requests.

If the endpoint event never arrives, connection startup fails instead of returning a half-initialized session.

## Tutorial 9: Understand Security Warnings

The Execution Preview is expected when a launch crosses a trust boundary.

Pay special attention to warnings for:

- imported profiles from client config files;
- custom JSON/TOML/YAML config files;
- restored sessions;
- remote URLs;
- cleartext `http://`;
- shell wrappers;
- unexpected working directories;
- sensitive environment overrides;
- active bearer auth;
- enabled roots, sampling, or elicitation mocks.

Confirm only when the launch matches the scenario you intend to test.

## Tutorial 10: Use Manual Bearer Auth

For a server that requires a bearer token, select:

```text
Auth Mode: Bearer Token (Manual)
```

Enter the token in the password field and connect to the HTTP/SSE endpoint.

The Inspector validates the token before preparing headers. It rejects header-injection characters and does not save the token into session files. Logs and exports redact token values.

Use this for manual testing of protected MCP endpoints. For OAuth flows beyond a manually supplied bearer token, use the SDK auth implementation and dedicated auth tests rather than treating the Inspector as an OAuth login client.

## Practical Debugging Workflow

For day-to-day MCP server development:

1. Start with the same command, arguments, CWD, and environment used by the real MCP client.
2. Confirm Execution Preview details before launching imported profiles.
3. Verify initialization and capability discovery.
4. Manually call one happy-path tool.
5. Manually call one invalid-input case.
6. Check JSON-RPC requests and responses.
7. Check server logs and stderr.
8. Save the scenario as a session recipe.
9. Add assertions.
10. Run the recipe after server changes.
11. Export redacted logs when investigating a regression.

## What This Inspector Adds Beyond Manual Testing

The AutoIt Inspector is more than a manual capability browser. It adds application-level capabilities that are useful when developing, debugging, and regression-testing MCP servers:

- native Win32 execution without Node, browser UI, or local web proxy;
- launch under real client-style command, args, CWD, and environment conditions;
- config import from common MCP clients;
- Execution Preview and launch fingerprinting;
- strict CWD validation and environment restoration;
- manual Bearer token auth for protected network targets;
- same-origin validation for SSE and HTTP endpoint behavior;
- secret-redacted logs and exports;
- visible callback mock controls;
- Session Editor and Run Console for repeatable regression tests.
