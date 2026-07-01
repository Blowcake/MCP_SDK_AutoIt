import sys
import os
import json
import time
import threading
from http.server import HTTPServer, BaseHTTPRequestHandler
import socketserver

SENTINEL_TOKEN = os.environ.get("MCP_TEST_SENTINEL_TOKEN")
WRONG_TOKEN = os.environ.get("MCP_TEST_WRONG_TOKEN")
RUN_ID = os.environ.get("MCP_TEST_RUN_ID")
PORT_STR = os.environ.get("MCP_TEST_AUTH_PORT")

if not SENTINEL_TOKEN or not WRONG_TOKEN or not RUN_ID or not PORT_STR:
    print("FATAL ERROR: test_mcp_auth_server.py - Missing environment variables.", file=sys.stderr)
    sys.exit(1)

try:
    PORT = int(PORT_STR)
except ValueError:
    print(f"FATAL ERROR: Invalid port '{PORT_STR}'", file=sys.stderr)
    sys.exit(1)

temp_dir = os.environ.get("TEMP", os.environ.get("TMP", "/tmp"))
OBSERVATIONS_FILE = os.path.join(temp_dir, f"mcp_auth_observations_{RUN_ID}.json")

active_sse_streams = []
active_sse_lock = threading.Lock()

def log_debug(message):
    if os.environ.get("MCP_AUTH_TEST_DEBUG") == "1":
        print(message, file=sys.stderr, flush=True)

class ThreadingHTTPServer(socketserver.ThreadingMixIn, HTTPServer):
    daemon_threads = True

    def handle_error(self, request, client_address):
        exc_type, exc_value, exc_traceback = sys.exc_info()
        if exc_type in (ConnectionAbortedError, ConnectionResetError, BrokenPipeError) or (exc_type is OSError and getattr(exc_value, 'errno', None) in (10053, 10054, 32)):
            pass
        else:
            super().handle_error(request, client_address)

class MockMCPServer(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def record_observation(self, path, method, status):
        auth = self.headers.get("Authorization")
        auth_present = bool(auth)
        auth_class = "missing"
        redacted_auth = ""
        
        if auth_present:
            if auth == f"Bearer {SENTINEL_TOKEN}":
                auth_class = "valid"
                redacted_auth = "Bearer [VALID_TEST_TOKEN]"
            elif auth == f"Bearer {WRONG_TOKEN}":
                auth_class = "wrong"
                redacted_auth = "Bearer [WRONG_TEST_TOKEN]"
            else:
                auth_class = "malformed"
                redacted_auth = "Bearer [MALFORMED_TEST_TOKEN]"

        obs = {
            "run_id": RUN_ID,
            "path": path,
            "method": method,
            "status": status,
            "auth_present": auth_present,
            "auth_class": auth_class,
            "authorization_redacted": redacted_auth
        }

        with active_sse_lock:
            data = []
            if os.path.exists(OBSERVATIONS_FILE):
                try:
                    with open(OBSERVATIONS_FILE, "r") as f:
                        data = json.load(f)
                except Exception:
                    pass
            data.append(obs)
            try:
                with open(OBSERVATIONS_FILE, "w") as f:
                    json.dump(data, f, indent=2)
            except Exception:
                pass

    def do_GET(self):
        auth = self.headers.get("Authorization")

        if self.path == "/health":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.end_headers()
            self.wfile.write(b"OK")
            return

        if self.path == "/sse":
            if not auth:
                self.send_response(401)
                self.send_header("WWW-Authenticate", 'Bearer realm="mcp-test"')
                self.send_header("Content-Type", "text/plain")
                self.end_headers()
                self.wfile.write(b"Unauthorized")
                self.record_observation(self.path, "GET", 401)
                return

            if auth != f"Bearer {SENTINEL_TOKEN}":
                self.send_response(403)
                self.send_header("WWW-Authenticate", 'Bearer error="insufficient_scope"')
                self.send_header("Content-Type", "text/plain")
                self.end_headers()
                self.wfile.write(b"Forbidden")
                self.record_observation(self.path, "GET", 403)
                return

            # Successful SSE stream initialization
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-cache")
            self.send_header("Connection", "keep-alive")
            self.end_headers()
            
            # Register active sse connection FIRST before sending endpoint data
            with active_sse_lock:
                active_sse_streams.append(self)
                log_debug(f"[DEBUG] GET /sse: Registered stream. Active streams: {len(active_sse_streams)}")

            post_endpoint = f"http://127.0.0.1:{PORT}/post"
            self.wfile.write(f"event: endpoint\ndata: {post_endpoint}\n\n".encode())
            self.wfile.flush()
            self.record_observation(self.path, "GET", 200)
                
            try:
                while True:
                    time.sleep(0.5)
                    self.wfile.write(b": ping\n\n")
                    self.wfile.flush()
            except Exception as e:
                # Silence expected connection drops
                exc_type, exc_value, exc_traceback = sys.exc_info()
                is_expected_disconnect = (
                    exc_type in (ConnectionAbortedError, ConnectionResetError, BrokenPipeError) or
                    (exc_type is OSError and getattr(exc_value, 'errno', None) in (10053, 10054, 32))
                )
                if not is_expected_disconnect:
                    print(f"GET /sse exception: {e}", file=sys.stderr, flush=True)
                else:
                    log_debug(f"[DEBUG] GET /sse exception (expected close): {e}")
            finally:
                with active_sse_lock:
                    if self in active_sse_streams:
                        active_sse_streams.remove(self)
                        log_debug(f"[DEBUG] GET /sse: Unregistered stream. Active streams: {len(active_sse_streams)}")
        else:
            self.send_response(404)
            self.end_headers()

    def do_POST(self):
        auth = self.headers.get("Authorization")

        if self.path == "/post":
            if not auth:
                self.send_response(401)
                self.send_header("WWW-Authenticate", 'Bearer realm="mcp-test"')
                self.send_header("Content-Type", "text/plain")
                self.end_headers()
                self.wfile.write(b"Unauthorized")
                self.record_observation(self.path, "POST", 401)
                return

            if auth != f"Bearer {SENTINEL_TOKEN}":
                self.send_response(403)
                self.send_header("WWW-Authenticate", 'Bearer error="insufficient_scope"')
                self.send_header("Content-Type", "text/plain")
                self.end_headers()
                self.wfile.write(b"Forbidden")
                self.record_observation(self.path, "POST", 403)
                return

            content_length = int(self.headers.get('Content-Length', 0))
            post_data = self.rfile.read(content_length).decode('utf-8')
            rpc_req = json.loads(post_data)
            req_id = rpc_req.get("id")
            
            response_body = json.dumps({
                "jsonrpc": "2.0",
                "id": req_id,
                "result": {
                    "protocolVersion": "2024-11-05",
                    "capabilities": {},
                    "serverInfo": {
                        "name": "test-mock-auth-server",
                        "version": "1.0.0"
                    }
                }
            })
            
            sse_data = f"event: message\ndata: {response_body}\n\n".encode("utf-8")
            with active_sse_lock:
                log_debug(f"[DEBUG] POST /post: Routing response to {len(active_sse_streams)} active streams.")
                for stream in active_sse_streams:
                    try:
                        stream.wfile.write(sse_data)
                        stream.wfile.flush()
                        log_debug(f"[DEBUG] POST /post: Flushed sse_data successfully.")
                    except Exception as e:
                        # Check for expected disconnect on writing
                        exc_type, exc_value, exc_traceback = sys.exc_info()
                        is_expected_disconnect = (
                            exc_type in (ConnectionAbortedError, ConnectionResetError, BrokenPipeError) or
                            (exc_type is OSError and getattr(exc_value, 'errno', None) in (10053, 10054, 32))
                        )
                        if not is_expected_disconnect:
                            print(f"POST /post exception writing to stream: {e}", file=sys.stderr, flush=True)
                        else:
                            log_debug(f"[DEBUG] POST /post connection dropped writing to stream: {e}")
            
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b"{}")
            self.record_observation(self.path, "POST", 200)
        else:
            self.send_response(404)
            self.end_headers()

def run(server_class=ThreadingHTTPServer, handler_class=MockMCPServer):
    if os.path.exists(OBSERVATIONS_FILE):
        try:
            os.remove(OBSERVATIONS_FILE)
        except Exception:
            pass

    server_address = ('127.0.0.1', PORT)
    httpd = server_class(server_address, handler_class)
    print(f"Starting mock MCP server on 127.0.0.1:{PORT}", flush=True)
    httpd.serve_forever()

if __name__ == "__main__":
    run()
