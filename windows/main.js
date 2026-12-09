const { app, BrowserWindow, BrowserView, Tray, Menu, shell, ipcMain, session, Notification } = require("electron");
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
const APP_URL = "https://flash-msg.site/web.html";
const IS_DEV = !app.isPackaged;

app.setAppUserModelId("com.k0rzet.flash");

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

    appView.webContents.session.clearCache().then(() => {
        appView.webContents.loadURL(APP_URL);
    });

    appView.webContents.on("did-navigate", sendNavUpdate);
    appView.webContents.on("did-navigate-in-page", sendNavUpdate);

    appView.webContents.on("did-fail-load", (e, code, desc, url) => {
        console.error("VIEW FAILED:", code, desc, url);
    });

    appView.webContents.on("did-finish-load", () => {
        console.log("VIEW LOADED:", appView.webContents.getURL());
    });

    appView.webContents.setWindowOpenHandler(({ url }) => {
        shell.openExternal(url);
        return { action: "deny" };
    });

    mainWindow.on("resize", updateViewBounds);
    mainWindow.on("maximize", updateViewBounds);
    mainWindow.on("unmaximize", updateViewBounds);

    mainWindow.once("ready-to-show", () => mainWindow.show());

    mainWindow.on("close", (event) => {
        if (!isQuitting) {
            event.preventDefault();
            mainWindow.hide();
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

        tray = new Tray(iconPath);
        const menu = Menu.buildFromTemplate([
            {
                label: "Показать Flash",
                click: () => {
                    if (mainWindow) {
                        mainWindow.show();
                        mainWindow.focus();
                    } else {
                        createWindow();
                    }
                },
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
            if (mainWindow.isVisible()) mainWindow.hide();
            else {
                mainWindow.show();
                mainWindow.focus();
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

    try {
        const notif = new Notification({
            title: data.title || "Flash",
            body: data.body || "Новое сообщение",
            icon: path.join(__dirname, "icon.ico"),
        });

        notif.on("click", () => {
            if (!mainWindow) return;
            if (mainWindow.isMinimized()) mainWindow.restore();
            mainWindow.show();
            mainWindow.focus();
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

    createWindow();
    createTray();

    app.on("activate", () => {
        if (BrowserWindow.getAllWindows().length === 0) createWindow();
    });
});

app.on("before-quit", () => { isQuitting = true; });
app.on("window-all-closed", () => {
    if (process.platform !== "darwin") app.quit();
});
app.on("quit", () => {
    if (tray) { try { tray.destroy(); } catch (_) {} tray = null; }
});