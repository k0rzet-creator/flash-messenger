import type { CSSProperties } from "react";

export interface NameStyle {
    id: string;
    label: string;
    colors: [string, string, ...string[]];
}

// Soft, low-saturation gradients. IDs stay stable for existing profiles.
export const NAME_STYLES: NameStyle[] = [
    { id: "aurora", label: "Аврора", colors: ["#7fb3e8", "#b9a3e3"] },
    { id: "sunset", label: "Закат", colors: ["#f29b7e", "#e87a90"] },
    { id: "ocean", label: "Океан", colors: ["#5ba7c9", "#3d7ea6"] },
    { id: "fire", label: "Терракота", colors: ["#e39a7b", "#c9755a"] },
    { id: "candy", label: "Карамель", colors: ["#f2a7b5", "#e8b98f"] },
    { id: "mint", label: "Мята", colors: ["#7ccbb0", "#55a99a"] },
    { id: "gold", label: "Золото", colors: ["#e5c687", "#c7a25e"] },
    { id: "neon", label: "Изумруд", colors: ["#55b79a", "#2f8f83"] },
    { id: "ice", label: "Лёд", colors: ["#b7d2e8", "#86a9cc"] },
    { id: "rainbow", label: "Перламутр", colors: ["#e7b7c2", "#e7c99a", "#a9cdb0", "#9fbede", "#c4b3e3"] },
    { id: "rose", label: "Роза", colors: ["#e39ba4", "#c4707f"] },
    { id: "violet", label: "Фиалка", colors: ["#b9a4de", "#8e7bc4"] },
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
