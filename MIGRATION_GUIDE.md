# Python to AutoIt MCP Migration Guide

This guide is designed to help AutoIt developers migrate existing Model Context Protocol (MCP) clients or servers from Python (the official reference implementation) to AutoIt using the `MCP_SDK_AutoIt` UDF library.

---

## 1. Paradigm Differences

| Concept | Python MCP SDK | AutoIt MCP UDF |
| :--- | :--- | :--- |
| **Language Paradigm** | Object-Oriented (OOP) | Procedural (UDF functions) |
| **Concurrency** | Async/Await (`asyncio`) | Synchronous / Blocking Stdio Loops |
| **Data Structures** | Pydantic Models & Dicts | AutoIt `Map` (`$mMap[]`) and `JSON` UDF objects |
| **Tool Registration** | Decorators (e.g., `@server.list_tools()`) | Explicit UDF calls (e.g., `_MCP_Server_RegisterTool`) |
| **Event Routing** | Callback functions & Decorators | Callback function names passed as strings |

---

## 2. Server-Side Mapping

### Function and Method Comparison

| Python Method | AutoIt UDF | Description |
| :--- | :--- | :--- |
| `Server("name")` | `_MCP_Server_Init("name", "version")` | Initializes the server metadata. |
| `@server.list_tools()` | `_MCP_Server_RegisterTool(...)` | Registers a tool schema and its callback handler. |
| `@server.call_tool()` | *Handled automatically via Registered Callback* | The SDK routes tool calls to the registered callback function. |
| `stdio_server()` / `server.run()` | `_MCP_Server_Start("lsp")` | Starts the input stream reading loop. |

### Side-by-Side Example: Stdio Server

#### Python
```python
import asyncio
from mcp.server.models import InitializationOptions
import mcp.types as types
from mcp.server import Notification, Server
from mcp.server.stdio import stdio_server

server = Server("math-server")

@server.list_tools()
async def handle_list_tools() -> list[types.Tool]:
    return [
        types.Tool(
            name="add_numbers",
            description="Add two numbers together",
            inputSchema={
                "type": "object",
                "properties": {
                    "a": {"type": "integer"},
                    "b": {"type": "integer"}
                },
                "required": ["a", "b"]
            }
        )
    ]

@server.call_tool()
async def handle_call_tool(name: str, arguments: dict | None) -> list[types.TextContent]:
    if name == "add_numbers":
        a = arguments.get("a", 0)
        b = arguments.get("b", 0)
        return [types.TextContent(type="text", text=str(a + b))]
    raise ValueError(f"Unknown tool: {name}")

async def main():
    async with stdio_server() as (read, write):
        await server.run(
            read,
            write,
            InitializationOptions(
                server_name="math-server",
                server_version="1.0.0",
                capabilities=server.get_capabilities(
                    notification_options=NotificationOptions(),
                    experimental_capabilities={}
                )
            )
        )

if __name__ == "__main__":
    asyncio.run(main())
```

#### AutoIt
```autoit
Opt("MustDeclareVars", 1)
#include "Include\MCP.au3"

; 1. Initialize Server
_MCP_Server_Init("math-server", "1.0.0")

; 2. Define Input Schema Map
Local $mInputSchema[]
$mInputSchema["type"] = "object"

Local $aReq[2] = ["a", "b"]
$mInputSchema["required"] = $aReq

Local $mASchema[]
$mASchema["type"] = "integer"
Local $mBSchema[]
$mBSchema["type"] = "integer"

Local $mProps[]
$mProps["a"] = $mASchema
$mProps["b"] = $mBSchema
$mInputSchema["properties"] = $mProps

; 3. Register Tool and Callback Function Name
_MCP_Server_RegisterTool("add_numbers", "Add two numbers together", $mInputSchema, "AddNumbersCallback")

; 4. Start the Server Loop
_MCP_Server_Start("lsp")

; 5. Implement Callback Handler
Func AddNumbersCallback($mArgs)
    Local $iValA = Int($mArgs["a"])
    Local $iValB = Int($mArgs["b"])
    Local $iSum = $iValA + $iValB
    Return $iSum
EndFunc
```

---

## 3. Client-Side Mapping

### Function and Method Comparison

| Python Method | AutoIt UDF | Description |
| :--- | :--- | :--- |
| `stdio_client(server_params)` | `_MCP_Client_StartStdio(cmd, args, mode)` | Spawns child server process and redirects standard I/O streams. |
| `ClientSession(read, write)` | *Handled during StartStdio* | Establishes the session context structure. |
| `session.initialize()` | `_MCP_Client_Initialize($mSession)` | Executes the handshake protocol. |
| `session.list_tools()` | `_MCP_Client_ListTools($mSession)` | Discovers tools registered on the server. |
| `session.call_tool(name, args)` | `_MCP_Client_CallTool($mSession, name, args)` | Invokes tool execution on the server and returns results. |
| `session.close()` | `_MCP_Client_Close($mSession)` | Releases resources, closes streams, and terminates child processes. |

### Side-by-Side Example: Stdio Client

#### Python
```python
import asyncio
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

async def run_client():
    server_params = StdioServerParameters(
        command="math_server_x64.exe",
        args=[]
    )
    async with stdio_client(server_params) as (read, write):
        async with ClientSession(read, write) as session:
            # Handshake
            await session.initialize()
            
            # List Tools
            tools_resp = await session.list_tools()
            print(f"Discovered Tools: {tools_resp.tools}")
            
            # Call Tool
            result = await session.call_tool("add_numbers", {"a": 25, "b": 75})
            print(f"Result: {result.content[0].text}")

if __name__ == "__main__":
    asyncio.run(run_client())
```

#### AutoIt
```autoit
Opt("MustDeclareVars", 1)
#include "Include\MCP.au3"

; 1. Start child server process
Local $mSession = _MCP_Client_StartStdio("math_server_x64.exe", "", "lsp")
If @error Then
    ConsoleWrite("Client start failed: " & @error & @CRLF)
    Exit 1
EndIf

; 2. Initialize Handshake
_MCP_Client_Initialize($mSession)
If @error Then
    ConsoleWrite("Handshake failed: " & @error & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

; 3. List Discovered Tools
Local $vTools = _MCP_Client_ListTools($mSession)
If @error Then
    ConsoleWrite("ListTools failed: " & @error & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

; 4. Call Tool
Local $mArgs[]
$mArgs["a"] = 25
$mArgs["b"] = 75

Local $vCallRes = _MCP_Client_CallTool($mSession, "add_numbers", $mArgs)
If @error Then
    ConsoleWrite("CallTool failed: " & @error & @CRLF)
    _MCP_Client_Close($mSession)
    Exit 1
EndIf

; 5. Print Result
Local $sResultText = $vCallRes["content"][0]["text"]
ConsoleWrite("Result: " & $sResultText & @CRLF)

; 6. Close cleanly
_MCP_Client_Close($mSession)
```

---

## 4. Key Developer Takeaways
1. **Name Matching**: Action names like `ListTools`, `CallTool`, and `RegisterTool` match Python's naming conventions perfectly, using typical PascalCase (`_MCP_Client_ListTools` and `_MCP_Server_RegisterTool`).
2. **Parameters Mapping**: Instead of Python's dynamic keyword-arguments or class structures, AutoIt UDFs use Native `Map` variables for nested parameters.
3. **Synchronization**: Where Python requires `async` and `await`, AutoIt operates synchronously and blocks execution loops until responses return or timeout thresholds expire.
