"""Loopback-only HTTP server for the real-curl test.

Answers GET with a JSON body and writes the request method and the
Authorization header it saw to the file named in argv[2]. Any other method
gets a 405. Prints the port it bound to, then serves one request.
"""
import http.server
import json
import sys

log_path = sys.argv[1]


class Handler(http.server.BaseHTTPRequestHandler):
    def _record(self):
        with open(log_path, "a") as f:
            f.write(f"{self.command} {self.path} auth={self.headers.get('Authorization')}\n")

    def do_GET(self):
        self._record()
        body = json.dumps([{"id": 1, "name": "Bio &amp; Chem", "description": "<p>Read <b>ch. 3</b></p>"}]).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _reject(self):
        self._record()
        self.send_response(405)
        self.end_headers()

    do_POST = do_PUT = do_DELETE = do_PATCH = _reject

    def log_message(self, *args):
        pass


server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
print(server.server_address[1], flush=True)
server.handle_request()
