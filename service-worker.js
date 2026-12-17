const APP = "/functions/v1/ia-personal-web";
const CACHE = "ia-personal-shell-v2";

self.addEventListener("install", event =>
  event.waitUntil(
    caches.open(CACHE)
      .then(cache => cache.add(APP))
      .then(() => self.skipWaiting())
  )
);

self.addEventListener("activate", event =>
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(
        keys
          .filter(key => key.startsWith("ia-personal-shell-") && key !== CACHE)
          .map(key => caches.delete(key))
      ))
      .then(() => self.clients.claim())
  )
);

self.addEventListener("fetch", event => {
  const request = event.request;
  if (request.method !== "GET" || new URL(request.url).origin !== self.location.origin) return;

  // Solo se almacenan navegaciones del shell. Las llamadas API autenticadas
  // (fetch/XHR), POST y respuestas privadas nunca entran en esta caché.
  if (request.mode === "navigate") {
    event.respondWith(
      fetch(request).then(response => {
        if (response.ok) {
          event.waitUntil(caches.open(CACHE).then(cache => cache.put(APP, response.clone())));
        }
        return response;
      }).catch(() => caches.match(APP))
    );
  }
});
