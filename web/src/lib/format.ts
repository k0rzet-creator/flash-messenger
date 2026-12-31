export function formatTime(iso: number): string {
    return new Date(iso).toLocaleTimeString("ru-RU", { hour: "2-digit", minute: "2-digit" });
}

export function formatDateDivider(iso: number): string {
    const d = new Date(iso);
    const now = new Date();
    const sameDay = d.toDateString() === now.toDateString();
    if (sameDay) return "Сегодня";
    const yesterday = new Date(now);
    yesterday.setDate(now.getDate() - 1);
    if (d.toDateString() === yesterday.toDateString()) return "Вчера";
    const sameYear = d.getFullYear() === now.getFullYear();
    return d.toLocaleDateString("ru-RU", {
        day: "numeric",
        month: "long",
        ...(sameYear ? {} : { year: "numeric" }),
    });
}

export function formatLastSeen(ts?: number, awayLabel?: string, lang: "ru" | "en" = "ru"): string {
    if (!ts) return lang === "en" ? "offline" : "не в сети";
    const custom = (awayLabel || "").trim();
    const prefix = custom || (lang === "en" ? "last seen" : "был(а)");
    const diff = Date.now() - ts;
    if (diff < 60_000) return `${prefix} ${lang === "en" ? "just now" : "только что"}`;
    if (diff < 3_600_000) {
        const n = Math.floor(diff / 60_000);
        return `${prefix} ${n} ${lang === "en" ? "min ago" : "мин назад"}`;
    }
    if (diff < 86_400_000) {
        const n = Math.floor(diff / 3_600_000);
        return `${prefix} ${n} ${lang === "en" ? "h ago" : "ч назад"}`;
    }
    return `${prefix} ${new Date(ts).toLocaleDateString(lang === "en" ? "en-US" : "ru-RU", { day: "numeric", month: "short" })}`;
}

export function formatChatDate(iso: number): string {
    const d = new Date(iso);
    const now = new Date();
    if (d.toDateString() === now.toDateString()) return formatTime(iso);
    const diff = now.getTime() - iso;
    if (diff < 7 * 86_400_000) {
        return d.toLocaleDateString("ru-RU", { weekday: "short" });
    }
    return d.toLocaleDateString("ru-RU", { day: "2-digit", month: "2-digit" });
}

export function plural(n: number, one: string, few: string, many: string): string {
    const mod10 = n % 10;
    const mod100 = n % 100;
    if (mod10 === 1 && mod100 !== 11) return one;
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) return few;
    return many;
}

export function truncate(text: string, max: number): string {
    if (!text) return "";
    return text.length > max ? text.slice(0, max) + "…" : text;
}
