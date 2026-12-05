const CACHE_NAME = "flash-v3";

const ASSETS = [
    "/",
    "/index.html",
    "/web.html",
    "/style.css",
    "/app.js",
    "/calls.js",
    "/manifest.json",
    "/favicon.ico",
    "/apple-touch-icon.png",
    "/android-chrome-192x192.png",
    "/android-chrome-512x512.png",
];

self.addEventListener("install", (event) => {
    self.skipWaiting();
    event.waitUntil(
        caches.open(CACHE_NAME).then((cache) => cache.addAll(ASSETS).catch((e) => console.warn("cache addAll error:", e)))
    );
});

self.addEventListener("activate", (event) => {
    event.waitUntil(
        caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE_NAME).map((k) => caches.delete(k))))
    );
    self.clients.claim();
});

self.addEventListener("fetch", (event) => {
    if (event.request.method !== "GET") return;
    const url = new URL(event.request.url);
    if (url.origin !== self.location.origin) return;
    if (url.pathname.startsWith("/api/") || url.pathname.startsWith("/ws")) return;
    event.respondWith(
        caches.match(event.request).then((cached) => cached || fetch(event.request).then((res) => {
            if (res && res.status === 200 && res.type === "basic") {
                const copy = res.clone();
                caches.open(CACHE_NAME).then((cache) => cache.put(event.request, copy)).catch(() => {});
            }
            return res;
        }).catch(() => cached))
    );
});

self.addEventListener("push", (event) => {
    let data = { title: "Flash", body: "Новое сообщение", url: "/web.html" };
    try { if (event.data) data = { ...data, ...event.data.json() }; } catch (e) {}
    event.waitUntil(
        self.registration.showNotification(data.title, {
            body: data.body,
            icon: "/android-chrome-192x192.png",
            badge: "/favicon.ico",
            tag: data.chat_id ? "flash-" + data.chat_id : "flash",
            data: { url: data.url || "/web.html" }
        })
    );
});

self.addEventListener("notificationclick", (event) => {
    event.notification.close();
    const target = (event.notification.data && event.notification.data.url) || "/web.html";
    event.waitUntil(
        self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((list) => {
            for (const client of list) {
                if (client.url.includes(target) && "focus" in client) return client.focus();
            }
            if (self.clients.openWindow) return self.clients.openWindow(target);
        })
    );
});
