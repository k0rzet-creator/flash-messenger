const { app, BrowserWindow, BrowserView, Tray, Menu, shell, ipcMain, session, Notification, nativeImage } = require("electron");
const path = require("path");
const fs = require("fs");

const CONFIG_PATH = path.join(__dirname, "client.json");

let CONFIG = {
    window_width: 1200,
    window_height: 800,
    min_width: 900,
    min_height: 600,
    titlebar_height: 36,
};

if (fs.existsSync(CONFIG_PATH)) {
    try {
        CONFIG = { ...CONFIG, ...JSON.parse(fs.readFileSync(CONFIG_PATH, "utf-8")) };
    } catch (e) {
        console.error("config load error:", e);
    }
}

let mainWindow = null;
let appView = null;
let tray = null;
let isQuitting = false;

const PARTITION = "persist:flash";
const APP_URL = process.env.FLASH_APP_URL || "https://flash-msg.site/web.html";
const IS_DEV = !app.isPackaged;
const STARTED_HIDDEN = process.argv.includes("--hidden") || process.argv.includes("--minimized");

// ===== НАСТРОЙКИ ПРИЛОЖЕНИЯ (хранятся в userData, а не в папке установки) =====
const DEFAULT_DESKTOP_SETTINGS = {
    launch_at_login: false,
    start_minimized: false,
    close_to_tray: true,
    notifications: true,
    frame_follows_theme: true,
};
let desktopSettings = { ...DEFAULT_DESKTOP_SETTINGS };
let currentTheme = { accent: "#ff2d6f", theme: "dark" };

function desktopSettingsPath() {
    return path.join(app.getPath("userData"), "desktop-settings.json");
}

function loadDesktopSettings() {
    try {
        const raw = JSON.parse(fs.readFileSync(desktopSettingsPath(), "utf-8"));
        desktopSettings = { ...DEFAULT_DESKTOP_SETTINGS, ...sanitizeDesktopSettings(raw) };
    } catch (e) {
        desktopSettings = { ...DEFAULT_DESKTOP_SETTINGS };
    }
}

function sanitizeDesktopSettings(input) {
    const out = {};
    for (const key of Object.keys(DEFAULT_DESKTOP_SETTINGS)) {
        if (typeof input?.[key] === "boolean") out[key] = input[key];
    }
    return out;
}

function saveDesktopSettings() {
    try {
        fs.mkdirSync(path.dirname(desktopSettingsPath()), { recursive: true });
        fs.writeFileSync(desktopSettingsPath(), JSON.stringify(desktopSettings, null, 2));
    } catch (e) {
        console.warn("desktop settings save error:", e);
    }
}

function applyLoginItemSettings() {
    try {
        app.setLoginItemSettings({
            openAtLogin: !!desktopSettings.launch_at_login,
            path: process.execPath,
            args: desktopSettings.start_minimized && app.isPackaged ? ["--hidden"] : [],
        });
    } catch (e) {
        console.warn("login item error:", e);
    }
}

function broadcastDesktopSettings() {
    const targets = [mainWindow?.webContents, appView?.webContents].filter(Boolean);
    for (const wc of targets) {
        try { wc.send("desktop-settings-update", desktopSettings); } catch (_) {}
    }
    sendThemeToTitlebar();
}

function sendThemeToTitlebar() {
    if (!mainWindow || mainWindow.isDestroyed()) return;
    try {
        mainWindow.webContents.send("theme-update", {
            ...currentTheme,
            frameFollowsTheme: !!desktopSettings.frame_follows_theme,
        });
    } catch (_) {}
}

app.setAppUserModelId("com.k0rzet.flash");

// Один процесс на пользователя: повторный запуск не создаёт второе окно и иконку в трее,
// а разворачивает уже работающее приложение.
const gotSingleInstanceLock = app.requestSingleInstanceLock();
if (!gotSingleInstanceLock) {
    app.quit();
} else {
    app.on("second-instance", () => {
        showMainWindow();
    });
}

function showMainWindow() {
    if (!mainWindow || mainWindow.isDestroyed()) {
        if (app.isReady()) createWindow();
        return;
    }
    if (mainWindow.isMinimized()) mainWindow.restore();
    if (!mainWindow.isVisible()) mainWindow.show();
    mainWindow.setSkipTaskbar(false);
    mainWindow.focus();
}

function updateViewBounds() {
    if (!mainWindow || !appView) return;
    const bounds = mainWindow.getContentBounds();
    appView.setBounds({
        x: 0,
        y: CONFIG.titlebar_height,
        width: bounds.width,
        height: bounds.height - CONFIG.titlebar_height,
    });
}

function sendNavUpdate() {
    if (!mainWindow || !appView) return;
    try {
        const nav = appView.webContents.navigationHistory;
        mainWindow.webContents.send("nav-update", {
            canGoBack: nav.canGoBack(),
            canGoForward: nav.canGoForward(),
        });
    } catch (e) {}
}

function createWindow() {
    mainWindow = new BrowserWindow({
        width: CONFIG.window_width,
        height: CONFIG.window_height,
        minWidth: CONFIG.min_width,
        minHeight: CONFIG.min_height,
        frame: false,
        backgroundColor: "#0f0f12",
        icon: path.join(__dirname, "icon.ico"),
        show: false,
        webPreferences: {
            preload: path.join(__dirname, "preload.js"),
            contextIsolation: true,
            nodeIntegration: false,
        },
    });

    mainWindow.loadFile("titlebar.html");
    Menu.setApplicationMenu(null);

    appView = new BrowserView({
        webPreferences: {
            contextIsolation: true,
            nodeIntegration: false,
            partition: PARTITION,
            preload: path.join(__dirname, "preload.js"),
        },
    });

    mainWindow.setBrowserView(appView);
    updateViewBounds();

    appView.webContents.loadURL(APP_URL);

    appView.webContents.on("did-navigate", sendNavUpdate);
    appView.webContents.on("did-navigate-in-page", sendNavUpdate);

    appView.webContents.on("did-fail-load", (e, code, desc, url) => {
        console.error("VIEW FAILED:", code, desc, url);
    });

    appView.webContents.on("did-finish-load", () => {
        console.log("VIEW LOADED:", appView.webContents.getURL());
    });

    appView.webContents.setWindowOpenHandler(({ url }) => {
        if (/^https?:\/\//i.test(url)) shell.openExternal(url);
        return { action: "deny" };
    });

    mainWindow.on("resize", updateViewBounds);
    mainWindow.on("maximize", updateViewBounds);
    mainWindow.on("unmaximize", updateViewBounds);

    mainWindow.once("ready-to-show", () => {
        if (STARTED_HIDDEN && desktopSettings.start_minimized) return;
        mainWindow.show();
    });

    mainWindow.webContents.on("did-finish-load", () => {
        sendThemeToTitlebar();
        try { mainWindow.webContents.send("desktop-settings-update", desktopSettings); } catch (_) {}
    });

    mainWindow.on("close", (event) => {
        if (isQuitting) return;
        if (desktopSettings.close_to_tray) {
            event.preventDefault();
            mainWindow.hide();
        } else {
            isQuitting = true;
            app.quit();
        }
    });

    mainWindow.on("closed", () => {
        mainWindow = null;
        appView = null;
    });
}

function createTray() {
    try {
        const iconPath = path.join(__dirname, "icon.ico");
        if (!fs.existsSync(iconPath)) return;

        // Иконка из asar: nativeImage надёжнее, чем прямой путь в Tray.
        const trayIcon = nativeImage.createFromPath(iconPath);
        tray = new Tray(trayIcon.isEmpty() ? iconPath : trayIcon);
        const menu = Menu.buildFromTemplate([
            {
                label: "Показать Flash",
                click: () => showMainWindow(),
            },
            { type: "separator" },
            {
                label: "Выйти",
                click: () => {
                    isQuitting = true;
                    app.quit();
                },
            },
        ]);
        tray.setToolTip("Flash — мессенджер");
        tray.setContextMenu(menu);
        tray.on("click", () => {
            if (!mainWindow) return;
            if (mainWindow.isVisible() && mainWindow.isFocused() && !mainWindow.isMinimized()) {
                mainWindow.hide();
            } else {
                showMainWindow();
            }
        });
    } catch (e) {
        console.warn("Tray error:", e);
    }
}

// ===== IPC — ТОЛЬКО УПРАВЛЕНИЕ ОКНОМ =====
ipcMain.on("window-minimize", () => { if (mainWindow) mainWindow.minimize(); });
ipcMain.on("window-maximize", () => {
    if (!mainWindow) return;
    if (mainWindow.isMaximized()) mainWindow.unmaximize();
    else mainWindow.maximize();
});
ipcMain.on("window-close", () => { if (mainWindow) mainWindow.close(); });
ipcMain.handle("window-is-maximized", () => mainWindow ? mainWindow.isMaximized() : false);

// ===== IPC — НАСТРОЙКИ ПРИЛОЖЕНИЯ И ТЕМА РАМКИ =====
ipcMain.handle("desktop-get-settings", () => desktopSettings);
ipcMain.handle("desktop-set-settings", (event, patch) => {
    if (event.sender !== appView?.webContents && event.sender !== mainWindow?.webContents) {
        return desktopSettings;
    }
    desktopSettings = { ...desktopSettings, ...sanitizeDesktopSettings(patch) };
    saveDesktopSettings();
    applyLoginItemSettings();
    broadcastDesktopSettings();
    return desktopSettings;
});

ipcMain.on("theme-changed", (event, data) => {
    if (event.sender !== appView?.webContents) return;
    const accent = typeof data?.accent === "string" && /^#[0-9a-f]{6}$/i.test(data.accent) ? data.accent : "#ff2d6f";
    const theme = data?.theme === "light" ? "light" : "dark";
    currentTheme = { accent, theme };
    sendThemeToTitlebar();
});

// ===== IPC — НАВИГАЦИЯ =====
ipcMain.on("nav-back", () => {
    if (!appView) return;
    const nav = appView.webContents.navigationHistory;
    if (nav.canGoBack()) nav.goBack();
});
ipcMain.on("nav-forward", () => {
    if (!appView) return;
    const nav = appView.webContents.navigationHistory;
    if (nav.canGoForward()) nav.goForward();
});
ipcMain.on("nav-reload", () => {
    if (!appView) return;
    appView.webContents.session.clearCache().then(() =>
        appView.webContents.reloadIgnoringCache()
    );
});

// ===== IPC — УВЕДОМЛЕНИЯ (safety net; основная фильтрация в app.js) =====
ipcMain.on("show-notification", (event, data) => {
    if (!data) return;

    // Защита от своих сообщений (на случай, если app.js забыл отфильтровать)
    if (data.is_own === true || data.own === true || data.is_mine === true) return;

    const myIds = [data.my_id, data.my_user_id, data.current_user_id, data.self_id].filter(Boolean);
    const senderIds = [data.sender_id, data.author_id, data.from_id, data.user_id].filter(Boolean);
    for (const myId of myIds) {
        for (const senderId of senderIds) {
            if (String(myId) === String(senderId)) return;
        }
    }
    if (data.sender_username && data.my_username &&
        String(data.sender_username).toLowerCase() === String(data.my_username).toLowerCase()) {
        return;
    }

    if (!Notification.isSupported()) {
        console.log("Notifications not supported");
        return;
    }
    if (!desktopSettings.notifications) return;
    // Если окно в фокусе, системное уведомление не нужно.
    if (mainWindow && mainWindow.isVisible() && mainWindow.isFocused()) return;

    try {
        const notif = new Notification({
            title: data.title || "Flash",
            body: data.body || "Новое сообщение",
            icon: path.join(__dirname, "icon.ico"),
        });

        notif.on("click", () => {
            showMainWindow();
            if (appView) {
                appView.webContents.send("open-chat-from-notification", data.chat_id);
            }
        });

        notif.show();
    } catch (e) {
        console.warn("notification error:", e);
    }
});

// ===== LIFECYCLE =====
if (gotSingleInstanceLock) {
    app.whenReady().then(() => {
        // Кэш-busting ТОЛЬКО для app-сессии и ТОЛЬКО в dev
        if (IS_DEV) {
            const appSession = session.fromPartition(PARTITION);
            appSession.clearCache().catch(() => {});
            appSession.webRequest.onBeforeSendHeaders((details, callback) => {
                details.requestHeaders["Cache-Control"] = "no-cache, no-store, must-revalidate";
                details.requestHeaders["Pragma"] = "no-cache";
                callback({ requestHeaders: details.requestHeaders });
            });
        }

        loadDesktopSettings();
        applyLoginItemSettings();
        createWindow();
        createTray();

        app.on("activate", () => {
            showMainWindow();
        });
    });
}

app.on("before-quit", () => { isQuitting = true; });
app.on("window-all-closed", () => {
    // Приложение живёт в трее, пока пользователь явно не выберет «Выйти».
    if (isQuitting && process.platform !== "darwin") app.quit();
});
app.on("quit", () => {
    if (tray) { try { tray.destroy(); } catch (_) {} tray = null; }
});