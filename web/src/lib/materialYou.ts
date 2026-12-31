// Material You (Material 3) dynamic color approximation for the web client.
// A tonal palette is generated from a seed colour; surfaces are neutral tones
// tinted with the seed hue, exactly like Android's Material You dark theme.

type Hsl = { h: number; s: number; l: number };

function hexToRgb(hex: string): [number, number, number] {
    const h = hex.replace("#", "");
    if (!/^[0-9a-f]{6}$/i.test(h)) return [255, 45, 111];
    return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16)];
}

function rgbToHsl(r: number, g: number, b: number): Hsl {
    r /= 255;
    g /= 255;
    b /= 255;
    const max = Math.max(r, g, b);
    const min = Math.min(r, g, b);
    let h = 0;
    let s = 0;
    const l = (max + min) / 2;
    if (max !== min) {
        const d = max - min;
        s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
        switch (max) {
            case r:
                h = (g - b) / d + (g < b ? 6 : 0);
                break;
            case g:
                h = (b - r) / d + 2;
                break;
            default:
                h = (r - g) / d + 4;
        }
        h *= 60;
    }
    return { h, s: s * 100, l: l * 100 };
}

function hslToHex(h: number, s: number, l: number): string {
    const sat = Math.max(0, Math.min(100, s)) / 100;
    const light = Math.max(0, Math.min(100, l)) / 100;
    const c = (1 - Math.abs(2 * light - 1)) * sat;
    const hp = ((h % 360) + 360) % 360 / 60;
    const x = c * (1 - Math.abs((hp % 2) - 1));
    let [r, g, b] = [0, 0, 0];
    if (hp < 1) [r, g, b] = [c, x, 0];
    else if (hp < 2) [r, g, b] = [x, c, 0];
    else if (hp < 3) [r, g, b] = [0, c, x];
    else if (hp < 4) [r, g, b] = [0, x, c];
    else if (hp < 5) [r, g, b] = [x, 0, c];
    else [r, g, b] = [c, 0, x];
    const m = light - c / 2;
    const to = (v: number) => Math.round((v + m) * 255).toString(16).padStart(2, "0");
    return `#${to(r)}${to(g)}${to(b)}`;
}

/** Tonal palette entry: fixed hue, chroma limited by tone so extremes stay soft. */
function tonal(hue: number, chroma: number, tone: number): string {
    const mid = 1 - Math.min(1, Math.abs(tone - 55) / 55);
    const saturation = Math.max(0, Math.min(96, chroma * (0.28 + 0.72 * mid)));
    return hslToHex(hue, saturation, tone);
}

export interface MaterialYouColors {
    bg: string;
    surface: string;
    surfaceHigh: string;
    surfaceHigher: string;
    surfaceHover: string;
    text: string;
    textSecondary: string;
    textMuted: string;
    accent: string;
    accentHover: string;
    accentSoft: string;
    accentContrast: string;
    border: string;
    borderStrong: string;
    shadow: string;
    shadowSoft: string;
}

function rgba(hex: string, alpha: number): string {
    const [r, g, b] = hexToRgb(hex);
    return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

export function materialYouScheme(seedHex: string, light = false): MaterialYouColors {
    const [r, g, b] = hexToRgb(seedHex);
    const { h } = rgbToHsl(r, g, b);
    if (!light) {
        const primary = tonal(h, 78, 80);
        const primaryHover = tonal(h, 78, 86);
        const primaryContainer = tonal(h, 68, 30);
        return {
            bg: tonal(h, 12, 6),
            surface: tonal(h, 12, 9),
            surfaceHigh: tonal(h, 12, 12),
            surfaceHigher: tonal(h, 13, 17),
            surfaceHover: tonal(h, 14, 22),
            text: tonal(h, 10, 94),
            textSecondary: tonal(h, 16, 76),
            textMuted: tonal(h, 16, 52),
            accent: primary,
            accentHover: primaryHover,
            accentSoft: primaryContainer,
            accentContrast: tonal(h, 70, 18),
            border: rgba(tonal(h, 30, 85), 0.12),
            borderStrong: rgba(tonal(h, 30, 85), 0.22),
            shadow: "0 18px 50px rgba(0, 0, 0, 0.5)",
            shadowSoft: "0 8px 24px rgba(0, 0, 0, 0.32)",
        };
    }
    const primary = tonal(h, 78, 40);
    return {
        bg: tonal(h, 12, 97),
        surface: tonal(h, 12, 99),
        surfaceHigh: tonal(h, 12, 94),
        surfaceHigher: tonal(h, 13, 90),
        surfaceHover: tonal(h, 14, 86),
        text: tonal(h, 10, 10),
        textSecondary: tonal(h, 16, 32),
        textMuted: tonal(h, 16, 52),
        accent: primary,
        accentHover: tonal(h, 78, 32),
        accentSoft: tonal(h, 70, 90),
        accentContrast: tonal(h, 60, 100),
        border: rgba(tonal(h, 30, 20), 0.1),
        borderStrong: rgba(tonal(h, 30, 20), 0.2),
        shadow: "0 18px 50px rgba(20, 20, 40, 0.14)",
        shadowSoft: "0 8px 24px rgba(20, 20, 40, 0.1)",
    };
}
