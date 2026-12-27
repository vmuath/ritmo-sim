"""Cuts and restores the simulated iPhone's connection to Cloudflare (the simulator has no Airplane Mode).
Run as root on the Mac runner: GET /off blocks Cloudflare's addresses with pf, GET /on lifts it. Everything else stays up.
/sw prints what WebKit has kept on disk for opening without a connection (service workers, their caches) and its log; /kill closes the web app."""
import http.server, os, subprocess, sys
UDID = sys.argv[1] if len(sys.argv) > 1 else ""
DATA = f"/Users/runner/Library/Developer/CoreSimulator/Devices/{UDID}/data"
def sh(cmd):
    r = subprocess.run(["sudo", "-H", "-i", "-u", "runner", "bash", "-c", cmd], capture_output=True, text=True); return r.stdout + r.stderr[-300:]
def kept():
    out = [subprocess.run(["date", "-u", "+%H:%M:%S"], capture_output=True, text=True).stdout.strip()]
    for root, dirs, files in os.walk(DATA):
        if "serviceworker" in root.lower() and files: out += [f"SW {os.path.relpath(root, DATA)[-150:]}/{f} {os.path.getsize(os.path.join(root, f))}" for f in files]
        if os.path.basename(root) == "CacheStorage":
            n = b = 0
            for r, _, fs in os.walk(root):
                for f in fs: n += 1; b += os.path.getsize(os.path.join(r, f))
            out.append(f"CACHE {os.path.relpath(root, DATA)[-150:]} files {n} bytes {b}")
    out.append(subprocess.run(f"find {DATA} -ipath '*webkit*' \\( -iname '*serviceworker*' -o -iname '*.sqlite3' -o -iname 'origin' -o -iname 'salt' \\) | sed 's#{DATA}/##' | head -40", shell=True, capture_output=True, text=True).stdout)
    return "\n".join(out)
RULES = "block return out quick proto {tcp, udp} from any to {104.16.0.0/13, 104.24.0.0/14, 172.64.0.0/13, 188.114.96.0/20, 2606:4700::/32}\npass all\n"
def pf(*args, text=None):
    r = subprocess.run(["/sbin/pfctl", *args], input=text, capture_output=True, text=True)
    print("pfctl", args, r.returncode, r.stderr.strip()[-200:], flush=True)
class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/off": pf("-E", "-f", "-", text=RULES)
        if self.path == "/on": pf("-f", "-", text="pass all\n")
        if self.path == "/sw": print(kept(), flush=True)
        if self.path == "/log": print(sh(f"xcrun simctl spawn {UDID} log show --last 4m --style compact --predicate 'subsystem == \"com.apple.WebKit\" AND (category == \"ServiceWorker\" OR eventMessage CONTAINS[c] \"serviceworker\")' | cut -c1-260 | tail -120"), flush=True)
        if self.path == "/kill": print("kill", sh(f"xcrun simctl terminate {UDID} com.apple.webapp"), flush=True)
        # The control page's server (port 8000): stopped and started again.
        if self.path == "/webstop": subprocess.run(["pkill", "-f", "http.server 8000"]); print("web server stopped", flush=True)
        if self.path == "/webstart": subprocess.Popen(["python3", "-m", "http.server", "8000"], cwd="pages", stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); print("web server started", flush=True)
        ok = subprocess.run(["curl", "-sS", "-m", "8", "-o", "/dev/null", "https://preview.ritmoapp.pages.dev/"], capture_output=True).returncode == 0
        body = f"preview reachable: {ok}".encode()
        self.send_response(200); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def log_message(self, *a): pass
http.server.HTTPServer(("127.0.0.1", 8001), Handler).serve_forever()
