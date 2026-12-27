"""Cuts and restores the simulated iPhone's connection to Cloudflare (the simulator has no Airplane Mode).
Run as root on the Mac runner: GET /off blocks Cloudflare's addresses with pf, GET /on lifts it. Everything else stays up."""
import http.server, subprocess
RULES = "block return out quick proto {tcp, udp} from any to {104.16.0.0/13, 104.24.0.0/14, 172.64.0.0/13, 188.114.96.0/20, 2606:4700::/32}\npass all\n"
def pf(*args, text=None):
    r = subprocess.run(["/sbin/pfctl", *args], input=text, capture_output=True, text=True)
    print("pfctl", args, r.returncode, r.stderr.strip()[-200:], flush=True)
class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/off": pf("-E", "-f", "-", text=RULES)
        if self.path == "/on": pf("-f", "-", text="pass all\n")
        ok = subprocess.run(["curl", "-sS", "-m", "8", "-o", "/dev/null", "https://preview.ritmoapp.pages.dev/"], capture_output=True).returncode == 0
        body = f"preview reachable: {ok}".encode()
        self.send_response(200); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def log_message(self, *a): pass
http.server.HTTPServer(("127.0.0.1", 8001), Handler).serve_forever()
