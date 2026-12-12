import { useEffect } from "react";
import { useStore } from "../store";

const SECRET = "flash";
const EASTER = [
    "⚡ Пасхалка найдена: Flash-режим активирован!",
    "⚡ Ты быстрее молнии. Пасхалка найдена!",
    "⚡ Секретный код сработал. Держи молнию!",
];

/** Tiny easter egg: type "flash" anywhere to trigger a short party mode. */
export function EasterEgg() {
    useEffect(() => {
        let buffer = "";
        function onKey(event: KeyboardEvent) {
            const target = event.target as HTMLElement | null;
            if (target && (target.tagName === "INPUT" || target.tagName === "TEXTAREA")) return;
            if (event.key.length !== 1) return;
            buffer = (buffer + event.key.toLowerCase()).slice(-SECRET.length);
            if (buffer !== SECRET) return;
            buffer = "";
            document.body.classList.add("flash-party");
            useStore.getState().toast(EASTER[Math.floor(Math.random() * EASTER.length)], "success");
            window.setTimeout(() => document.body.classList.remove("flash-party"), 3200);
        }
        window.addEventListener("keydown", onKey);
        return () => window.removeEventListener("keydown", onKey);
    }, []);
    return null;
}
