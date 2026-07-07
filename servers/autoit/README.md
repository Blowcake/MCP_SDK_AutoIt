# Reference AutoIt Toolchain & Automation MCP Server (autoit)

This directory contains a reference implementation of an AutoIt Toolchain & Automation MCP Server using the `MCP_SDK_AutoIt` UDF library. It demonstrates how to wrap external command-line utilities (like syntax checkers, compilers, and interpreters), drive Windows GUI components, and manage background processes securely.

---

## Major Update: Windows Computer Use & Advanced Diagnostics

Version `1.2.0` introduces two major capability domains:
1. **Windows Computer Use**: With the addition of `manage_ui` and `inspect_window`, the server is fully equipped to drive native Windows desktop applications. Any state-of-the-art (SOTA) LLM can use these tools to inspect child control hierarchies (in a DOM-like format) and interact with windows (simulating clicks, typing, visual validation via screenshot, and window search).
2. **Advanced au3Mythos Diagnostics**: Integration of au3Mythos syntax-checking diagnostics enables zero-effort compilation error parsing and debugging with an automatic regex-based plain text parser fallback for standard AutoIt installations. It also includes `au3check_lookup_line` to immediately map preprocessed statement lines from runtime crash logs back to the developer's original source code snippet and line numbers.

---

## 1. Implemented Tools

The server exposes seven developer toolchain and automation tools:

| Tool Name | Parameters | Description |
| :--- | :--- | :--- |
| `au3check` | `script_path` / `path` (string, required) | Performs static syntax analysis on an AutoIt3 (.au3) script using the official Au3Check executable. Returns structured JSON results including errors, warnings, and source context. CRITICAL: MUST ONLY be run on the ROOT/Entry-point source file. |
| `au3check_lookup_line` | `path` (string, required), `line` (integer, required), `compiled` (boolean, optional) | Use this tool IMMEDIATELY when an AutoIt runtime error popup or log specifies a line number. It is the fastest and only reliable way to map preprocessed or compiled statement line numbers back to the exact developer's source file path, original line, and code snippet. Do NOT guess or do manual directory searches. |
| `aut2exe` | `script_path` (string, required), `exe_path` (string, required) | Compiles a script into a 64-bit console executable using `Aut2Exe_x64.exe`. |
| `autoit3` | `script_path` (string, required) | Executes a script using `AutoIt3_x64.exe` and captures its console output. |
| `inspect_window` | `action` (string, required), `title` (string, optional) | Inspect open windows. List windows, get detailed info used for UI automation. |
| `manage_ui` | `action` (string, required), `window` / `title_pattern` / `process_id` / `selector` / `button` / `keys` / `text` / `path` / `timeout` (optional) | Comprehensive UI Automation Toolset. Allows finding windows, inspecting control hierarchies (DOM-like), interacting with controls (Click/Type), and visual verification. |
| `watchdog_status` | *None* | Queries the status of background Watchdog processes (`Watchdog_Resolver_x64.exe` / `Watchdog_x64.exe`). |

---

## 2. Security and Risk Model

To prevent unauthorized file execution or system manipulation:

1. **Path-Root Restriction**: All tool callbacks verify that the requested file paths (like `script_path`, `exe_path`, or screenshot outputs) fall strictly within the allowed root directory (configured via `--root <path>`, defaulting to `@ScriptDir`). Traversal or path escapes are rejected.
2. **Binary Path Mapping**: Only official, pre-defined AutoIt executables from `C:\Program Files (x86)\AutoIt3\` are invoked:
   - `C:\Program Files (x86)\AutoIt3\Au3Check.exe`
   - `C:\Program Files (x86)\AutoIt3\Aut2Exe\Aut2exe_x64.exe`
   - `C:\Program Files (x86)\AutoIt3\AutoIt3_x64.exe`
3. **Execution Timeouts**: The process runner helper `__RunCLIAndCapture` monitors execution time and forcefully closes the child process using `ProcessClose` if it runs for more than 30 seconds.
4. **File Lock Management**: Before compilation, the server attempts to close any running instances of the target executable to avoid write conflicts.
5. **PASS/SKIP/FAIL Semantics**: Integration tests verify that if toolchain executables are missing on the auditor's system, a `SKIP` is logged instead of failing the test.

---

## 3. Implementation Walkthrough

### 3.1 Server Initialization
The server initializes its identity using the context-based SDK API:
```autoit
_MCP_Server_Init($g_mMCPServer_DefaultContext, "autoit-server", "1.2.0")
_MCP_Log_Init("", "AutoItServer_")
_MCP_Log_Runtime("AutoIt Server initialized.")
```

### 3.2 Tool Registration
Tools are registered by binding a callback name and parameter schemas:
```autoit
_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "au3check", "Checks script syntax", $mCheckSchema, "Au3CheckCallback")
```

### 3.3 Event Loop Execution
The event loop starts using the default Stdio transport:
```autoit
_MCP_Server_Start($g_mMCPServer_DefaultContext)
```

---

## 4. Compilation and Execution

### 4.1 Compilation (Aut2Exe)
The reference server must be compiled as a native 64-bit console application. You can compile it using `Aut2Exe_x64.exe` from the command line:

```powershell
& "C:\Program Files (x86)\AutoIt3\Aut2Exe\Aut2exe_x64.exe" /in "servers\autoit\autoit_server.au3" /out "bin\autoit_server_x64.exe" /nopack /comp 2 /x64 /console
```

* **`/x64`**: Compiles the binary to target native 64-bit environments, preventing memory structure mismatches.
* **`/console`**: Compiles the binary as a Console-mode application. This is **absolutely required** because the Model Context Protocol stdio transport depends on standard streams (`stdout`/`stdin`) to exchange JSON-RPC messages. Compiling in GUI mode will silence these streams and cause communication to stall.

### 4.2 Execution
Once compiled, start the server binary with the `--root` argument to specify the allowed directories path:

```powershell
& "bin\autoit_server_x64.exe" --root "Tests"
```

---

### 5. IDE Integration Considerations (SciTE)
When developing or exploring this reference server using the SciTE AutoIt editor, please note that executing (F5) or compiling (F7) the source file directly via default editor configurations is not recommended. 

By default, SciTE may compile the script as a 32-bit GUI application. This silences the console streams, breaking the standard I/O communication channel required by the MCP host. To prevent execution hangs or architecture mismatches, always compile using the command-line parameters listed in Section 4.1, or run the project-wide `build.ps1` script.
