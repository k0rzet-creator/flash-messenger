import { useCallback } from "react";
import { useStore } from "../store";

export type Lang = "ru" | "en";

export function currentLang(): Lang {
    try {
        return useStore.getState().personalization.language === "en" ? "en" : "ru";
    } catch {
        return "ru";
    }
}

/** Pick Russian or English text from the current UI language. */
export function t(ru: string, en: string, lang: Lang = currentLang()): string {
    return lang === "en" ? en : ru;
}

/** React hook: returns a translator bound to the current language from personalization. */
export function useT() {
    const lang = useStore((s) => s.personalization.language);
    return useCallback((ru: string, en: string) => (lang === "en" ? en : ru), [lang]);
}
