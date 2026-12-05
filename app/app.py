import os, socket
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

class H(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        v = os.getenv("VERSION", "dev")
        self.wfile.write(f"ok version={v} pod={socket.gethostname()}\n".encode())

ThreadingHTTPServer(("0.0.0.0", 8080), H).serve_forever()