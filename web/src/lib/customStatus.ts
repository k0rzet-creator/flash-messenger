import { useEffect, useState } from "react";

const KEY = "flash_custom_status";
const EVENT = "flash:status";
export const STATUS_PRESETS = [
    "В сети",
    "Ушёл кодить",
    "Ем шаурму",
    "Слушаю музыку",
    "На встрече",
    "Не беспокоить",
];

export function getCustomStatus(): string {
    try {
        return localStorage.getItem(KEY) || "";
    } catch {
        return "";
    }
}

export function setCustomStatus(value: string) {
    try {
        const clean = value.slice(0, 40);
        if (clean) localStorage.setItem(KEY, clean);
        else localStorage.removeItem(KEY);
        window.dispatchEvent(new CustomEvent(EVENT));
    } catch {
        /* ignore */
    }
}

export function useCustomStatus(): string {
    const [value, setValue] = useState(getCustomStatus);
    useEffect(() => {
        const update = () => setValue(getCustomStatus());
        window.addEventListener(EVENT, update);
        window.addEventListener("storage", update);
        return () => {
            window.removeEventListener(EVENT, update);
            window.removeEventListener("storage", update);
        };
    }, []);
    return value;
}
