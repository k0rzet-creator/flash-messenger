// ============================================
// ПЕРЕМЕННЫЕ
// ============================================
let history = {
    canGoBack: false,
    canGoForward: false,
};

function updateNavButtons() {
    const btnBack = document.getElementById("btn-back");
    const btnForward = document.getElementById("btn-forward");
    if (btnBack) btnBack.disabled = !history.canGoBack;
    if (btnForward) btnForward.disabled = !history.canGoForward;
}

function updateMaximizeIcon(isMaximized) {
    const iconMax = document.querySelector(".icon-max");
    const iconRestore = document.querySelector(".icon-restore");
    if (isMaximized) {
        iconMax.style.display = "none";
        iconRestore.style.display = "block";
    } else {
        iconMax.style.display = "block";
        iconRestore.style.display = "none";
    }
}

// ============================================
// КНОПКИ НАВИГАЦИИ — отправляем команды в main.js
// ============================================
document.getElementById("btn-back").addEventListener("click", () => {
    if (window.flashApp) window.flashApp.goBack();
});

document.getElementById("btn-forward").addEventListener("click", () => {
    if (window.flashApp) window.flashApp.goForward();
});

document.getElementById("btn-reload").addEventListener("click", () => {
    if (window.flashApp) window.flashApp.reload();
});

// ============================================
// КНОПКИ ОКНА
// ============================================
document.getElementById("btn-minimize").addEventListener("click", () => {
    if (window.flashApp) window.flashApp.minimize();
});

document.getElementById("btn-maximize").addEventListener("click", async () => {
    if (window.flashApp) {
        window.flashApp.maximize();
        setTimeout(async () => {
            const isMax = await window.flashApp.isMaximized();
            updateMaximizeIcon(isMax);
        }, 100);
    }
});

document.getElementById("btn-close").addEventListener("click", () => {
    if (window.flashApp) window.flashApp.close();
});

// ============================================
// СЛУШАЕМ СОБЫТИЯ ОТ MAIN.JS
// ============================================
if (window.flashApp && window.flashApp.onNavUpdate) {
    window.flashApp.onNavUpdate((data) => {
        history.canGoBack = data.canGoBack;
        history.canGoForward = data.canGoForward;
        updateNavButtons();
    });
}

// ============================================
// РАМКА ПОД ПЕРСОНАЛИЗАЦИЮ
// ============================================
let currentTheme = { accent: "#ff2d6f", theme: "dark" };
let frameFollowsTheme = true;

function parseHex(hex) {
    const h = String(hex || "").replace("#", "");
    if (!/^[0-9a-f]{6}$/i.test(h)) return { r: 255, g: 45, b: 111 };
    return {
        r: parseInt(h.slice(0, 2), 16),
        g: parseInt(h.slice(2, 4), 16),
        b: parseInt(h.slice(4, 6), 16),
    };
}

function hexToRgb(hex) {
    const c = parseHex(hex);
    return `${c.r}, ${c.g}, ${c.b}`;
}

function mixHex(base, tint, amount) {
    const a = parseHex(base);
    const b = parseHex(tint);
    const r = Math.round(a.r + (b.r - a.r) * amount);
    const g = Math.round(a.g + (b.g - a.g) * amount);
    const bl = Math.round(a.b + (b.b - a.b) * amount);
    return "#" + [r, g, bl].map((x) => x.toString(16).padStart(2, "0")).join("");
}

function applyFrameTheme() {
    const root = document.documentElement.style;
    const accent = currentTheme.accent || "#ff2d6f";
    root.setProperty("--tb-accent", accent);
    if (!frameFollowsTheme) {
        root.setProperty("--tb-bg", "#0c0c10");
        root.setProperty("--tb-content", "#08080a");
        root.setProperty("--tb-fg", "#ffffff");
        root.setProperty("--tb-muted", "#8b8b96");
        root.setProperty("--tb-border", "rgba(255, 255, 255, 0.04)");
        root.setProperty("--tb-hover", "rgba(255, 255, 255, 0.06)");
        root.setProperty("--tb-active", "rgba(255, 255, 255, 0.1)");
        return;
    }
    const light = currentTheme.theme === "light";
    if (light) {
        root.setProperty("--tb-bg", mixHex("#f3f3f7", accent, 0.08));
        root.setProperty("--tb-content", "#f3f3f7");
        root.setProperty("--tb-fg", "#16161c");
        root.setProperty("--tb-muted", "#6b6b76");
        root.setProperty("--tb-border", "rgba(0, 0, 0, 0.08)");
        root.setProperty("--tb-hover", "rgba(0, 0, 0, 0.06)");
        root.setProperty("--tb-active", "rgba(0, 0, 0, 0.1)");
    } else {
        root.setProperty("--tb-bg", mixHex("#0c0c10", accent, 0.1));
        root.setProperty("--tb-content", mixHex("#08080a", accent, 0.035));
        root.setProperty("--tb-fg", "#ffffff");
        root.setProperty("--tb-muted", "#9a9aa6");
        root.setProperty("--tb-border", `rgba(${hexToRgb(accent)}, 0.18)`);
        root.setProperty("--tb-hover", "rgba(255, 255, 255, 0.07)");
        root.setProperty("--tb-active", "rgba(255, 255, 255, 0.12)");
    }
}

if (window.flashApp && window.flashApp.onThemeUpdate) {
    window.flashApp.onThemeUpdate((data) => {
        if (!data) return;
        currentTheme = { accent: data.accent || "#ff2d6f", theme: data.theme === "light" ? "light" : "dark" };
        frameFollowsTheme = data.frameFollowsTheme !== false;
        applyFrameTheme();
    });
}

if (window.flashApp && window.flashApp.onDesktopSettings) {
    window.flashApp.onDesktopSettings((settings) => {
        if (!settings) return;
        frameFollowsTheme = settings.frame_follows_theme !== false;
        applyFrameTheme();
    });
}

// Двойной клик по пустой части рамки — развернуть/свернуть окно
const titlebarEl = document.querySelector(".titlebar");
if (titlebarEl) {
    titlebarEl.addEventListener("dblclick", (e) => {
        if (e.target.closest("button")) return;
        if (window.flashApp) window.flashApp.maximize();
    });
}