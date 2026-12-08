const CACHE_NAME = "flash-v4";
const RUNTIME = "flash-runtime-v4";

const PRECACHE = [
    "/",
    "/index.html",
    "/web.html",
    "/manifest.json",
    "/favicon.ico",
    "/apple-touch-icon.png",
    "/android-chrome-192x192.png",
    "/android-chrome-512x512.png",
];

self.addEventListener("install", (event) => {
    self.skipWaiting();
    event.waitUntil(
        caches
            .open(CACHE_NAME)
            .then((cache) => cache.addAll(PRECACHE))
            .catch((e) => console.warn("cache addAll error:", e))
    );
});

self.addEventListener("activate", (event) => {
    event.waitUntil(
        caches
            .keys()
            .then((keys) => Promise.all(keys.filter((k) => k !== CACHE_NAME && k !== RUNTIME).map((k) => caches.delete(k))))
            .then(() => self.clients.claim())
    );
});

async function networkFirst(request) {
    const cache = await caches.open(RUNTIME);
    try {
        const response = await fetch(request);
        if (response && response.status === 200 && response.type === "basic") {
            cache.put(request, response.clone()).catch(() => {});
        }
        return response;
    } catch (e) {
        const cached = await cache.match(request);
        if (cached) return cached;
        const shell = await caches.match("/web.html");
        if (shell) return shell;
        throw e;
    }
}

async function cacheFirst(request) {
    const cached = await caches.match(request);
    if (cached) return cached;
    const response = await fetch(request);
    if (response && response.status === 200 && response.type === "basic") {
        const cache = await caches.open(CACHE_NAME);
        cache.put(request, response.clone()).catch(() => {});
    }
    return response;
}

self.addEventListener("fetch", (event) => {
    if (event.request.method !== "GET") return;
    const url = new URL(event.request.url);
    if (url.origin !== self.location.origin) return;
    if (url.pathname.startsWith("/api/") || url.pathname.startsWith("/ws")) return;

    // Never serve stale HTML: always try the network first so new builds are picked up.
    if (event.request.mode === "navigate" || url.pathname.endsWith(".html")) {
        event.respondWith(networkFirst(event.request));
        return;
    }

    // Vite emits content-hashed files under /assets — they are safe to cache forever.
    if (url.pathname.startsWith("/assets/")) {
        event.respondWith(cacheFirst(event.request));
        return;
    }

    // Icons, manifest, service worker itself: cache first is fine.
    event.respondWith(cacheFirst(event.request));
});

self.addEventListener("message", (event) => {
    const data = event.data || {};
    if (data.type === "SKIP_WAITING") self.skipWaiting();
});

self.addEventListener("push", (event) => {
    let data = { title: "Flash", body: "Новое сообщение", url: "/web.html" };
    try {
        if (event.data) data = { ...data, ...event.data.json() };
    } catch (e) {
        /* ignore malformed payloads */
    }
    event.waitUntil(
        self.registration.showNotification(data.title, {
            body: data.body,
            icon: "/android-chrome-192x192.png",
            badge: "/favicon.ico",
            tag: data.chat_id ? "flash-" + data.chat_id : "flash",
            data: { url: data.url || "/web.html", chat_id: data.chat_id || null },
        })
    );
});

self.addEventListener("notificationclick", (event) => {
    event.notification.close();
    const target = (event.notification.data && event.notification.data.url) || "/web.html";
    const chatId = event.notification.data && event.notification.data.chat_id;
    event.waitUntil(
        self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((list) => {
            for (const client of list) {
                if ("focus" in client) {
                    client.focus();
                    if (chatId && "postMessage" in client) {
                        client.postMessage({ type: "FLASH_OPEN_CHAT", chat_id: chatId });
                    }
                    return;
                }
            }
            if (self.clients.openWindow) return self.clients.openWindow(target);
            return undefined;
        })
    );
});
