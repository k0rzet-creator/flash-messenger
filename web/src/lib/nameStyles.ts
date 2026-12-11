import type { CSSProperties } from "react";

export interface NameStyle {
    id: string;
    label: string;
    colors: [string, string, ...string[]];
}

export const NAME_STYLES: NameStyle[] = [
    { id: "aurora", label: "Аврора", colors: ["#4facfe", "#a855f7"] },
    { id: "sunset", label: "Закат", colors: ["#ff7a18", "#ff2d6f"] },
    { id: "ocean", label: "Океан", colors: ["#22d3ee", "#2563eb"] },
    { id: "fire", label: "Огонь", colors: ["#f97316", "#ef4444", "#facc15"] },
    { id: "candy", label: "Карамель", colors: ["#f472b6", "#a78bfa"] },
    { id: "mint", label: "Мята", colors: ["#34d399", "#06b6d4"] },
    { id: "gold", label: "Золото", colors: ["#fde047", "#f59e0b", "#d97706"] },
    { id: "neon", label: "Неон", colors: ["#22ff88", "#00e5ff", "#c084fc"] },
    { id: "ice", label: "Лёд", colors: ["#e0f2fe", "#7dd3fc", "#38bdf8"] },
    { id: "rainbow", label: "Радуга", colors: ["#ff4d4d", "#ffb020", "#37d67a", "#2f9bff", "#b15cff"] },
    { id: "rose", label: "Роза", colors: ["#fb7185", "#e11d48"] },
    { id: "violet", label: "Фиалка", colors: ["#c084fc", "#7c3aed"] },
];

const STYLE_MAP = new Map(NAME_STYLES.map((style) => [style.id, style]));

export function nameStyle(id?: string | null): NameStyle | null {
    if (!id) return null;
    return STYLE_MAP.get(id) || null;
}

export function nameStyleGradient(id?: string | null): string | null {
    const style = nameStyle(id);
    return style ? `linear-gradient(90deg, ${style.colors.join(", ")})` : null;
}

export function nameStylePreview(style: NameStyle): CSSProperties {
    return {
        backgroundImage: `linear-gradient(90deg, ${style.colors.join(", ")})`,
        WebkitBackgroundClip: "text",
        backgroundClip: "text",
        color: "transparent",
    };
}
