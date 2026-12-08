import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { resolve } from "node:path";

// The built client is served directly by ../server/server.js from server/public.
// web.html and admin.html keep their historical URLs (PWA, Electron and links rely on them).
export default defineConfig({
    plugins: [react()],
    base: "/",
    build: {
        outDir: resolve(__dirname, "../server/public"),
        emptyOutDir: false,
        assetsDir: "assets",
        sourcemap: false,
        rollupOptions: {
            input: {
                web: resolve(__dirname, "web.html"),
                admin: resolve(__dirname, "admin.html"),
            },
        },
    },
    server: {
        port: 5173,
        proxy: {
            "/api": { target: "http://127.0.0.1:2212", changeOrigin: true },
            "/ws": { target: "ws://127.0.0.1:2212", ws: true },
        },
    },
});
