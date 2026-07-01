import http.server
import json
import argparse
import sys
import subprocess
import threading
import queue
import time
import urllib.parse
import uuid
import socketserver

class ThreadingHTTPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True

    def handle_error(self, request, client_address):
        import sys
        exc_type, exc_value, exc_traceback = sys.exc_info()
        if exc_type in (ConnectionAbortedError, ConnectionResetError, BrokenPipeError) or (exc_type is OSError and getattr(exc_value, 'errno', None) in (10053, 10054, 32)):
            print(f"[BRIDGE] Connection closed by client ({client_address}): {exc_value}", file=sys.stderr)
        else:
            super().handle_error(request, client_address)


sessions = {}
sessions_lock = threading.Lock()
command_to_run = ""

def validate_host_and_origin(handler):
    # Host header check
    host_header = handler.headers.get("Host")
    if host_header:
        host = host_header.split(":")[0]
        if host not in ("localhost", "127.0.0.1", "[::1]", "::1"):
            handler.send_response(400)
            handler.end_headers()
            handler.wfile.write(b"Forbidden: Invalid Host header")
            return False

    # Origin header check
    origin_header = handler.headers.get("Origin")
    if origin_header:
        try:
            parsed = urllib.parse.urlparse(origin_header)
            netloc = parsed.netloc or parsed.path
            host = netloc.split(":")[0]
            if host and host not in ("localhost", "127.0.0.1", "[::1]", "::1"):
                handler.send_response(400)
                handler.end_headers()
                handler.wfile.write(b"Forbidden: Invalid Origin")
                return False
        except Exception:
            handler.send_response(400)
            handler.end_headers()
            handler.wfile.write(b"Forbidden: Malformed Origin")
            return False
            
    return True

def resolve_session_id(handler, params):
    # Check query parameter, then Mcp-Session-Id header (case-insensitive)
    return (
        params.get("session_id", [None])[0]
        or handler.headers.get("Mcp-Session-Id")
        or handler.headers.get("mcp-session-id")
    )

class StdIOBridgeHTTPHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        # Suppress standard logging to keep console output clean
        pass

    def do_GET(self):
        if not validate_host_and_origin(self):
            return
        global sessions, command_to_run
        path = self.path
        parsed_url = urllib.parse.urlparse(path)
        params = urllib.parse.parse_qs(parsed_url.query)
        
        session_id = resolve_session_id(self, params)
        header_sess = self.headers.get("Mcp-Session-Id") or self.headers.get("mcp-session-id")
        print(f"[BRIDGE GET] path={path} query={parsed_url.query} header_sess={header_sess} resolved_session_id={session_id} params={params} active_sessions={list(sessions.keys())}", file=sys.stderr)
        
        if parsed_url.path in ("", "/", "/sse"):
            session = None
            created_by_this_get = False
            
            if session_id:
                # Hybrid SSE: bind to existing session
                with sessions_lock:
                    session = sessions.get(session_id)
                if session:
                    print(f"[BRIDGE GET] Binding existing session {session_id} to SSE stream", flush=True)
                    session["last_activity"] = time.time()
                else:
                    self.send_response(404)
                    self.end_headers()
                    self.wfile.write(b"Session not found")
                    return
            
            # Send SSE headers
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-cache")
            self.send_header("Connection", "keep-alive")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            
            if not session:
                # GET-first SSE: spawn a new session
                session_id = str(uuid.uuid4())
                created_by_this_get = True
                print(f"[BRIDGE GET] Spawning fresh stdio server for SSE session {session_id}", flush=True)
                try:
                    proc = subprocess.Popen(
                        command_to_run,
                        shell=False,
                        stdin=subprocess.PIPE,
                        stdout=subprocess.PIPE,
                        stderr=subprocess.PIPE,
                        text=True,
                        bufsize=1
                    )
                except Exception as e:
                    print(f"[BRIDGE GET] Failed to spawn process: {e}", file=sys.stderr)
                    return
                
                session = {
                    "id": session_id,
                    "type": "sse",
                    "initialized": False,
                    "process": proc,
                    "pending_requests": {},
                    "pending_requests_lock": threading.Lock(),
                    "sse_queue": queue.Queue(),
                    "last_activity": time.time()
                }
                
                with sessions_lock:
                    sessions[session_id] = session
                
                # Start reader threads
                t_out = threading.Thread(target=stdout_reader_thread, args=(session,), daemon=True)
                t_out.start()
                t_err = threading.Thread(target=stderr_reader_thread, args=(session,), daemon=True)
                t_err.start()
                
                # Send the absolute URL for POST requests in the endpoint event
                host = self.headers.get("Host", "localhost:8099")
                endpoint_url = f"http://{host}/sse?session_id={session_id}"
                self.wfile.write(f"event: endpoint\ndata: {endpoint_url}\n\n".encode("utf-8"))
                self.wfile.flush()
            
            proc = session["process"]
            try:
                while proc.poll() is None:
                    session["last_activity"] = time.time()
                    try:
                        # Wait for notifications
                        msg = session["sse_queue"].get(timeout=1.0)
                        try:
                            self.wfile.write(f"event: message\ndata: {msg}\n\n".encode("utf-8"))
                            self.wfile.flush()
                        except (BrokenPipeError, ConnectionAbortedError, ConnectionResetError) as e:
                            print(f"[BRIDGE GET] SSE client disconnected for session {session_id}: {e}", flush=True)
                            break
                    except queue.Empty:
                        # Keep-alive ping
                        try:
                            self.wfile.write(b": ping\n\n")
                            self.wfile.flush()
                        except (BrokenPipeError, ConnectionAbortedError, ConnectionResetError) as e:
                            print(f"[BRIDGE GET] SSE client disconnected during ping for session {session_id}: {e}", flush=True)
                            break
            except Exception as e:
                if isinstance(e, (BrokenPipeError, ConnectionAbortedError, ConnectionResetError)):
                    print(f"[BRIDGE GET] SSE client disconnected for session {session_id}: {e}", flush=True)
                else:
                    print(f"[BRIDGE GET] SSE loop error for session {session_id}: {e}", file=sys.stderr)
            finally:
                if created_by_this_get:
                    print(f"[BRIDGE GET] GET-created Session {session_id} SSE disconnected. Terminating process.", flush=True)
                    with sessions_lock:
                        if session_id in sessions:
                            del sessions[session_id]
                    try:
                        proc.terminate()
                        proc.wait(timeout=2.0)
                    except:
                        try:
                            proc.kill()
                        except:
                            pass
                else:
                    print(f"[BRIDGE GET] POST-created Session {session_id} SSE disconnected. Keeping process alive.", flush=True)
                    session["last_activity"] = time.time()
            return

        self.send_response(404)
        self.end_headers()

    def do_POST(self):
        if not validate_host_and_origin(self):
            return
        global sessions, command_to_run
        path = self.path
        parsed_url = urllib.parse.urlparse(path)
        params = urllib.parse.parse_qs(parsed_url.query)
        
        session_id = resolve_session_id(self, params)
        header_sess = self.headers.get("Mcp-Session-Id") or self.headers.get("mcp-session-id")
        print(f"[BRIDGE POST] path={path} query={parsed_url.query} header_sess={header_sess} resolved_session_id={session_id} params={params} active_sessions={list(sessions.keys())}", file=sys.stderr)
        
        content_length = int(self.headers.get('Content-Length', 0))
        body_bytes = self.rfile.read(content_length)
        body_str = body_bytes.decode('utf-8')
        
        try:
            rpc_req = json.loads(body_str)
        except Exception as e:
            self.send_response(400)
            self.end_headers()
            self.wfile.write(b"Invalid JSON")
            return

        session = None
        if session_id:
            with sessions_lock:
                session = sessions.get(session_id)
                
        if not session and rpc_req.get("method") == "initialize":
            # Bind to most recently created, uninitialized SSE session if available
            with sessions_lock:
                uninit_sse_sessions = [
                    s for s in sessions.values()
                    if s.get("type") == "sse" and not s.get("initialized")
                ]
                if uninit_sse_sessions:
                    session = max(uninit_sse_sessions, key=lambda s: s.get("last_activity", 0))
                    session["initialized"] = True
                    session_id = session["id"]
                    print(f"[BRIDGE POST] Bound initialize request to active SSE session {session_id}", flush=True)

        if not session and rpc_req.get("method") != "initialize":
            # Fallback: if no session_id is provided, use the most recently active session
            with sessions_lock:
                if sessions:
                    session = max(sessions.values(), key=lambda s: s.get("last_activity", 0))
                    session_id = session["id"]
                    print(f"[BRIDGE POST] Fallback: matched request to active session {session_id}", flush=True)

        if not session:
            # Check if this is a new Streamable HTTP initialize request
            method = rpc_req.get("method")
            if method == "initialize" and not session_id:
                session_id = str(uuid.uuid4())
                print(f"[BRIDGE POST] Spawning fresh stdio server for Streamable HTTP session {session_id}", flush=True)
                try:
                    proc = subprocess.Popen(
                        command_to_run,
                        shell=False,
                        stdin=subprocess.PIPE,
                        stdout=subprocess.PIPE,
                        stderr=subprocess.PIPE,
                        text=True,
                        bufsize=1
                    )
                except Exception as e:
                    print(f"[BRIDGE POST] Failed to spawn process: {e}", file=sys.stderr)
                    self.send_response(500)
                    self.end_headers()
                    return
                
                session = {
                    "id": session_id,
                    "type": "http",
                    "initialized": True,
                    "process": proc,
                    "pending_requests": {},
                    "pending_requests_lock": threading.Lock(),
                    "sse_queue": queue.Queue(),
                    "last_activity": time.time()
                }
                
                with sessions_lock:
                    sessions[session_id] = session
                
                # Start reader threads
                t_out = threading.Thread(target=stdout_reader_thread, args=(session,), daemon=True)
                t_out.start()
                t_err = threading.Thread(target=stderr_reader_thread, args=(session,), daemon=True)
                t_err.start()
            else:
                self.send_response(404)
                self.end_headers()
                self.wfile.write(b"Session not found")
                return

        session["last_activity"] = time.time()
        req_id = rpc_req.get("id")
        proc = session["process"]
        
        is_response = (req_id is not None) and ("method" not in rpc_req)
        
        if req_id is None or is_response:
            # Notification or JSON-RPC Response to a server-initiated request
            if proc.poll() is None:
                proc.stdin.write(body_str + "\n")
                proc.stdin.flush()
            self.send_response(202)
            self.send_header("Content-Type", "application/json")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(b"{}")
            return

        # Request
        res_queue = queue.Queue()
        req_key = str(req_id)
        with session["pending_requests_lock"]:
            session["pending_requests"][req_key] = res_queue

        try:
            if proc.poll() is None:
                proc.stdin.write(body_str + "\n")
                proc.stdin.flush()
            else:
                self.send_response(500)
                self.end_headers()
                self.wfile.write(b"Stdio server not running for this session")
                return

            try:
                res_str = res_queue.get(timeout=10.0)
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Mcp-Session-Id", session_id)
                self.send_header("Access-Control-Allow-Origin", "*")
                self.end_headers()
                self.wfile.write(res_str.encode("utf-8"))
            except queue.Empty:
                self.send_response(504)
                self.end_headers()
                self.wfile.write(b"Gateway Timeout")
        finally:
            with session["pending_requests_lock"]:
                if req_key in session["pending_requests"]:
                    del session["pending_requests"][req_key]

def stdout_reader_thread(session):
    proc = session["process"]
    while proc.poll() is None:
        line = proc.stdout.readline()
        if not line:
            break
        
        line_str = line.strip()
        if not line_str:
            continue
            
        try:
            data = json.loads(line_str)
            if "id" in data:
                req_key = str(data["id"])
                handled = False
                with session["pending_requests_lock"]:
                    if req_key in session["pending_requests"]:
                        session["pending_requests"][req_key].put(line_str)
                        handled = True
                if not handled:
                    session["sse_queue"].put(line_str)
            else:
                session["sse_queue"].put(line_str)
        except Exception as e:
            print(f"[SERVER OUT][{session['id'][:8]}] {line_str}", file=sys.stderr)

def stderr_reader_thread(session):
    proc = session["process"]
    while proc.poll() is None:
        line = proc.stderr.readline()
        if not line:
            break
        line_str = line.strip()
        if line_str:
            print(f"[SERVER ERR][{session['id'][:8]}] {line_str}", file=sys.stderr)

def session_cleanup_loop():
    while True:
        time.sleep(2)
        now = time.time()
        to_delete = []
        with sessions_lock:
            for sess_id, sess in list(sessions.items()):
                # Clean up sessions that have been inactive for more than 30 seconds
                if now - sess.get("last_activity", now) > 30.0:
                    to_delete.append(sess)
        for sess in to_delete:
            print(f"[BRIDGE] Cleaning up inactive session {sess['id']}", flush=True)
            with sessions_lock:
                if sess['id'] in sessions:
                    del sessions[sess['id']]
            try:
                sess["process"].terminate()
                sess["process"].wait(timeout=1.0)
            except:
                try:
                    sess["process"].kill()
                except:
                    pass

def main():
    global command_to_run
    parser = argparse.ArgumentParser(description="Full transport Bridge Stdio MCP server to HTTP/SSE/StreamableHTTP")
    parser.add_argument("--command", required=True, help="Command to run the stdio MCP server")
    parser.add_argument("--port", type=int, default=8099, help="HTTP port to listen on")
    args = parser.parse_args()

    command_to_run = args.command

    # Start cleanup thread
    t_clean = threading.Thread(target=session_cleanup_loop, daemon=True)
    t_clean.start()

    # Start HTTP server
    server_address = ('127.0.0.1', args.port)
    httpd = ThreadingHTTPServer(server_address, StdIOBridgeHTTPHandler)
    print(f"Full-transport Bridge HTTP/SSE Server running on http://127.0.0.1:{args.port}", flush=True)
    
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        print("Stopping bridge...", flush=True)
        with sessions_lock:
            for session_id, session in list(sessions.items()):
                try:
                    session["process"].terminate()
                except:
                    pass

if __name__ == "__main__":
    main()
