// Control page's service worker: keeps two files and answers the page from them.
self.addEventListener("install", (e) => { self.skipWaiting(); e.waitUntil(caches.open("control-1").then((c) => c.addAll(["./", "./kept.txt"]))); });
self.addEventListener("activate", (e) => e.waitUntil(self.clients.claim()));
self.addEventListener("fetch", (e) => e.respondWith(caches.match(e.request, { ignoreSearch: true }).then((r) => r || fetch(e.request))));
