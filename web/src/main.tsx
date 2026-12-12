import { createRoot } from "react-dom/client";
import "./styles/app.css";
import { App } from "./App";
import { EasterEgg } from "./components/EasterEgg";
import { FirstRunSplash } from "./components/FirstRunSplash";

const root = document.getElementById("root");
if (root) {
    createRoot(root).render(
        <>
            <App />
            <FirstRunSplash />
            <EasterEgg />
        </>
    );
}

if ("serviceWorker" in navigator) {
    window.addEventListener("load", () => {
        navigator.serviceWorker.register("/sw.js").catch(() => undefined);
    });
}
