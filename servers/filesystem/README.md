# Reference Filesystem MCP Server (filesystem)

This directory contains a clean reference implementation of a Filesystem Model Context Protocol (MCP) Server in AutoIt. It serves as a good practice example of how to implement standard I/O based tool servers using the `MCP_SDK_AutoIt` UDF library.

---

## 1. Implemented Tools

The server exposes four filesystem tools:

| Tool Name | Parameters | Description |
| :--- | :--- | :--- |
| `read_file` | `path` (string, required) | Reads the complete text content of a file (UTF-8). |
| `write_file` | `path` (string, required), `content` (string, required) | Creates or overwrites a file with the provided content. |
| `list_directory` | `path` (string, required) | Lists all files and folders inside a directory, returning their size and type. |
| `get_file_info` | `path` (string, required) | Retrieves metadata (size, created/modified times) of a file or folder. |

---

## 2. Security Model

This server implements path validation constraints to restrict file operations to a configured root directory:

1. **Root Path Canonicalization**: During startup, the `--root` argument is canonicalized using AutoIt's `_PathFull` and converted to uppercase to ensure consistent path comparison. A trailing backslash is appended if missing.
2. **Path Allowed Verification**: Every callback checks the requested path using `_IsPathAllowed`. It canonicalizes the path, verifies that it resides within the allowed root, and rejects traversal or path escape attempts (e.g., using `..` or relative links).
3. **Read-Only Mode**: If started with `--readonly`, the server blocks all write operations (`write_file`) and returns an error with isError=true.

---

## 3. Implementation Walkthrough

### 3.1 Server Initialization
The server initializes its identity using the multi-context API:
```autoit
_MCP_Server_Init($g_mMCPServer_DefaultContext, "filesystem-server", "1.0.0")
_MCP_Log_Init("", "FSServer_")
_MCP_Log_Runtime("Filesystem Server initialized.")
```

### 3.2 Tool Registration
Tools are registered by binding their schema map and callback function:
```autoit
_MCP_Server_RegisterTool($g_mMCPServer_DefaultContext, "read_file", "Reads the entire content of a text file", $mReadSchema, "ReadFileCallback")
```

### 3.3 Callback Handlers & Error Propagation
Callbacks return structured content or set errors using the native `SetError` function:
```autoit
Func ReadFileCallback($mArgs)
    Local $sPath = $mArgs["path"]
    
    If Not _IsPathAllowed($sPath) Then
        Return SetError(3, 0, "Error: Access denied. Path outside allowed root.")
    EndIf

    If Not FileExists($sPath) Then
        Return SetError(1, 0, "Error: File does not exist: " & $sPath)
    EndIf

    Local $hFile = FileOpen($sPath, 0 + 256) ; Read UTF-8
    If $hFile = -1 Then
        Return SetError(2, 0, "Error: Failed to open file.")
    EndIf

    Local $sContent = FileRead($hFile)
    FileClose($hFile)
    Return $sContent
EndFunc
```

### 3.4 Event Loop Execution
The event loop dispatches requests using stdio raw framing:
```autoit
_MCP_Server_Start($g_mMCPServer_DefaultContext)
```

---

## 4. Compilation and Execution

### 4.1 Compilation (Aut2Exe)
The reference server must be compiled as a native 64-bit console application. You can compile it using `Aut2Exe_x64.exe` from the command line:

```powershell
& "C:\Program Files (x86)\AutoIt3\Aut2Exe\Aut2Exe_x64.exe" /in "servers\filesystem\filesystem_server.au3" /out "bin\filesystem_server_x64.exe" /nopack /comp 2 /x64 /console
```

* **`/x64`**: Compiles the binary to target native 64-bit environments, preventing memory structure mismatches.
* **`/console`**: Compiles the binary as a Console-mode application. This is **absolutely required** because the Model Context Protocol stdio transport depends on standard streams (`stdout`/`stdin`) to exchange JSON-RPC messages. Compiling in GUI mode will silence these streams and cause communication to stall.

### 4.2 Execution
Once compiled, start the server binary with the `--root` argument to specify the allowed directories path, and optional `--readonly` flag:

```powershell
& "bin\filesystem_server_x64.exe" --root "Tests" --readonly
```

---

### 5. IDE Integration Considerations (SciTE)
When developing or exploring this reference server using the SciTE AutoIt editor, please note that executing (F5) or compiling (F7) the source file directly via default editor configurations is not recommended. 

By default, SciTE may compile the script as a 32-bit GUI application. This silences the console streams, breaking the standard I/O communication channel required by the MCP host. To prevent execution hangs or architecture mismatches, always compile using the command-line parameters listed in Section 4.1, or run the project-wide `build.ps1` script.
