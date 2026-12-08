import { createRoot } from "react-dom/client";
import "./styles/app.css";
import { App } from "./App";

const root = document.getElementById("root");
if (root) {
    createRoot(root).render(<App />);
}

if ("serviceWorker" in navigator) {
    window.addEventListener("load", () => {
        navigator.serviceWorker.register("/sw.js").catch(() => undefined);
    });
}
