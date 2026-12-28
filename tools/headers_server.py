"""Serves the real app's files on localhost:8002 with some of its security headers left out, one folder per variant, so a
simulated iPhone can say which header (if any) stops the service worker. /<variant>/status.html registers sw.js and writes what happened."""
import http.server, socketserver, urllib.request, urllib.error
LIVE, DEV = "https://ritmoapp.pages.dev/", "https://preview.ritmoapp.pages.dev/"
SECURITY = {"content-security-policy", "cross-origin-opener-policy", "cross-origin-resource-policy", "permissions-policy", "referrer-policy", "x-content-type-options", "x-frame-options"}
VARIANTS = {
    "live-all": (LIVE, SECURITY, ""), "live-none": (LIVE, set(), ""), "live-csp": (LIVE, {"content-security-policy"}, ""), "live-nocsp": (LIVE, SECURITY - {"content-security-policy"}, ""),
    "plain": (LIVE, set(), ""), "asks-early": (LIVE, set(), ""), "asks-at-once": (LIVE, set(), ""),
    "dev-all": (DEV, SECURITY, ""), "dev-none": (DEV, set(), ""), "dev-notrusted": (DEV, SECURITY, "trusted"),
}
STATUS_JS = b"""const say = (t) => { const p = document.createElement("p"); p.textContent = "SWS " + t; document.getElementById("out").append(p); };
addEventListener("securitypolicyviolation", (e) => say("policy " + e.violatedDirective + " " + e.blockedURI));
// RITMO's own page rule (src/trusted-types.ts): only this site's scripts.
if (window.trustedTypes) trustedTypes.createPolicy("default", { createScriptURL: (u) => new URL(u, location.href).origin === location.origin ? u : null });
(async () => {
  try {
    const r = await navigator.serviceWorker.register("sw.js", { updateViaCache: "none" }); say("registered");
    const w = r.installing || r.waiting || r.active; say("worker " + w.state); w.addEventListener("statechange", () => say("worker " + w.state));
    if (w.state === "activated") say("already there");
  } catch (e) { say("error " + e.name + ": " + e.message); }
  const until = Date.now() + 60000; let state = "";
  while (Date.now() < until && state !== "activated" && state !== "redundant") { await new Promise((r) => setTimeout(r, 1000)); state = /worker (activated|redundant)/.exec(document.body.innerText)?.[1] ?? (/error/.test(document.body.innerText) ? "redundant" : ""); }
  setTimeout(async () => { let n = 0; for (const k of await caches.keys()) if (k.includes(location.pathname.split("/")[1] + "/")) n += (await (await caches.open(k)).keys()).length; say("kept files " + n); say("finished"); }, 1500);
})();"""
kept = {}
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        parts = self.path.split("?")[0].lstrip("/").split("/", 1)
        if parts[0] not in VARIANTS or len(parts) < 2: self.send_error(404); return
        base, keep, drop = VARIANTS[parts[0]]; name = parts[1]
        own = {"status.html": (b'<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><h1>' + parts[0].encode() + b'</h1><div id="out"></div><script src="status.js"></script>', "text/html"), "status.js": (STATUS_JS, "text/javascript")}
        if name in ("swcheck.html", "swcheck.js"):
            own[name] = (b'<!doctype html><meta charset="utf-8"><h1>look</h1><div id="out"></div><script src="swcheck.js"></script>', "text/html") if name.endswith("html") else (open("tools/swcheck.js", "rb").read(), "text/javascript")
        src = base if name in own else base + name
        if src not in kept:
            class Stay(urllib.request.HTTPRedirectHandler):
                def redirect_request(self, *a): return None
            try: r = urllib.request.build_opener(Stay).open(urllib.request.Request(src, headers={"User-Agent": "header-test"})); kept[src] = (r.status, dict(r.headers), r.read())
            except urllib.error.HTTPError as e: kept[src] = (e.code, dict(e.headers), e.read())
        status, heads, body = kept[src]; low = {k.lower(): v for k, v in heads.items()}
        if name in own: status, body, low["content-type"] = 200, own[name][0], own[name][1]
        self.send_response(status)
        for k in ("content-type", "cache-control"): 
            if k in low: self.send_header(k, low[k])
        if "location" in low: self.send_header("Location", f"/{parts[0]}/")
        for k in keep:
            if k in low:
                v = low[k]
                if drop: v = "; ".join(d for d in v.split("; ") if drop not in d)
                self.send_header(k, v)
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def log_message(self, *a): pass
class S(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True
S(("127.0.0.1", 8002), H).serve_forever()
