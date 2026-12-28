// RITMO Dev only (preview branch): what this browser says about RITMO's offline copy, in words a test can read.
// ?look only looks; without it the page also registers sw.js the way the app does and reports each step.
const say = (t) => { const p = document.createElement("p"); p.textContent = "SWS " + t; document.getElementById("out").append(p); };
addEventListener("securitypolicyviolation", (e) => say("policy " + e.violatedDirective + " " + e.blockedURI));
if (window.trustedTypes) trustedTypes.createPolicy("default", { createScriptURL: (u) => { if (new URL(u, location.href).origin !== location.origin) throw new TypeError("refused"); return u; } });
const kept = async () => { let n = 0; for (const k of await caches.keys()) n += (await (await caches.open(k)).keys()).length; return n; };
const look = async () => { const r = await navigator.serviceWorker.getRegistration(new URL("./", location.href).href); say("registration " + (r ? ["installing", "waiting", "active"].filter((k) => r[k]).map((k) => k + ":" + r[k].state).join(" ") || "empty" : "none") + ", kept files " + (await kept())); };
(async () => {
  try {
    await look();
    if (!location.search.includes("look")) {
      const r = await navigator.serviceWorker.register("sw.js", { updateViaCache: "none" }); say("registered");
      if (location.search.includes("update")) setTimeout(() => { say("asked for an update"); r.update().then(() => say("update answered"), (e) => say("update error " + e.name + ": " + e.message)); }, +new URLSearchParams(location.search).get("update"));
      const w = r.installing || r.waiting || r.active; say("worker " + w.state); w.addEventListener("statechange", () => say("worker " + w.state));
      for (let i = 0; i < 45 && !/^(activated|redundant)$/.test(w.state); i++) await new Promise((d) => setTimeout(d, 1000));
      await look();
    }
  } catch (e) { say("error " + e.name + ": " + e.message); }
  say("finished");
})();
