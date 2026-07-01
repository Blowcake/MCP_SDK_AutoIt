import http.server
import json
import argparse
import sys
import threading

observations = []
session_id_counter = 0

class MockMCPServer(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        # Suppress logging to stdout/stderr to keep test runs clean
        pass

    def do_GET(self):
        global observations
        path = self.path
        
        # Observations endpoint
        if path == "/observations":
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(json.dumps(observations).encode("utf-8"))
            return

        # Record GET observations
        obs = {
            "method": "GET",
            "path": path,
            "headers": dict(self.headers)
        }
        observations.append(obs)

        # GET to /mcp (SSE endpoint)
        if path.startswith("/mcp"):
            if "--mode" in sys.argv and "no-get" in sys.argv:
                self.send_response(405)
                self.send_header("Content-Type", "text/plain")
                self.end_headers()
                self.wfile.write(b"GET not allowed in no-get mode")
                return

            if "--mode" in sys.argv and "legacy-sse" in sys.argv:
                self.send_response(200)
                self.send_header("Content-Type", "text/event-stream")
                self.send_header("Mcp-Session-Id", "session-legacy-1234")
                self.end_headers()
                # Send endpoint event immediately
                self.wfile.write(b"event: endpoint\ndata: /mcp/post\n\n")
                self.wfile.flush()
                # Keep connection open (mock blocking stream)
                try:
                    import time
                    time.sleep(5)
                except:
                    pass
                return

            self.send_response(405)
            self.send_header("Content-Type", "text/plain")
            self.end_headers()
            self.wfile.write(b"Method Not Allowed")
            return

        self.send_response(404)
        self.end_headers()

    def do_POST(self):
        global observations, session_id_counter
        path = self.path
        
        content_length = int(self.headers.get('Content-Length', 0))
        body_bytes = self.rfile.read(content_length)
        body_str = body_bytes.decode('utf-8')
        
        # Record POST observation
        obs = {
            "method": "POST",
            "path": path,
            "headers": dict(self.headers),
            "body": body_str
        }
        observations.append(obs)

        if path.startswith("/mcp"):
            try:
                rpc_req = json.loads(body_str)
            except Exception as e:
                self.send_response(400)
                self.end_headers()
                self.wfile.write(b"Invalid JSON-RPC")
                return

            # Check if it's a notification
            if "id" not in rpc_req:
                self.send_response(202)
                self.end_headers()
                return

            req_id = rpc_req["id"]
            
            # If it's a response from the client
            if "result" in rpc_req or "error" in rpc_req:
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(b"{}")
                return

            method = rpc_req.get("method", "")
            params = rpc_req.get("params", {})

            # Prepare default response map
            rpc_res = {
                "jsonrpc": "2.0",
                "id": req_id
            }

            resp_status = 200
            resp_headers = {
                "Content-Type": "application/json"
            }

            if method == "initialize":
                session_id_counter += 1
                new_session_id = f"session-mock-{session_id_counter}"
                resp_headers["Mcp-Session-Id"] = new_session_id
                
                client_version = params.get("protocolVersion", "2025-06-18")
                if client_version in ["2025-11-25", "2025-06-18", "2024-11-05"]:
                    negotiated_version = client_version
                else:
                    negotiated_version = "2025-11-25"
                    
                rpc_res["result"] = {
                    "protocolVersion": negotiated_version,
                    "capabilities": {
                        "tools": {},
                        "resources": {},
                        "prompts": {}
                    },
                    "serverInfo": {
                        "name": "mock-http-server",
                        "version": "1.0.0"
                    }
                }
            elif method == "tools/list":
                rpc_res["result"] = {
                    "tools": [
                        {
                            "name": "hello_tool",
                            "description": "Says hello",
                            "inputSchema": {
                                "type": "object",
                                "properties": {
                                    "name": {"type": "string"}
                                }
                            }
                        }
                    ]
                }
            elif method == "tools/call":
                name = params.get("name")
                args = params.get("arguments", {})
                user_name = args.get("name", "World")
                rpc_res["result"] = {
                    "content": [
                        {
                            "type": "text",
                            "text": f"Hello, {user_name}!"
                        }
                    ],
                    "isError": False
                }
            elif method == "resources/list":
                rpc_res["result"] = {
                    "resources": [
                        {
                            "uri": "file:///test.txt",
                            "name": "test.txt",
                            "mimeType": "text/plain",
                            "title": "Mock Resource File",
                            "description": "Mock Resource description"
                        }
                    ]
                }
            elif method == "resources/read":
                uri = params.get("uri")
                rpc_res["result"] = {
                    "contents": [
                        {
                            "uri": uri,
                            "mimeType": "text/plain",
                            "text": "This is mock resource content."
                        }
                    ]
                }
            elif method == "prompts/list":
                rpc_res["result"] = {
                    "prompts": [
                        {
                            "name": "mock_prompt",
                            "title": "Mock Prompt",
                            "description": "Mock prompt description",
                            "arguments": [
                                {
                                    "name": "arg1",
                                    "description": "Argument 1",
                                    "required": True
                                }
                            ]
                        }
                    ]
                }
            elif method == "prompts/get":
                prompt_name = params.get("name")
                args = params.get("arguments", {})
                arg1_val = args.get("arg1", "default")
                rpc_res["result"] = {
                    "description": "Rendered mock prompt",
                    "messages": [
                        {
                            "role": "user",
                            "content": {
                                "type": "text",
                                "text": f"Mock prompt result text with arg1: {arg1_val}"
                            }
                        }
                    ]
                }
            elif method == "completion/complete":
                ref = params.get("ref", {})
                argument = params.get("argument", {})
                arg_name = argument.get("name")
                arg_val = argument.get("value")
                rpc_res["result"] = {
                    "completion": {
                        "values": [f"{arg_val}_completed_val"],
                        "total": 1,
                        "hasMore": False
                    }
                }
            else:
                rpc_res["error"] = {
                    "code": -32601,
                    "message": f"Method not found: {method}"
                }

            # Response formatting based on mode
            response_body = json.dumps(rpc_res).encode("utf-8")

            if "--mode" in sys.argv and "sse-post" in sys.argv:
                resp_headers["Content-Type"] = "text/event-stream"
                # Format as SSE event
                sse_data = f"event: message\ndata: {json.dumps(rpc_res)}\n\n"
                response_body = sse_data.encode("utf-8")
            elif "--mode" in sys.argv and "server-initiated" in sys.argv:
                resp_headers["Content-Type"] = "text/event-stream"
                sse_data = f"event: message\ndata: {json.dumps(rpc_res)}\n\n"
                if method == "initialize":
                    sse_data += f"event: message\ndata: {json.dumps({'jsonrpc': '2.0', 'method': 'roots/list', 'id': 'server-req-roots'})}\n\n"
                    sse_data += f"event: message\ndata: {json.dumps({'jsonrpc': '2.0', 'method': 'sampling/createMessage', 'id': 'server-req-sampling', 'params': {'messages': [{'role': 'user', 'content': {'type': 'text', 'text': 'Hello LLM'}}]}})}\n\n"
                    sse_data += f"event: message\ndata: {json.dumps({'jsonrpc': '2.0', 'method': 'elicitation/create', 'id': 'server-req-elicitation', 'params': {'type': 'text', 'prompt': 'What is your age?'}})}\n\n"
                response_body = sse_data.encode("utf-8")

            self.send_response(resp_status)
            for k, v in resp_headers.items():
                self.send_header(k, v)
            self.end_headers()
            self.wfile.write(response_body)
            return

        self.send_response(404)
        self.end_headers()

def run_server(port, mode):
    server_address = ('127.0.0.1', port)
    httpd = http.server.HTTPServer(server_address, MockMCPServer)
    print(f"Mock server running on port {port} in {mode} mode", flush=True)
    httpd.serve_forever()

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8080)
    parser.add_argument("--mode", choices=["json", "sse-post", "legacy-sse", "no-get", "server-initiated"], default="json")
    args = parser.parse_args()
    
    run_server(args.port, args.mode)
