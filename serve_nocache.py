import http.server
import socketserver
import os

class NoCacheHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cache-Control', 'no-cache, no-store, must-revalidate')
        self.send_header('Pragma', 'no-cache')
        self.send_header('Expires', '0')
        super().end_headers()

web_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'mobile', 'build', 'web')
os.chdir(web_dir)
socketserver.TCPServer.allow_reuse_address = True
with socketserver.TCPServer(("", 8080), NoCacheHandler) as httpd:
    print("Serving at port 8080 with no-cache headers")
    httpd.serve_forever()
