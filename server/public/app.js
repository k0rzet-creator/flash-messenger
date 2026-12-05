// ============================================
// КОНФИГ И ПЕРЕМЕННЫЕ
// ============================================
const STORAGE_KEY = "flash_state_v1";
const PERSONALIZATION_KEY = "flash_personalization_v1";
const DEFAULT_SERVER_URL = "https://flash-msg.site";

let state = { servers: [], active_server_id: null };
let currentServer = null, currentUser = null, currentAccount = null;
let currentChat = null, currentChannel = null, chatsCache = [];
let connectToken = null;
let onlineUsers = new Set(), readersCache = {}, replyingTo = null;
let authMode = "login";
let isMarkingAsRead = false;
let chatPollInterval = null;
let pendingFiles = [];
let registrationStep = 1;
let tempRegData = null;
let ctxTargetMsgId = null;
let ctxTargetChatId = null;
let messagesCache = [];
let isLoadingChats = false;
let searchMode = "chats";
let wsIntentionalClose = false;
let wsReconnectTimer = null;
let wsPingInterval = null;
let searchTimeout = null;
let typingTimers = {};
let currentInviteCode = null;
let serviceRegistration = null;

let recaptchaSiteKey = null;
let recaptchaEnabled = false;

let personalization = { accent: "#ff2d6f", wallpaper: "default", customWallpaper: "", theme: "dark" };

const ACCENT_PRESETS = [
    { name: "Flash", value: "#ff2d6f" }, { name: "Океан", value: "#0ea5e9" },
    { name: "Изумруд", value: "#10b981" }, { name: "Аметист", value: "#8b5cf6" },
    { name: "Закат", value: "#f97316" }, { name: "Золото", value: "#eab308" },
    { name: "Малина", value: "#e11d48" }, { name: "Лаванда", value: "#a78bfa" }
];

const WALLPAPER_PRESETS = [
    { id: "default", label: "По умолчанию", value: "transparent" },
    { id: "light", label: "Светлый", value: "#f5f5f7" },
    { id: "dark", label: "Тёмный", value: "#0a0a10" },
    { id: "night", label: "Ночной", value: "#10121a" },
    { id: "plum", label: "Сливовый", value: "#1a1020" },
    { id: "ocean", label: "Океан", value: "#0b1a22" },
    { id: "forest", label: "Лес", value: "#0f1a12" },
    { id: "wine", label: "Вино", value: "#1f0f14" },
    { id: "graphite", label: "Графит", value: "#151515" }
];

const $ = (id) => document.getElementById(id);

function escapeHtml(s) {
    return String(s == null ? "" : s)
        .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}
function openModal(id) { $(id)?.classList.remove("hidden"); }
function closeModal(id) { $(id)?.classList.add("hidden"); }
function saveState() { try { localStorage.setItem(STORAGE_KEY, JSON.stringify(state)); } catch (e) {} }

function getSelfOrigin() {
    try { const o = window.location.origin; return (!o || o === "null" || !/^https?:\/\//i.test(o)) ? null : o.replace(/\/$/, ""); } catch (e) { return null; }
}
function normalizeServerAddr(addr) {
    if (!addr) return "";
    let a = String(addr).trim().replace(/\/+$/, "");
    if (!/^https?:\/\//i.test(a)) a = "https://" + a;
    try {
        const u = new URL(a);
        const isDefaultPort = (u.protocol === "http:" && (u.port === "" || u.port === "80")) || (u.protocol === "https:" && (u.port === "" || u.port === "443"));
        return u.protocol + "//" + u.hostname.toLowerCase() + (isDefaultPort ? "" : (u.port ? ":" + u.port : "")) + u.pathname.replace(/\/+$/, "");
    } catch (e) { return a.toLowerCase(); }
}
function isDefaultOrigin(origin) {
    if (!origin) return false;
    try { const o = new URL(origin), d = new URL(DEFAULT_SERVER_URL); return o.protocol === d.protocol && o.hostname === d.hostname && (o.port || "") === (d.port || ""); } catch (e) { return false; }
}
function loadState() {
    try { const raw = localStorage.getItem(STORAGE_KEY); if (raw) { state = JSON.parse(raw); if (!Array.isArray(state.servers)) state.servers = []; } else state = { servers: [], active_server_id: null }; } catch (e) { state = { servers: [], active_server_id: null }; }
    const selfOrigin = getSelfOrigin(); const defaultAddr = normalizeServerAddr(DEFAULT_SERVER_URL);
    let defaultServer = state.servers.find(s => normalizeServerAddr(s.address) === defaultAddr);
    if (!defaultServer) { defaultServer = { id: crypto.randomUUID(), address: DEFAULT_SERVER_URL, password: "", account: null, auto_login: true }; state.servers.unshift(defaultServer); }
    if (selfOrigin && !isDefaultOrigin(selfOrigin)) {
        const normSelf = normalizeServerAddr(selfOrigin);
        let own = state.servers.find(s => normalizeServerAddr(s.address) === normSelf);
        if (!own) { own = { id: crypto.randomUUID(), address: selfOrigin, password: "", account: null, auto_login: true }; state.servers.unshift(own); }
        state.active_server_id = own.id;
    } else if (!state.active_server_id || !state.servers.some(s => s.id === state.active_server_id)) { state.active_server_id = defaultServer.id; }
    saveState();
}
function getActiveServer() { return state.servers.find((s) => s.id === state.active_server_id) || null; }

// ПЕРСОНАЛИЗАЦИЯ
function loadPersonalization() {
    try { const raw = localStorage.getItem(PERSONALIZATION_KEY); if (raw) { const p = JSON.parse(raw); if (p && typeof p === "object") { personalization.accent = p.accent || "#ff2d6f"; personalization.wallpaper = p.wallpaper || "default"; personalization.customWallpaper = p.customWallpaper || ""; personalization.theme = p.theme || "dark"; } } } catch (e) {}
    applyPersonalization();
}
function savePersonalization() { try { localStorage.setItem(PERSONALIZATION_KEY, JSON.stringify(personalization)); } catch (e) {} }
function hexToRgba(hex, alpha) { const h = hex.replace("#", ""); if (!/^[0-9a-f]{6}$/i.test(h)) return `rgba(255, 45, 111, ${alpha})`; return `rgba(${parseInt(h.substring(0, 2), 16)}, ${parseInt(h.substring(2, 4), 16)}, ${parseInt(h.substring(4, 6), 16)}, ${alpha})`; }
function lightenHex(hex, percent) { const h = hex.replace("#", ""); if (!/^[0-9a-f]{6}$/i.test(h)) return hex; let r = parseInt(h.substring(0, 2), 16), g = parseInt(h.substring(2, 4), 16), b = parseInt(h.substring(4, 6), 16); r = Math.min(255, Math.round(r + (255 - r) * percent)); g = Math.min(255, Math.round(g + (255 - g) * percent)); b = Math.min(255, Math.round(b + (255 - b) * percent)); return "#" + [r, g, b].map(x => x.toString(16).padStart(2, "0")).join(""); }

function applyPersonalization() {
    const accent = personalization.accent || "#ff2d6f";
    document.documentElement.style.setProperty("--accent", accent);
    document.documentElement.style.setProperty("--accent-h", lightenHex(accent, 0.15));
    document.documentElement.style.setProperty("--accent-soft", hexToRgba(accent, 0.2));
    
    // Синхронизация переключателя тем
    document.querySelectorAll(".theme-toggle-btn").forEach(b => b.classList.toggle("active", b.dataset.theme === personalization.theme));

    if (personalization.theme === "light") document.body.classList.add("light-theme"); else document.body.classList.remove("light-theme");

    let wallpaperValue = "transparent";
    if (personalization.wallpaper === "custom" && personalization.customWallpaper) wallpaperValue = personalization.customWallpaper;
    else { const preset = WALLPAPER_PRESETS.find(w => w.id === personalization.wallpaper); if (preset) wallpaperValue = preset.value; }
    document.documentElement.style.setProperty("--chat-wallpaper", wallpaperValue);
}

function renderPersonalizationPickers() {
    // Кастомные акценты
    for (const containerId of ["theme-swatches", "theme-swatches-desktop"]) {
        const el = $(containerId); if (!el) continue; el.innerHTML = "";
        for (const preset of ACCENT_PRESETS) {
            const sw = document.createElement("div"); sw.className = "theme-swatch" + (personalization.accent === preset.value ? " active" : "");
            sw.style.background = preset.value; sw.title = preset.name;
            sw.onclick = () => { personalization.accent = preset.value; savePersonalization(); applyPersonalization(); renderPersonalizationPickers(); };
            el.appendChild(sw);
        }
    }
    // Обои
    for (const containerId of ["wallpaper-grid", "wallpaper-grid-desktop"]) {
        const el = $(containerId); if (!el) continue; el.innerHTML = "";
        for (const preset of WALLPAPER_PRESETS) {
            const item = document.createElement("div"); item.className = "wallpaper-item" + (personalization.wallpaper === preset.id ? " active" : "");
            item.style.background = preset.id === "default" ? "repeating-linear-gradient(45deg, #0a0a10 0, #0a0a10 4px, #151520 4px, #151520 8px)" : preset.value;
            item.innerHTML = `<span class="wallpaper-item-label">${preset.label}</span>`;
            item.onclick = () => { personalization.wallpaper = preset.id; personalization.customWallpaper = ""; savePersonalization(); applyPersonalization(); renderPersonalizationPickers(); };
            el.appendChild(item);
        }
        if (personalization.wallpaper === "custom" && personalization.customWallpaper) {
            const item = document.createElement("div"); item.className = "wallpaper-item active"; item.style.background = personalization.customWallpaper;
            item.innerHTML = `<span class="wallpaper-item-label">Свой</span>`;
            item.onclick = () => { personalization.wallpaper = "custom"; savePersonalization(); applyPersonalization(); renderPersonalizationPickers(); };
            el.appendChild(item);
        }
    }
}

// ШИФРОВАНИЕ
const chatKeyCache = new Map();
function clearChatKeyCache() { chatKeyCache.clear(); }
async function importChatKey(base64Key) { const raw = Uint8Array.from(atob(base64Key), c => c.charCodeAt(0)); if (raw.length !== 32) throw new Error("bad_chat_key_length"); return await crypto.subtle.importKey("raw", raw, { name: "AES-GCM" }, false, ["encrypt", "decrypt"]); }
async function getChatKey(chatId) { if (chatKeyCache.has(chatId)) return chatKeyCache.get(chatId); const data = await apiRequest(`/api/chats/${chatId}/key`); if (!data.chat_key) throw new Error("no_chat_key"); const key = await importChatKey(data.chat_key); chatKeyCache.set(chatId, key); return key; }
async function encryptTextFor(chatId, text) { const key = await getChatKey(chatId); const iv = crypto.getRandomValues(new Uint8Array(12)); const cipher = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, key, new TextEncoder().encode(text)); return { ciphertext: btoa(String.fromCharCode(...new Uint8Array(cipher))), iv: btoa(String.fromCharCode(...new Uint8Array(iv))) }; }
async function decryptTextFor(chatId, ciphertextB64, ivB64) { try { const key = await getChatKey(chatId); const cipher = Uint8Array.from(atob(ciphertextB64), c => c.charCodeAt(0)); const iv = Uint8Array.from(atob(ivB64), c => c.charCodeAt(0)); const plain = await crypto.subtle.decrypt({ name: "AES-GCM", iv }, key, cipher); return new TextDecoder().decode(plain); } catch (e) { return "[не удалось расшифровать]"; } }
async function hashFile(file) { try { const arrayBuffer = await file.arrayBuffer(); const hashBuffer = await crypto.subtle.digest('SHA-256', arrayBuffer); return Array.from(new Uint8Array(hashBuffer)).map(b => b.toString(16).padStart(2, '0')).join(''); } catch (e) { return "fakehash_" + file.name + "_" + file.size; } }

// ФАЙЛЫ
const fileBlobCache = new Map();
async function fetchFileBlob(fileId) {
    if (fileBlobCache.has(fileId)) return fileBlobCache.get(fileId);
    const res = await fetch(currentServer.address.replace(/\/$/, "") + "/api/files/" + encodeURIComponent(fileId), { headers: { "Authorization": "Bearer " + currentAccount.token } });
    if (!res.ok) throw new Error("file_fetch_failed_" + res.status);
    const blob = await res.blob();
    const url = URL.createObjectURL(blob);
    fileBlobCache.set(fileId, url);
    return url;
}

// АВАТАРКА
function setPreviewAvatar(previewEl, file, fallbackLetter) {
    if (!previewEl) return;
    if (file) {
        const reader = new FileReader();
        reader.onload = (e) => { previewEl.innerHTML = `<img src="${e.target.result}" style="width:100%;height:100%;object-fit:cover;border-radius:50%;display:block;">`; };
        reader.readAsDataURL(file);
    } else {
        previewEl.textContent = fallbackLetter || "?";
    }
}
async function uploadAvatarFile(file) { if (!file || !currentAccount?.token || !currentServer) return null; const formData = new FormData(); formData.append("avatar", file); const res = await fetch(currentServer.address.replace(/\/$/, "") + "/api/profile/avatar", { method: "POST", headers: { "Authorization": "Bearer " + currentAccount.token }, body: formData }); const data = await res.json().catch(() => ({})); if (!res.ok) throw new Error(data.error || "avatar_upload_failed"); return data.avatar_url || null; }

// API
async function checkServerInfo(server) {
    const controller = new AbortController(); const t = setTimeout(() => controller.abort(), 5000);
    try { const res = await fetch(server.address.replace(/\/$/, "") + "/api/server-info?_=" + Date.now(), { cache: "no-store", signal: controller.signal }); clearTimeout(t); if (!res.ok) return { status: "offline" }; const data = await res.json(); return { status: data && typeof data.name === "string" ? "online" : "wrong", info: data }; } catch (e) { clearTimeout(t); return { status: "offline" }; }
}
async function connectToServer(server) {
    const info = await checkServerInfo(server); if (info.status !== "online") return info;
    if (info.info.password_required) {
        try { const res = await fetch(server.address.replace(/\/$/, "") + "/api/connect?_=" + Date.now(), { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ password: server.password || "" }) }); if (!res.ok) return { status: "offline" }; const data = await res.json(); return { status: "online", info: info.info, connect_token: data.connect_token }; } catch (e) { return { status: "offline" }; }
    }
    return { status: "online", info: info.info, connect_token: null };
}
async function apiRequest(path, options = {}) {
    if (!currentServer) throw new Error("no_server");
    if (path.includes("/api/login") || path.includes("/api/register")) connectToken = null;
    if (path.includes("/api/register") || path.includes("/api/login")) { const conn = await connectToServer(currentServer); if (conn.status === "online") connectToken = conn.connect_token; }
    const url = currentServer.address.replace(/\/$/, "") + path + (path.includes("?") ? "&" : "?") + "_=" + Date.now();
    const headers = { "Content-Type": "application/json", ...(options.headers || {}) };
    if (currentAccount?.token) headers["Authorization"] = "Bearer " + currentAccount.token;
    if (connectToken) headers["X-Connect-Token"] = connectToken;
    const res = await fetch(url, { ...options, headers, cache: "no-store" });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(data.error || `http_${res.status}`);
    return data;
}

function sendTyping(chatId) {
    try { if (currentChannel && currentChannel.readyState === 1) currentChannel.send(JSON.stringify({ type: "typing", chat_id: chatId })); } catch (e) {}
}
function renderTyping(chatId, username) {
    if (chatId !== currentChat?.id) return;
    const el = $("typing-indicator"); if (!el) return;
    el.textContent = "@" + username + " печатает…"; el.classList.remove("hidden");
    clearTimeout(typingTimers[chatId]);
    typingTimers[chatId] = setTimeout(() => el.classList.add("hidden"), 2500);
}
function showToast(text) {
    let el = $("toast");
    if (!el) { el = document.createElement("div"); el.id = "toast"; el.className = "toast"; document.body.appendChild(el); }
    el.textContent = text; el.classList.add("show");
    clearTimeout(showToast._t); showToast._t = setTimeout(() => el.classList.remove("show"), 2600);
}
async function handleInviteParam() {
    const params = new URLSearchParams(location.search);
    const code = params.get("invite") || (location.pathname.startsWith("/join/") ? location.pathname.split("/").pop() : null);
    if (!code) return;
    currentInviteCode = code;
    try {
        const info = await apiRequest("/api/chats/invite-info?code=" + encodeURIComponent(code), { method: "GET" });
        $("invite-chat-name").textContent = info.name || "Flash";
        $("invite-chat-desc").textContent = info.bio || "Приглашение в чат";
        if (info.avatar_url) $("invite-chat-avatar").innerHTML = '<img src="' + escapeHtml(info.avatar_url) + '" style="width:100%;height:100%;object-fit:cover;border-radius:50%;">';
        showScreen("invite-screen");
    } catch (e) { showToast("Приглашение не найдено"); }
}
async function joinInvite() {
    if (!currentInviteCode) return;
    try {
        const data = await apiRequest("/api/chats/join", { method: "POST", body: JSON.stringify({ invite_code: currentInviteCode }) });
        await loadChats(); await openChat(chatsCache.find(c => c.id === data.chat_id) || { id: data.chat_id });
        history.replaceState({}, "", "/web.html?chat=" + encodeURIComponent(data.chat_id));
        showScreen("app-screen");
    } catch (e) { showToast(translateError(e.message)); }
}
let createChatAvatarFile = null;
function openCreateChatModal(type) {
    $("create-chat-title").textContent = type === "channel" ? "Создать канал" : "Создать группу";
    $("create-chat-modal").dataset.type = type;
    $("create-chat-name").value = ""; $("create-chat-bio").value = ""; $("create-chat-username").value = "";
    $("create-chat-status").textContent = ""; $("create-chat-avatar").textContent = "+";
    openModal("create-chat-modal");
}
async function submitCreateChat() {
    const type = $("create-chat-modal")?.dataset.type || "group";
    const name = $("create-chat-name").value.trim(), bio = $("create-chat-bio").value.trim(), username = $("create-chat-username").value.trim();
    const status = $("create-chat-status");
    if (!name) { status.textContent = "Введи название"; return; }
    try {
        status.textContent = "Создаём…";
        const data = await apiRequest("/api/chats/create", { method: "POST", body: JSON.stringify({ name, type, bio, username }) });
        if (createChatAvatarFile) {
            const fd = new FormData(); fd.append("avatar", createChatAvatarFile);
            await fetch(currentServer.address.replace(/\/$/, "") + "/api/chats/" + encodeURIComponent(data.chat_id) + "/avatar", { method: "POST", headers: { "Authorization": "Bearer " + currentAccount.token }, body: fd });
        }
        closeModal("create-chat-modal"); createChatAvatarFile = null; status.textContent = "";
        await loadChats(); await openChat(chatsCache.find(c => c.id === data.chat_id) || { id: data.chat_id });
        showToast("Чат создан");
    } catch (e) { status.textContent = translateError(e.message); }
}
async function copyInviteLink() {
    if (!currentChat?.id) return;
    try {
        const data = await apiRequest("/api/chats/" + encodeURIComponent(currentChat.id) + "/invite/regenerate", { method: "POST", body: "{}" });
        await navigator.clipboard.writeText(location.origin + "/join/" + data.invite_code);
        showToast("Ссылка-приглашение скопирована");
    } catch (e) { showToast(translateError(e.message)); }
}
function showBrowserNotification(title, body, chatId) {
    try { if (Notification.permission === "granted") new Notification(title, { body, tag: "flash-" + chatId, icon: "/android-chrome-192x192.png", data: { chat_id: chatId } }); } catch (e) {}
}
function urlBase64ToUint8Array(base64String) {
    const padding = "=".repeat((4 - base64String.length % 4) % 4);
    const base64 = (base64String + padding).replace(/-/g, "+").replace(/_/g, "/");
    return Uint8Array.from(atob(base64), c => c.charCodeAt(0));
}
async function registerPush() {
    if (!("serviceWorker" in navigator) || !("PushManager" in window) || !currentAccount) return;
    try {
        serviceRegistration = await navigator.serviceWorker.register("/sw.js", { scope: "/" });
        if (Notification.permission === "default") await Notification.requestPermission();
        if (Notification.permission !== "granted") return;
        const keyData = await apiRequest("/api/push/vapid-key", { method: "GET" }).catch(() => null);
        if (!keyData?.public_key) return;
        const sub = await serviceRegistration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: urlBase64ToUint8Array(keyData.public_key) });
        await apiRequest("/api/push/subscribe", { method: "POST", body: JSON.stringify({ subscription: sub.toJSON() }) });
    } catch (e) { console.warn("push registration skipped", e); }
}

// КАПЧА
async function loadRecaptchaConfig() {
    if (!currentServer) return;
    try { const info = await checkServerInfo(currentServer); if (info.status === "online" && info.info.captcha_enabled && info.info.captcha_site_key) { recaptchaEnabled = true; recaptchaSiteKey = info.info.captcha_site_key; if (!document.getElementById("recaptcha-script")) { const script = document.createElement("script"); script.id = "recaptcha-script"; script.src = `https://www.google.com/recaptcha/api.js?render=${recaptchaSiteKey}`; script.async = true; script.defer = true; document.head.appendChild(script); } } else { recaptchaEnabled = false; recaptchaSiteKey = null; } } catch (e) { recaptchaEnabled = false; recaptchaSiteKey = null; }
}
async function getRecaptchaToken(action) {
    if (!recaptchaEnabled || !recaptchaSiteKey) return "";
    return new Promise((resolve) => { if (typeof grecaptcha === "undefined") return resolve(""); grecaptcha.ready(() => { grecaptcha.execute(recaptchaSiteKey, { action }).then(token => resolve(token)).catch(() => resolve("")); }); });
}

// ОШИБКИ НА РУССКОМ
function translateError(code) {
    const msgs = {
        "username_too_short": "Ник слишком короткий (минимум 3 символа, только буквы и цифры)",
        "username_taken": "Этот ник уже занят",
        "password_too_short": "Пароль слишком короткий (минимум 6 символов)",
        "invalid_credentials": "Неверный логин или пароль",
        "missing_fields": "Заполни все поля",
        "user_banned": "Ты забанен на этом сервере",
        "captcha_failed": "Проверка капчи не пройдена",
        "rate_limited": "Слишком много попыток, подожди",
        "registration_closed": "Регистрация закрыта на этом сервере"
    };
    return msgs[code] || code;
}

// АВТОРИЗАЦИЯ
async function updateAuthServerInfo() { 
    if (!currentServer) return; const nameEl = $("auth-server-name"), addrEl = $("auth-server-addr"), dotEl = $("auth-server-dot"); if (!nameEl) return; 
    addrEl.textContent = currentServer.address; 
    const status = await checkServerInfo(currentServer); 
    dotEl.className = "server-dot " + status.status; 
    nameEl.textContent = status.info?.name || "Сервер недоступен"; 
    await loadRecaptchaConfig(); 
}
function setAuthMode(mode) {
    authMode = mode; registrationStep = 1;
    if (!$("auth-slider")) return;
    $("auth-slider").classList.toggle("right", mode === "register");
    $("tab-login").classList.toggle("active", mode === "login");
    $("tab-register").classList.toggle("active", mode === "register");
    $("field-username").classList.toggle("hidden", mode === "login");
    $("field-login").classList.toggle("hidden", mode === "register");
    $("auth-submit").textContent = mode === "login" ? "Войти" : "Далее";
    $("auth-status").textContent = "";
    $("field-password").classList.remove("hidden");
}

async function doAuth() {
    const status = $("auth-status"), submit = $("auth-submit");
    if (authMode === "register" && registrationStep === 1) {
        const username = $("auth-username").value.trim().toLowerCase();
        const password = $("auth-password").value;
        const clean = username.replace(/[^a-z0-9_]/g, "");
        if (!username || !password) { status.textContent = "Заполни все поля"; return; }
        if (clean.length < 3) { status.textContent = "Ник минимум 3 символа (только латиница, цифры, _)"; return; }
        if (password.length < 6) { status.textContent = "Пароль минимум 6 символов"; return; }
        
        tempRegData = { username: clean, password }; registrationStep = 2;
        
        $("auth-screen").classList.remove("active");
        $("reg-step-2-screen").classList.add("active");
        
        setPreviewAvatar($("reg-avatar-preview"), null, clean[0].toUpperCase());
        $("reg-display-name").value = clean;
        $("reg-bio").value = "";
        $("reg-step-2-status").textContent = "";
        return;
    }

    submit.disabled = true; status.textContent = "Подключение...";
    const conn = await connectToServer(currentServer);
    if (conn.status !== "online") { status.textContent = "Сервер недоступен"; submit.disabled = false; return; }
    connectToken = conn.connect_token;
    try {
        let recaptchaToken = "";
        if (authMode === "login") {
            recaptchaToken = await getRecaptchaToken("login");
            const username = $("login-username").value.trim().toLowerCase(), password = $("auth-password").value;
            if (!username || !password) { status.textContent = "Заполни все поля"; submit.disabled = false; return; }
            const data = await apiRequest("/api/login", { method: "POST", body: JSON.stringify({ username, password, recaptcha_token: recaptchaToken }) });
            currentAccount = { token: data.token, user: data.user };
            currentUser = data.user;
        } else {
            recaptchaToken = await getRecaptchaToken("register");
            const displayName = $("reg-display-name").value.trim() || tempRegData.username;
            const bio = $("reg-bio").value.trim();
            const data = await apiRequest("/api/register", { method: "POST", body: JSON.stringify({ username: tempRegData.username, password: tempRegData.password, display_name: displayName, bio, recaptcha_token: recaptchaToken }) });
            currentAccount = { token: data.token, user: data.user };
            currentUser = data.user;
            const avatarInput = $("reg-avatar-input");
            if (avatarInput && avatarInput.files[0]) { try { const avatarUrl = await uploadAvatarFile(avatarInput.files[0]); if (avatarUrl) { currentUser.avatar_url = avatarUrl; currentAccount.user.avatar_url = avatarUrl; } } catch (err) {} }
        }
        const autoLogin = $("auto-login-checkbox") ? $("auto-login-checkbox").checked : true;
        currentServer.auto_login = autoLogin;
        currentServer.account = autoLogin ? currentAccount : null;
        saveState();
        status.textContent = "";
        await showApp();
    } catch (e) {
        status.textContent = translateError(e.message); submit.disabled = false;
        if (registrationStep === 2) $("reg-step-2-status").textContent = translateError(e.message);
    }
}

async function finishRegistration() {
    const status = $("reg-step-2-status"); status.textContent = "Регистрация...";
    const displayName = $("reg-display-name").value.trim() || tempRegData.username;
    const bio = $("reg-bio").value.trim();
    const conn = await connectToServer(currentServer);
    if (conn.status !== "online") { status.textContent = "Сервер недоступен"; return; }
    connectToken = conn.connect_token;
    try {
        const recaptchaToken = await getRecaptchaToken("register");
        const data = await apiRequest("/api/register", { method: "POST", body: JSON.stringify({ username: tempRegData.username, password: tempRegData.password, display_name: displayName, bio, recaptcha_token: recaptchaToken }) });
        currentAccount = { token: data.token, user: data.user };
        currentUser = data.user;
        const avatarInput = $("reg-avatar-input");
        if (avatarInput && avatarInput.files[0]) { try { const avatarUrl = await uploadAvatarFile(avatarInput.files[0]); if (avatarUrl) { currentUser.avatar_url = avatarUrl; currentAccount.user.avatar_url = avatarUrl; } } catch (err) {} }
        currentServer.auto_login = true; currentServer.account = currentAccount; saveState();
        $("reg-step-2-screen").classList.remove("active");
        await showApp();
    } catch (e) { status.textContent = translateError(e.message); }
}

async function showAuth() {
    document.body.classList.remove("app-active", "chat-open");
    $("app-screen").classList.remove("active");
    $("reg-step-2-screen").classList.remove("active");
    $("auth-screen").classList.add("active");
    $("auth-submit").disabled = false;
    updateAuthServerInfo();
    setAuthMode("login");
    stopChatPolling();
    closeMobileSettings();
}
async function showApp() {
    document.body.classList.add("app-active");
    $("auth-screen").classList.remove("active");
    $("reg-step-2-screen").classList.remove("active");
    $("app-screen").classList.add("active");
    if (currentUser) $("logout-name").textContent = "@" + currentUser.username;
    subscribeWebSocket();
    await loadChats();
    startChatPolling();
    if (window.innerWidth <= 768) $("mobile-nav")?.classList.remove("hidden");
}

// СПИСОК СЕРВЕРОВ
function renderServersList() {
    const containers = ["servers-list-modal", "servers-list-settings", "auth-servers-list", "mobile-servers-list"];
    for (const id of containers) {
        const el = $(id); if (!el) continue; el.innerHTML = "";
        state.servers.forEach(server => {
            const isActive = server.id === state.active_server_id;
            const item = document.createElement("div");
            item.className = "server-item" + (isActive ? " active" : "");
            item.innerHTML = `
                <div class="server-item-info">
                    <div class="server-item-name">${escapeHtml(server.address.replace(/^https?:\/\//, ""))}</div>
                    <div class="server-item-addr">${escapeHtml(server.address)}</div>
                    <div class="server-item-status ${isActive ? 'online' : ''}">${isActive ? 'Подключено' : 'Нажмите, чтобы сменить'}</div>
                </div>
                ${!isActive ? '<button class="server-item-menu">⋯</button>' : ''}
            `;
            item.onclick = async (e) => {
                if (e.target.closest('.server-item-menu')) return;
                if (isActive) return;
                state.active_server_id = server.id; saveState(); currentServer = server;
                renderServersList(); updateAuthServerInfo();
                closeModal('auth-servers-modal');
                if (currentUser) { closeModal('settings-modal'); showApp(); }
            };
            el.appendChild(item);
        });
    }
}

// ПОИСК
async function performSearch() {
    const q = $("search-input").value.trim(); const list = $("chat-list"); list.innerHTML = "";
    if (!q) { loadChats(); return; }
    list.innerHTML = "<div style='color:var(--gray); text-align:center; margin-top:20px;'>Ищем...</div>";
    try {
        const results = await apiRequest(`/api/search?q=${encodeURIComponent(q)}&type=${searchMode}`); list.innerHTML = "";
        if (results.length === 0) { list.innerHTML = "<div style='color:var(--gray); text-align:center; margin-top:20px;'>Ничего не найдено</div>"; return; }
        if (searchMode === 'users') {
            for (const u of results) {
                const el = document.createElement("div"); el.className = "chat-item";
                el.innerHTML = `${getAvatarHtml(u)}<div class="chat-item-info"><div class="chat-item-name">${escapeHtml(u.display_name || u.username)}</div><div class="chat-item-preview">@${escapeHtml(u.username)}</div></div>`;
                el.onclick = async () => { const res = await apiRequest("/api/chats/direct", { method: "POST", body: JSON.stringify({ other_user_id: u.id }) }); await loadChats(); $("search-input").value = ""; $("search-panel").classList.add("hidden"); const chat = chatsCache.find(c => c.id === res.chat_id); if (chat) openChat(chat); };
                list.appendChild(el);
            }
        } else {
            for (const c of results) {
                const isGroup = c.type === 'group', isChannel = c.type === 'channel'; const name = c.name || (c.other_user?.display_name) || "Чат"; const sub = isGroup ? "Группа" : isChannel ? "Канал" : "@" + (c.other_user?.username || "");
                const el = document.createElement("div"); el.className = "chat-item";
                el.innerHTML = `${getAvatarHtml(isGroup || isChannel ? {avatar_url: c.avatar_url, display_name: name} : c.other_user)}<div class="chat-item-info"><div class="chat-item-name">${escapeHtml(name)}</div><div class="chat-item-preview">${escapeHtml(sub)}</div></div>`;
                el.onclick = async () => {
                    if (searchMode === 'chats') { const chat = chatsCache.find(x => x.id === c.id); if (chat) openChat(chat); $("search-input").value = ""; $("search-panel").classList.add("hidden"); }
                    else { if (!confirm(`Вступить в ${isGroup ? 'группу' : 'канал'} "${name}"?`)) return; const res = await apiRequest("/api/chats/join", { method: "POST", body: JSON.stringify({ username: c.username }) }); await loadChats(); $("search-input").value = ""; $("search-panel").classList.add("hidden"); const chat = chatsCache.find(x => x.id === res.chat_id); if (chat) openChat(chat); }
                };
                list.appendChild(el);
            }
        }
    } catch (e) { list.innerHTML = "<div style='color:var(--red); text-align:center; margin-top:20px;'>Ошибка поиска</div>"; }
}

// ЧАТЫ
function getAvatarHtml(user, sizeClass = "") {
    if (user && user.avatar_url) { const src = escapeHtml(currentServer.address.replace(/\/$/, "") + user.avatar_url); return `<img src="${src}" class="avatar ${sizeClass}" style="object-fit: cover;">`; }
    const letter = (user?.display_name || user?.username || user?.name || "?")[0].toUpperCase(); return `<div class="avatar ${sizeClass}">${escapeHtml(letter)}</div>`;
}
async function loadChats() {
    if (isLoadingChats) return; isLoadingChats = true; const list = $("chat-list"); list.innerHTML = ""; if (!currentUser) { isLoadingChats = false; return; }
    try {
        const chats = await apiRequest("/api/chats"); chatsCache = chats;
        for (const chat of chats) {
            const isDM = chat.type === 'direct'; const name = isDM ? (chat.other_user?.display_name || chat.other_user?.username || "Чат") : (chat.name || (chat.type === 'group' ? "Группа" : "Канал")); const isOnline = isDM && chat.other_user && onlineUsers.has(chat.other_user.id);
            let avatarHtml = isDM ? getAvatarHtml(chat.other_user) : getAvatarHtml({avatar_url: chat.avatar_url, name: name});
            if (isOnline) avatarHtml = `<div style="position:relative;">${avatarHtml}<div style="position:absolute;bottom:0;right:0;width:12px;height:12px;background:var(--green);border:2px solid var(--bg-soft);border-radius:50%;"></div></div>`;
            const badge = chat.other_user?.badge ? `<span style="font-size:9px; background:var(--accent); padding:2px 6px; border-radius:10px; margin-left: 5px; color: #fff; white-space: nowrap;">${escapeHtml(chat.other_user.badge)}</span>` : '';
            const statusHtml = isDM ? `<div class="chat-item-preview" style="color: ${isOnline ? 'var(--green)' : 'var(--gray)'}">${isOnline ? 'онлайн' : 'не в сети'}</div>` : `<div class="chat-item-preview">${chat.type === 'group' ? 'Группа' : 'Канал'}</div>`;
            const el = document.createElement("div"); el.className = "chat-item" + (currentChat?.id === chat.id ? " active" : "");
            el.innerHTML = `${avatarHtml}<div class="chat-item-info"><div class="chat-item-name" style="display:flex;justify-content:space-between;align-items:center;"><div style="display:flex;align-items:center;overflow:hidden;white-space:nowrap;">${escapeHtml(name)} ${badge}</div>${chat.unread > 0 ? `<span style="background:var(--accent);color:#fff;font-size:10px;padding:2px 6px;border-radius:10px;">${chat.unread}</span>` : ''}</div>${statusHtml}</div>`;
            el.onclick = () => openChat(chat);
            el.oncontextmenu = (e) => { e.preventDefault(); ctxTargetChatId = chat.id; const menu = $("chat-context-menu"); menu.style.left = e.clientX + "px"; menu.style.top = e.clientY + "px"; menu.classList.remove("hidden"); };
            list.appendChild(el);
        }
    } catch (e) { console.error(e); }
    isLoadingChats = false;
}
async function openChat(chat) {
    currentChat = chat; pendingFiles = []; const fileInput = $("file-input"); if (fileInput) fileInput.value = "";
    $("attach-menu")?.classList.add("hidden"); $("msg-input").placeholder = "Пиши что-нибудь..."; $("pending-files-preview").classList.add("hidden"); $("pending-files-preview").innerHTML = "";
    const cachedChat = chatsCache.find(c => c.id === chat.id); if (cachedChat) cachedChat.unread = 0;

    $("app-screen").classList.add("chat-open"); document.body.classList.add("chat-open");
    $("empty-state").classList.add("hidden"); $("active-chat").classList.remove("hidden");
    const name = chat.other_user?.display_name || chat.other_user?.username || chat.name || "Чат";
    const badge = chat.other_user?.badge ? ` <span style="font-size: 11px; background: var(--accent); padding: 2px 8px; border-radius: 10px; margin-left: 8px;">${escapeHtml(chat.other_user.badge)}</span>` : '';
    $("chat-name").innerHTML = escapeHtml(name) + badge;
    $("chat-avatar-container").innerHTML = getAvatarHtml(chat.other_user, "avatar-sm");
    const isOnline = chat.other_user && onlineUsers.has(chat.other_user.id);
    const headerStatus = $("chat-header-status");
    if (headerStatus) { if (chat.other_user) { headerStatus.textContent = isOnline ? "в сети" : "не в сети"; headerStatus.style.color = isOnline ? "var(--green)" : "var(--gray)"; } else { headerStatus.textContent = chat.type === 'group' ? "Группа" : "Канал"; headerStatus.style.color = "var(--gray)"; } }

    if (chat.type !== 'direct') { try { const info = await apiRequest(`/api/chats/${chat.id}/info`); currentChat.members = info.members; currentChat.role = info.my_role; } catch (e) {} }
    
    await loadMessages(); loadChats();
    $("chat-call-actions")?.classList.toggle("hidden", !chat.other_user);
    window.flashCalls && window.flashCalls.updateButtons();
    
    $("chat-header-info").onclick = () => {
        if (chat.type === 'direct') {
            if (!currentChat.other_user) return; const u = currentChat.other_user;
            $("profile-avatar").innerHTML = getAvatarHtml(u, "").replace('class="avatar"', 'class="avatar" style="width:80px;height:80px;font-size:30px;"');
            $("profile-name").textContent = u.display_name || u.username; $("profile-username").textContent = "@" + u.username;
            $("profile-badge").innerHTML = u.badge ? `<span class="badge custom">${escapeHtml(u.badge)}</span>` : '';
            const isOnline = onlineUsers.has(u.id); $("profile-status").textContent = "Статус: " + (isOnline ? "в сети" : "не в сети"); $("profile-status").style.color = isOnline ? "var(--green)" : "var(--gray)";
            openModal("profile-modal");
        } else { openChatProfile(chat.id); }
    };
}

// ПРОФИЛЬ ГРУППЫ
async function openChatProfile(chatId) {
    try {
        const info = await apiRequest(`/api/chats/${chatId}/info`);
        currentChat.fullInfo = info;
        $("chat-profile-avatar").innerHTML = info.avatar_url ? `<img src="${escapeHtml(currentServer.address.replace(/\/$/, "") + info.avatar_url)}" style="width:100%;height:100%;object-fit:cover;">` : escapeHtml((info.name || "?")[0].toUpperCase());
        $("chat-profile-name").textContent = info.name;
        $("chat-profile-username").textContent = info.username ? `@${info.username}` : "Закрытый";
        $("chat-profile-bio").textContent = info.bio || "Нет описания";
        const isAdmin = info.my_role === 'admin';
        $("chat-profile-admin-actions").style.display = isAdmin ? "flex" : "none";
        $("chat-profile-settings-form").classList.add("hidden");

        if (isAdmin) {
            $("chat-profile-settings-btn").onclick = () => { $("chat-profile-settings-form").classList.remove("hidden"); $("edit-chat-name").value = info.name; $("edit-chat-bio").value = info.bio || ""; $("edit-chat-username").value = info.username || ""; };
            $("edit-chat-save").onclick = async () => { const name = $("edit-chat-name").value.trim(), bio = $("edit-chat-bio").value.trim(), username = $("edit-chat-username").value.trim(); try { await apiRequest(`/api/chats/${chatId}/update`, { method: "POST", body: JSON.stringify({ name, bio, username }) }); alert("Сохранено!"); closeModal("chat-profile-modal"); loadChats(); openChatProfile(chatId); } catch (e) { alert("Ошибка: " + e.message); } };
            $("chat-profile-delete-btn").onclick = async () => { if (!confirm("Удалить НАВСЕГДА? Все сообщения пропадут.")) return; try { await apiRequest(`/api/chats/${chatId}/delete`, { method: "POST" }); closeModal("chat-profile-modal"); currentChat = null; loadChats(); $("empty-state").classList.remove("hidden"); $("active-chat").classList.add("hidden"); } catch (e) { alert("Ошибка: " + e.message); } };
        }
        $("chat-profile-members-btn").onclick = () => openMembersList(info);
        $("chat-profile-invite-btn").onclick = copyInviteLink;
        $("chat-profile-copy-link-btn").onclick = copyInviteLink;
        openModal("chat-profile-modal");
    } catch (e) { alert("Ошибка загрузки профиля"); }
}
function openMembersList(info) {
    closeModal("chat-profile-modal"); const list = $("members-list"); list.innerHTML = ""; const isAdmin = info.my_role === 'admin';
    info.members.forEach(m => {
        const el = document.createElement("div"); el.className = "member-item";
        const initial = escapeHtml((m.display_name || m.username || "?")[0].toUpperCase());
        const avatar = m.avatar_url ? `<img src="${escapeHtml(currentServer.address.replace(/\/$/, "") + m.avatar_url)}" class="member-item-avatar">` : `<div class="member-item-avatar">${initial}</div>`;
        el.innerHTML = `${avatar}<div class="member-item-info"><div class="member-item-name">${escapeHtml(m.display_name || m.username)}</div><div class="member-item-role">@${escapeHtml(m.username)} ${m.role==='admin'?'(Админ)':''} ${m.is_muted?'(Мут)':''}</div></div>`;
        el.onclick = () => {
            if (!isAdmin || m.id === currentUser.id) return;
            const action = prompt("Действие: kick (удалить), mute (мут), unmute (размут), admin (дать админку)", "kick"); if (!action) return;
            let payload = { user_id: m.id };
            if (action === 'kick') payload.action = 'kick'; else if (action === 'mute') { payload.action = 'mute'; payload.mute = true; } else if (action === 'unmute') { payload.action = 'mute'; payload.mute = false; } else if (action === 'admin') { payload.action = 'promote'; payload.promote = true; }
            apiRequest(`/api/chats/${info.id}/member/manage`, { method: "POST", body: JSON.stringify(payload) }).then(() => { alert("Готово!"); closeModal("members-modal"); openChatProfile(info.id); }).catch(e => alert(e.message));
        };
        list.appendChild(el);
    });
    openModal("members-modal");
}

// СООБЩЕНИЯ
async function renderIncomingMessage(msg, text) {
    let replyTo = null;
    if (msg.reply_to) {
        const original = messagesCache.find(m => m.id === msg.reply_to);
        if (original) replyTo = original;
        else {
            const remote = await apiRequest("/api/messages/" + encodeURIComponent(msg.chat_id) + "/search?q=" + encodeURIComponent(msg.reply_to)).catch(() => []);
            if (remote[0]) replyTo = { id: remote[0].id, text: remote[0].text || "", sender_username: remote[0].sender_username || "" };
        }
    }
    renderMessage(text, false, msg.created_at, msg.id, replyTo, msg.sender_username, msg.file_id, msg.is_sticker, msg.chat_id);
}
async function loadChatInfo(chatId) {
    if (!chatId || chatId !== currentChat?.id) return;
    try {
        const info = await apiRequest(`/api/chats/${chatId}/info`);
        currentChat.members = info.members; currentChat.role = info.my_role;
        currentChat.is_pinned = info.is_pinned || currentChat.is_pinned;
        currentChat.is_blocked = info.is_blocked || currentChat.is_blocked;
    } catch (e) {}
}
function normalizeMessage(m, decryptedText, senderUsername) { return { id: m.id, text: decryptedText ?? "", sender_id: m.sender_id, sender_username: senderUsername ?? m.sender_username ?? "", file_id: m.file_id || null, reply_to: m.reply_to || null, created_at: m.created_at, is_sticker: m.is_sticker || 0 }; }
async function loadMessages() {
    const container = $("messages"); container.innerHTML = ""; if (!currentChat) return;
    try {
        const data = await apiRequest(`/api/messages/${currentChat.id}?limit=100`);
        readersCache = {}; data.readers.forEach(r => readersCache[r.user_id] = r.last_read_at);
        messagesCache = []; const decrypted = [];
        for (const m of data.messages) { const text = await decryptTextFor(currentChat.id, m.content_encrypted, m.iv); const norm = normalizeMessage(m, text, m.sender_username); messagesCache.push(norm); decrypted.push({ m, text }); }
        for (const { m, text } of decrypted) renderMessage(text, m.sender_id === currentUser.id, m.created_at, m.id, m.reply_to, m.sender_username, m.file_id, m.is_sticker);
        scrollToBottom(true);
        if (!isMarkingAsRead) { isMarkingAsRead = true; apiRequest("/api/chats/read", { method: "POST", body: JSON.stringify({ chat_id: currentChat.id }) }).finally(() => { isMarkingAsRead = false; }); }
    } catch (e) { console.error(e); }
}
function renderMessage(text, isOut, timeIso, msgId, replyTo, senderUsername, fileId, isStickerFlag) {
    const row = document.createElement("div"); row.className = `msg-row ${isOut ? "out" : "in"}`; row.dataset.msgId = msgId;
    const bubble = document.createElement("div"); bubble.className = "msg-bubble"; const isSticker = isStickerFlag == 1; if (isSticker) bubble.classList.add("sticker-bubble");
    let contentTarget = bubble;

    if (currentChat.type !== 'direct' && !isOut) {
        bubble.classList.add("with-avatar");
        const avatarWrap = document.createElement("div"); avatarWrap.className = "msg-avatar-inline";
        const cachedUser = currentChat.members?.find(m => m.username === senderUsername);
        const avUrl = cachedUser?.avatar_url ? currentServer.address.replace(/\/$/, "") + cachedUser.avatar_url : null;
        if (avUrl) avatarWrap.innerHTML = `<img src="${escapeHtml(avUrl)}">`; else avatarWrap.textContent = (senderUsername || "?")[0].toUpperCase();
        avatarWrap.onclick = async () => { try { const other = await apiRequest(`/api/users/${encodeURIComponent(senderUsername)}`); const res = await apiRequest("/api/chats/direct", { method: "POST", body: JSON.stringify({ other_user_id: other.id }) }); await loadChats(); const chat = chatsCache.find(c => c.id === res.chat_id); if (chat) openChat(chat); } catch(err) { alert("Не удалось открыть диалог"); } };
        bubble.appendChild(avatarWrap);
        const contentWrapper = document.createElement("div"); contentWrapper.className = "msg-content-wrapper";
        const authorSpan = document.createElement("div"); authorSpan.className = "msg-author"; authorSpan.textContent = senderUsername; authorSpan.onclick = avatarWrap.onclick; contentWrapper.appendChild(authorSpan);
        bubble.appendChild(contentWrapper);
        contentTarget = contentWrapper;
    }
    {
        if (replyTo) {
            const replyMsg = messagesCache.find(m => m.id === replyTo); const replyDiv = document.createElement("div"); replyDiv.className = "msg-reply";
            if (replyMsg) { const preview = replyMsg.text ? (replyMsg.text.length > 40 ? replyMsg.text.substring(0, 40) + "…" : replyMsg.text) : "Файл"; replyDiv.innerHTML = `<span class="msg-reply-author">${escapeHtml(replyMsg.sender_username || "")}</span><span class="msg-reply-text">${escapeHtml(preview)}</span>`; }
            else replyDiv.innerHTML = `<span class="msg-reply-text" style="opacity:0.6;">Сообщение удалено</span>`;
            contentTarget.appendChild(replyDiv);
        }
    }

    if (fileId && !isSticker) {
        const fileBox = document.createElement("div"); fileBox.className = "file-container"; contentTarget.appendChild(fileBox);
        fetchFileBlob(fileId).then(url => {
            const img = document.createElement("img"); img.style.cssText = "max-width: 100%; max-height: 300px; border-radius: 8px; display: block; cursor: pointer; object-fit: contain;"; img.src = url;
            img.onload = () => { fileBox.innerHTML = ""; fileBox.appendChild(img); img.onclick = (e) => { e.stopPropagation(); openMediaViewer(url, 'image', senderUsername, text, msgId); }; };
            img.onerror = () => {
                const video = document.createElement("video"); video.src = url; video.controls = true; video.style.cssText = "max-width: 100%; max-height: 300px; border-radius: 8px; display: none; outline: none;";
                video.onloadedmetadata = () => { video.style.display = "block"; fileBox.innerHTML = ""; fileBox.appendChild(video); video.onclick = (e) => { e.preventDefault(); openMediaViewer(url, 'video', senderUsername, text, msgId); }; };
                video.onerror = () => {
                    const audio = document.createElement("audio"); audio.src = url; audio.controls = true; audio.style.cssText = "width: 100%; min-width: 250px; display: none; outline: none;";
                    audio.onloadedmetadata = () => { audio.style.display = "block"; fileBox.innerHTML = ""; fileBox.appendChild(audio); };
                    audio.onerror = () => {
                        fileBox.innerHTML = ""; const docBox = document.createElement("div"); docBox.className = "file-card-inline"; docBox.style.cssText = "display: flex; align-items: center; gap: 12px; cursor: pointer; background: rgba(0,0,0,0.2); padding: 12px; border-radius: 8px; border: 1px solid rgba(255,255,255,0.1);";
                        docBox.innerHTML = `<div style="font-size: 24px;"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M14.5 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7.5L14.5 2z"/><polyline points="14 2 14 8 20 8"/></svg></div><div style="display: flex; flex-direction: column; overflow: hidden;"><div style="font-weight: bold; font-size: 13px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: var(--white);">Файл</div><div style="font-size: 11px; opacity: 0.7;">Нажми, чтобы скачать</div></div>`;
                        docBox.onclick = (e) => { e.stopPropagation(); const a = document.createElement("a"); a.href = url; a.download = "file"; a.click(); };
                        fileBox.appendChild(docBox);
                    };
                    fileBox.appendChild(audio);
                };
                fileBox.appendChild(video);
            };
            fileBox.appendChild(img);
        }).catch(() => { fileBox.innerHTML = `<div style="font-size:11px; color:var(--red);">Не удалось загрузить файл</div>`; });
    }

    if (text) {
        const textContainer = document.createElement("div"); textContainer.className = "msg-text";
        const linkRegex = /(https?:\/\/[^\s]+)/g; const parts = text.split(linkRegex);
        for (const part of parts) {
            if (!part) continue;
            if (linkRegex.test(part)) { linkRegex.lastIndex = 0; const a = document.createElement("a"); a.href = part; a.target = "_blank"; a.rel = "noopener"; a.textContent = part; textContainer.appendChild(a); }
            else { linkRegex.lastIndex = 0; textContainer.appendChild(document.createTextNode(part)); }
        }
        contentTarget.appendChild(textContainer);
    }

    if (fileId && isSticker) {
        const img = document.createElement("img"); img.className = "sticker-image"; fetchFileBlob(fileId).then(url => { img.src = url; }).catch(() => {});
        img.onclick = (e) => { e.stopPropagation(); openPackByStickerId(fileId); }; bubble.appendChild(img);
    }

    if (timeIso) {
        const timeWrap = document.createElement("div"); timeWrap.className = isSticker ? "sticker-meta" : "msg-time"; if (!isSticker) timeWrap.style.display = "inline-block";
        const time = document.createElement("span"); time.textContent = new Date(timeIso).toLocaleTimeString("ru-RU", { hour: "2-digit", minute: "2-digit" });
        if (isOut) { let isRead = false; for (const [uid, lastRead] of Object.entries(readersCache)) if (uid !== currentUser.id && lastRead > timeIso) isRead = true; const tick = document.createElement("span"); tick.textContent = isRead ? " ✓✓" : " ✓"; tick.style.cssText = isRead ? "color:var(--white); font-weight:bold;" : "opacity:0.5;"; time.appendChild(tick); }
        timeWrap.appendChild(time); contentTarget.appendChild(timeWrap);
    }

    bubble.onclick = (e) => {
        if (e.target.closest("a") || e.target.closest(".file-container") || e.target.closest(".file-card-inline") || e.target.closest("img") || e.target.closest("video") || e.target.closest("audio") || isSticker) return;
        replyingTo = { id: msgId, text: text ? text.substring(0, 40) : "", username: senderUsername };
        $("reply-preview").style.display = "flex"; $("reply-text").textContent = text ? (text.substring(0, 40) + (text.length > 40 ? "…" : "")) : "Файл";
        $("msg-input").placeholder = `Ответ ${senderUsername}...`; $("msg-input").focus();
    };

    bubble.oncontextmenu = (e) => {
        e.preventDefault(); ctxTargetMsgId = msgId; const menu = $("msg-context-menu"); menu.style.left = e.clientX + "px"; menu.style.top = e.clientY + "px"; menu.classList.remove("hidden");
        const isAuthor = senderUsername === currentUser.username; const isAdmin = currentChat.type !== 'direct' && (currentChat.role === 'admin' || currentChat.my_role === 'admin'); const isDirect = currentChat.type === 'direct';
        menu.querySelector('[data-action="edit"]').style.display = isAuthor ? "block" : "none";
        menu.querySelector('[data-action="delete"]').style.display = (isAuthor || isAdmin) ? "block" : "none";
        menu.querySelector('[data-action="pin"]').style.display = (isDirect || isAdmin) ? "block" : "none";
        const dlBtn = menu.querySelector('[data-action="download"]');
        if (fileId) { dlBtn.style.display = "block"; dlBtn.onclick = async () => { menu.classList.add("hidden"); try { const url = await fetchFileBlob(fileId); const a = document.createElement("a"); a.href = url; a.download = "file"; a.click(); } catch (err) { alert("Не удалось скачать"); } }; } else dlBtn.style.display = "none";
    };
    row.appendChild(bubble); $("messages").appendChild(row);
}
function scrollToBottom(force = false) { const msgs = $("messages"); if (!msgs) return; const isScrolledToBottom = msgs.scrollHeight - msgs.scrollTop - msgs.clientHeight < 100; if (force || isScrolledToBottom) msgs.scrollTop = msgs.scrollHeight; }

async function sendMessage() {
    if (currentChat?.id) sendTyping(currentChat.id);
    if (!currentChat) return;
    const input = $("msg-input"), text = input.value.trim();

    if (pendingFiles.length > 0) {
        const filesToSend = [...pendingFiles]; pendingFiles = []; const savedText = text;
        input.value = ""; input.placeholder = "Пиши что-нибудь..."; $("pending-files-preview").classList.add("hidden"); $("pending-files-preview").innerHTML = "";
        try {
            let sentFileIds = [];
            for (const fileToSend of filesToSend) {
                if (fileToSend.size === 0) continue;
                const hash = await hashFile(fileToSend); const check = await apiRequest("/api/upload/check", { method: "POST", body: JSON.stringify({ hash }) }); let fileId;
                if (check.exists) fileId = check.file_id;
                else { const formData = new FormData(); formData.append("file", fileToSend); formData.append("chat_id", currentChat.id); formData.append("hash", hash); const uploadRes = await fetch(currentServer.address.replace(/\/$/, "") + "/api/upload", { method: "POST", headers: { "Authorization": "Bearer " + currentAccount.token }, body: formData }); const uploadData = await uploadRes.json(); if (uploadData.error) throw new Error(uploadData.error); fileId = uploadData.file_id; }
                sentFileIds.push(fileId);
            }
            for (let i = 0; i < sentFileIds.length; i++) {
                const isLast = i === sentFileIds.length - 1; const msgText = isLast ? savedText : "";
                const enc = await encryptTextFor(currentChat.id, msgText);
                const msg = await apiRequest("/api/messages", { method: "POST", body: JSON.stringify({ chat_id: currentChat.id, content_encrypted: enc.ciphertext, iv: enc.iv, file_id: sentFileIds[i], is_sticker: 0, reply_to: replyingTo?.id || null }) });
                messagesCache.push(normalizeMessage(msg, msgText, currentUser.username)); renderMessage(msgText, true, msg.created_at, msg.id, replyingTo, currentUser.username, sentFileIds[i], 0);
            }
            scrollToBottom(true); replyingTo = null;
        } catch (e) { alert("Ошибка загрузки файлов: " + (e.message || "unknown")); pendingFiles = filesToSend; renderPendingFiles(); input.value = savedText; return; }
        return;
    }

    if (!text) return;
    input.value = ""; input.placeholder = "Пиши что-нибудь...";
    const currentReply = replyingTo; replyingTo = null; if ($("reply-preview")) $("reply-preview").style.display = "none";
    try {
        const enc = await encryptTextFor(currentChat.id, text);
        const body = { chat_id: currentChat.id, content_encrypted: enc.ciphertext, iv: enc.iv };
        if (currentReply) body.reply_to = currentReply.id;
        const msg = await apiRequest("/api/messages", { method: "POST", body: JSON.stringify(body) });
        messagesCache.push(normalizeMessage(msg, text, currentUser.username)); renderMessage(text, true, msg.created_at, msg.id, msg.reply_to, currentUser.username, null, 0); scrollToBottom(true);
    } catch (e) { input.value = text; alert("Ошибка отправки: " + (e.message || "unknown")); }
}

function renderPendingFiles() {
    const preview = $("pending-files-preview");
    if (pendingFiles.length === 0) { preview.classList.add("hidden"); preview.innerHTML = ""; return; }
    preview.classList.remove("hidden"); preview.innerHTML = "";
    pendingFiles.forEach((file, idx) => {
        const item = document.createElement("div"); item.className = "pending-file-item"; item.style.cssText = "display:inline-flex; align-items:center; gap:5px; background:rgba(255,255,255,0.1); padding:4px 8px; border-radius:8px; margin:4px; font-size:12px;";
        item.innerHTML = `<span>${escapeHtml(file.name)}</span> <button data-idx="${idx}" style="background:none;border:none;color:var(--red);cursor:pointer;font-weight:bold;font-size:14px;">×</button>`;
        item.querySelector("button").onclick = (e) => { pendingFiles.splice(parseInt(e.target.dataset.idx), 1); renderPendingFiles(); };
        preview.appendChild(item);
    });
}

// МЕДИА-ВЬЮЕР
function openMediaViewer(url, type, senderName, text, msgId) {
    const oldViewer = document.querySelector(".media-viewer-overlay"); if (oldViewer) oldViewer.remove();
    const overlay = document.createElement("div"); overlay.className = "media-viewer-overlay"; overlay.onclick = (e) => { if (e.target === overlay) { overlay.classList.remove("active"); setTimeout(() => overlay.remove(), 200); } };
    const closeBtn = document.createElement("button"); closeBtn.className = "media-close-btn"; closeBtn.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M18 6 6 18"/><path d="m6 6 12 12"/></svg>`; closeBtn.onclick = () => { overlay.classList.remove("active"); setTimeout(() => overlay.remove(), 200); };
    overlay.appendChild(closeBtn);
    const mediaEl = document.createElement(type === 'video' ? 'video' : 'img'); mediaEl.className = "media-viewer-content"; mediaEl.src = url;
    if (type === 'video') { mediaEl.controls = true; mediaEl.autoplay = true; }
    overlay.appendChild(mediaEl);
    const panel = document.createElement("div"); panel.className = "media-viewer-panel";
    const info = document.createElement("div"); info.className = "media-viewer-info"; info.innerHTML = `<div class="media-viewer-avatar">${escapeHtml((senderName || "?")[0].toUpperCase())}</div><div class="media-viewer-name">${escapeHtml(senderName || "Пользователь")}</div>`; panel.appendChild(info);
    const actions = document.createElement("div"); actions.className = "media-viewer-actions";
    
    if (msgId) {
        const gotoBtn = document.createElement("button"); gotoBtn.className = "media-action-btn"; gotoBtn.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M3 12h18"/><path d="m15 6 6 6-6 6"/></svg> Перейти к сообщению`; gotoBtn.onclick = () => { closeBtn.click(); const target = document.querySelector(`[data-msg-id="${msgId}"]`); if (target) { target.scrollIntoView({ behavior: "smooth", block: "center" }); target.classList.remove("msg-highlight"); void target.offsetWidth; target.classList.add("msg-highlight"); setTimeout(() => target.classList.remove("msg-highlight"), 1200); } }; actions.appendChild(gotoBtn);
    }

    const dlBtn = document.createElement("button"); dlBtn.className = "media-action-btn"; dlBtn.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg> Скачать`; dlBtn.onclick = () => { const a = document.createElement("a"); a.href = url; a.download = "file"; a.click(); }; actions.appendChild(dlBtn);
    panel.appendChild(actions); overlay.appendChild(panel); document.body.appendChild(overlay); requestAnimationFrame(() => overlay.classList.add("active"));
}

// СТИКЕРЫ
function toggleStickers() { const popover = $("stickers-popover"); if (popover.classList.contains("hidden")) { popover.classList.remove("hidden"); loadStickerPacks(); } else popover.classList.add("hidden"); }
async function loadStickerPacks() {
    const container = $("stickers-container"); container.innerHTML = "<div style='color:var(--gray); text-align:center; margin-top:20px;'>Загрузка...</div>";
    try {
        const packs = await apiRequest("/api/stickers/packs"); container.innerHTML = "";
        if (packs.length === 0) { container.innerHTML = "<div style='color:var(--gray); text-align:center; margin-top:20px;'>Нет стикеров. Нажми + чтобы создать пак.</div>"; return; }
        for (const pack of packs) {
            const packDiv = document.createElement("div"); packDiv.style.cssText = "margin-bottom: 20px; background: var(--bg-soft); border-radius: 12px; padding: 10px; border: 1px solid var(--border);";
            const header = document.createElement("div"); header.style.cssText = "display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px; cursor: pointer; padding: 4px; border-radius: 6px;"; header.onmouseover = () => header.style.background = "rgba(255,255,255,0.05)"; header.onmouseout = () => header.style.background = "transparent"; header.onclick = () => openPackView(pack);
            const titleWrap = document.createElement("div"); titleWrap.style.cssText = "font-weight: 800; font-size: 14px; color: var(--white); display: flex; align-items: center; gap: 8px;"; titleWrap.textContent = pack.name;
            if (!pack.is_mine) { const subBtn = document.createElement("button"); subBtn.innerHTML = "➕"; subBtn.title = "Добавить себе"; subBtn.style.cssText = "background: transparent; border: none; color: var(--accent); cursor: pointer; font-size: 16px; padding: 0;"; subBtn.onclick = async (e) => { e.stopPropagation(); try { await apiRequest("/api/stickers/packs/subscribe", { method: "POST", body: JSON.stringify({ pack_id: pack.id }) }); loadStickerPacks(); } catch (err) { alert("Ошибка"); } }; titleWrap.appendChild(subBtn); }
            header.appendChild(titleWrap);
            if (pack.is_mine) { const delBtn = document.createElement("button"); delBtn.innerHTML = "✕"; delBtn.title = "Удалить пак"; delBtn.style.cssText = "background: transparent; border: none; color: var(--red); cursor: pointer; font-size: 16px; font-weight: bold; padding: 5px;"; delBtn.onclick = async (e) => { e.stopPropagation(); if (!confirm(`Удалить пак "${pack.name}"?`)) return; try { await apiRequest("/api/stickers/packs/delete", { method: "POST", body: JSON.stringify({ pack_id: pack.id }) }); loadStickerPacks(); } catch (err) { alert("Ошибка"); } }; header.appendChild(delBtn); }
            packDiv.appendChild(header);
            const grid = document.createElement("div"); grid.className = "sticker-pack-grid";
            const previewStickers = pack.stickers.slice(0, 8);
            for (const st of previewStickers) { const imgWrap = document.createElement("div"); imgWrap.className = "sticker-item"; const img = document.createElement("img"); fetchFileBlob(st.file_id).then(url => { img.src = url; }).catch(() => {}); imgWrap.onclick = () => { $("stickers-popover").classList.add("hidden"); sendSticker(st.file_id); }; imgWrap.appendChild(img); grid.appendChild(imgWrap); }
            packDiv.appendChild(grid); container.appendChild(packDiv);
        }
    } catch (e) { console.error(e); container.innerHTML = "Ошибка загрузки."; }
}
async function openPackByStickerId(fileId) { try { const packs = await apiRequest("/api/stickers/packs"); for (const pack of packs) { if (pack.stickers.some(s => s.file_id === fileId)) { openPackView(pack); return; } } } catch (e) {} }
function openPackView(pack) {
    $("stickers-popover").classList.add("hidden");
    const modal = document.createElement("div"); modal.className = "modal"; modal.onclick = (e) => { if (e.target === modal) modal.remove(); };
    modal.innerHTML = `<div class="sticker-pack-view-modal"><div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:15px; border-bottom:1px solid var(--border); padding-bottom:10px;"><div style="font-size:18px; font-weight:900;">${escapeHtml(pack.name)}</div><button class="modal-close" style="position:static; width:32px; height:32px;">✕</button></div><div class="sticker-pack-grid" id="pack-view-grid" style="flex:1; overflow-y:auto; align-content: start; padding-right:5px; gap: 12px;"></div></div>`;
    document.body.appendChild(modal); modal.querySelector(".modal-close").onclick = () => modal.remove();
    const grid = modal.querySelector("#pack-view-grid");
    pack.stickers.forEach(st => { const imgWrap = document.createElement("div"); imgWrap.className = "sticker-item"; imgWrap.style.background = "var(--bg-soft)"; imgWrap.style.borderRadius = "8px"; const img = document.createElement("img"); fetchFileBlob(st.file_id).then(url => { img.src = url; }).catch(() => {}); imgWrap.onclick = () => { modal.remove(); sendSticker(st.file_id); }; imgWrap.appendChild(img); grid.appendChild(imgWrap); });
    if (pack.is_mine) { const addBtn = document.createElement("div"); addBtn.className = "sticker-item"; addBtn.style.border = "2px dashed var(--border)"; addBtn.innerHTML = "+"; addBtn.style.fontSize = "24px"; addBtn.style.color = "var(--gray)"; addBtn.style.display = "flex"; addBtn.style.alignItems = "center"; addBtn.style.justifyContent = "center"; addBtn.onclick = () => uploadStickerToPack(pack.id, () => { modal.remove(); loadStickerPacks(); }); grid.appendChild(addBtn); }
}
function uploadStickerToPack(packId, onSuccess) {
    const fileInput = document.createElement("input"); fileInput.type = "file"; fileInput.accept = "image/*"; fileInput.style.display = "none";
    fileInput.onchange = async (e) => {
        const file = e.target.files[0]; if (!file) return; const hash = await hashFile(file); const formData = new FormData(); formData.append("sticker", file); formData.append("pack_id", packId); formData.append("hash", hash);
        try { const res = await fetch(currentServer.address.replace(/\/$/, "") + "/api/stickers/add", { method: "POST", headers: { "Authorization": "Bearer " + currentAccount.token }, body: formData }); if (!res.ok) throw new Error("upload_failed"); if (onSuccess) onSuccess(); } catch (e) { alert("Ошибка загрузки стикера"); }
    }; fileInput.click();
}
async function sendSticker(fileId) { if (!currentChat) return; try { const enc = await encryptTextFor(currentChat.id, ""); const msg = await apiRequest("/api/messages", { method: "POST", body: JSON.stringify({ chat_id: currentChat.id, content_encrypted: enc.ciphertext, iv: enc.iv, file_id: fileId, is_sticker: 1, reply_to: replyingTo?.id || null }) }); messagesCache.push(normalizeMessage(msg, "", currentUser.username)); renderMessage("", true, msg.created_at, msg.id, replyingTo, currentUser.username, fileId, 1); scrollToBottom(true); replyingTo = null; } catch (e) { console.error(e); } }
function createStickerPack() { const name = prompt("Название пака:"); if (!name || !name.trim()) return; apiRequest("/api/stickers/packs/create", { method: "POST", body: JSON.stringify({ name: name.trim() }) }).then(() => loadStickerPacks()).catch(e => alert("Ошибка: " + e.message)); }

// WEBSOCKET
function closeWebSocketIntentionally() { wsIntentionalClose = true; if (wsReconnectTimer) { clearTimeout(wsReconnectTimer); wsReconnectTimer = null; } if (wsPingInterval) { clearInterval(wsPingInterval); wsPingInterval = null; } if (currentChannel) { try { currentChannel.onclose = null; currentChannel.onopen = null; currentChannel.onmessage = null; currentChannel.close(); } catch (e) {} currentChannel = null; } }
function subscribeWebSocket() {
    if (currentChannel) { try { currentChannel.onclose = null; currentChannel.onopen = null; currentChannel.onmessage = null; currentChannel.close(); } catch (e) {} currentChannel = null; }
    if (!currentServer || !currentAccount) return;
    wsIntentionalClose = false;
    const wsUrl = currentServer.address.replace(/^http/, "ws").replace(/\/$/, "") + "/ws?token=" + encodeURIComponent(currentAccount.token);
    try {
        currentChannel = new WebSocket(wsUrl);
        currentChannel.onopen = () => { if (window.flashCalls?.onSocketOpen) window.flashCalls.onSocketOpen(); if (wsPingInterval) clearInterval(wsPingInterval); wsPingInterval = setInterval(() => { try { if (currentChannel?.readyState === 1) currentChannel.send(JSON.stringify({ type: "ping" })); } catch (e) {} }, 30000); };
        currentChannel.onmessage = async (e) => {
            let data; try { data = JSON.parse(e.data); } catch (err) { return; }
            if (typeof data.type === "string" && data.type.startsWith("call_")) { window.flashCalls?.handleSignal(data); return; }
            if (data.type === "pong") return;
            if (data.type === "typing") {
                if (data.user_id !== currentUser?.id && data.chat_id === currentChat?.id) renderTyping(data.chat_id, data.username || "кто-то");
                return;
            }
            if (data.type === "message") {
                await loadChats();
                if (data.message?.chat_id === currentChat?.id && data.message.sender_id !== currentUser?.id) {
                    if (messagesCache.some(m => m.id === data.message.id)) return;
                    const decrypted = await decryptTextFor(currentChat.id, data.message.content_encrypted, data.message.iv);
                    const senderName = currentChat.type === 'direct' ? (currentChat.other_user?.username || "User") : (data.message.sender_username || "User");
                    const msg = normalizeMessage(data.message, decrypted, senderName);
                    messagesCache.push(msg);
                    await renderIncomingMessage(msg, decrypted);
                    scrollToBottom(false);
                    if (!isMarkingAsRead) { isMarkingAsRead = true; apiRequest("/api/chats/read", { method: "POST", body: JSON.stringify({ chat_id: currentChat.id }) }).finally(() => { isMarkingAsRead = false; }); }
                    if (document.hidden || !document.hasFocus()) showBrowserNotification("Flash", decrypted || "Новое сообщение", currentChat.id);
                } else if (data.message) {
                    try { const text = await decryptTextFor(data.message.chat_id, data.message.content_encrypted, data.message.iv); showBrowserNotification("Flash", text || "Новое сообщение", data.message.chat_id); } catch (err) {}
                }
                return;
            }
            if (data.type === "message_deleted") { messagesCache = messagesCache.filter(m => m.id !== data.msg_id); document.querySelector(`[data-msg-id="${data.msg_id}"]`)?.remove(); }
            if (data.type === "message_edited") {
                const cached = messagesCache.find(x => x.id === data.msg_id);
                if (cached) {
                    const newText = await decryptTextFor(cached.chat_id, data.content_encrypted, data.iv);
                    const el = document.querySelector(`[data-msg-id="${data.msg_id}"] .msg-text`); if (el) el.textContent = newText;
                    cached.text = newText;
                }
            }
            if (data.type === "chat_updated" || data.type === "member_updated") { if (data.chat_id === currentChat?.id) await loadChatInfo(currentChat.id); await loadChats(); }
            if (data.type === "chat_deleted") { if (currentChat?.id === data.chat_id) { currentChat = null; $("empty-state").classList.remove("hidden"); $("active-chat").classList.add("hidden"); } loadChats(); }
            if (data.type === "broadcast") showToast(data.text || "Системное сообщение");
            if (data.type === "read") { if (data.chat_id === currentChat?.id) { readersCache[data.user_id] = Date.now(); updateReadMarks(); } }
            if (data.type === "presence") {
                if (data.status === "online") onlineUsers.add(data.user_id); else onlineUsers.delete(data.user_id);
                if (currentChat?.other_user?.id === data.user_id) { const isOnline = data.status === "online"; const headerStatus = $("chat-header-status"); if (headerStatus) { headerStatus.textContent = isOnline ? "в сети" : "не в сети"; headerStatus.style.color = isOnline ? "var(--green)" : "var(--gray)"; } }
                loadChats();
            }
        };
        currentChannel.onclose = () => {
            if (wsPingInterval) { clearInterval(wsPingInterval); wsPingInterval = null; }
            if (wsIntentionalClose) { wsIntentionalClose = false; return; }
            if (window.flashCalls?.onSocketClosed) window.flashCalls.onSocketClosed();
            if (wsReconnectTimer) clearTimeout(wsReconnectTimer);
            wsReconnectTimer = setTimeout(() => { wsReconnectTimer = null; if (currentAccount) subscribeWebSocket(); }, 2000);
        };
        currentChannel.onerror = () => {};
    } catch (e) { console.error("ws subscribe error", e); }
}

// ПРОФИЛЬ
async function saveProfile() {
    const username = $("settings-username").value.trim().toLowerCase(); const displayName = $("settings-display-name").value.trim(); const bio = $("settings-bio").value.trim(); const status = $("settings-profile-status");
    if (!username) { status.textContent = "Ник не может быть пустым"; return; }
    const clean = username.replace(/[^a-z0-9_]/g, "");
    if (clean.length < 3) { status.textContent = "Ник минимум 3 символа"; return; }
    status.textContent = "Сохранение...";
    try {
        const result = await apiRequest("/api/profile", { method: "POST", body: JSON.stringify({ username: clean, display_name: displayName, bio }) });
        currentUser = result.user; if (currentServer && currentServer.auto_login !== false) { currentAccount.user = result.user; currentServer.account = currentAccount; saveState(); }
        status.style.color = "var(--green)"; status.textContent = "Сохранено"; setTimeout(() => { status.textContent = ""; status.style.color = ""; }, 2000); loadChats();
    } catch (e) { status.style.color = "var(--accent)"; status.textContent = translateError(e.message); }
}

// ПОЛЛИНГ
function startChatPolling() { if (chatPollInterval) clearInterval(chatPollInterval); chatPollInterval = setInterval(async () => { if (!currentUser || !currentServer || document.hidden) return; try { const chats = await apiRequest("/api/chats"); if (chats.length !== chatsCache.length || chats.some(c => chatsCache.find(cc => cc.id === c.id && cc.unread !== c.unread))) { chatsCache = chats; await loadChats(); } } catch (e) {} }, 4000); }
function stopChatPolling() { if (chatPollInterval) { clearInterval(chatPollInterval); chatPollInterval = null; } }

// МОБИЛЬНЫЕ НАСТРОЙКИ
function loadMobileSettings() {
    if (!currentUser) return;
    $("mobile-settings-name").textContent = currentUser.display_name || currentUser.username;
    $("mobile-settings-username").textContent = "@" + currentUser.username;
    $("mobile-input-username").value = currentUser.username || ""; $("mobile-input-display").value = currentUser.display_name || ""; $("mobile-input-bio").value = currentUser.bio || "";
    const avatarEl = $("mobile-settings-avatar");
    if (currentUser.avatar_url) { const src = escapeHtml(currentServer.address.replace(/\/$/, "") + currentUser.avatar_url); avatarEl.innerHTML = `<img src="${src}" style="width:100%;height:100%;object-fit:cover;border-radius:50%;">`; } else avatarEl.textContent = (currentUser.display_name || currentUser.username || "?")[0].toUpperCase();
}
function showMobileSubScreen(id) { hideMobileSubScreens(); const el = $(id); if (el) { el.classList.remove("closing"); el.classList.add("active"); } }
function hideMobileSubScreens() { document.querySelectorAll(".mobile-sub-screen").forEach(el => { if (el.classList.contains("active")) { el.classList.remove("active"); el.classList.add("closing"); setTimeout(() => el.classList.remove("closing"), 250); } }); }
function closeMobileSettings() { const settingsScreen = $("mobile-settings-screen"); if (settingsScreen && settingsScreen.classList.contains("active")) { settingsScreen.classList.remove("active"); settingsScreen.classList.add("closing"); setTimeout(() => settingsScreen.classList.remove("closing"), 250); } hideMobileSubScreens(); }

function switchSettingsSection(name) {
    document.querySelectorAll(".settings-nav[data-section]").forEach(b => b.classList.toggle("active", b.dataset.section === name));
    document.querySelectorAll(".settings-section").forEach(s => s.classList.toggle("active", s.dataset.section === name));
    if (name === "servers") renderServersList();
    if (name === "personalization") renderPersonalizationPickers();
}

async function handleLogout() {
    if (!confirm("Выйти из аккаунта? История чатов и автовход будут стерты, настройки сохранятся.")) return;
    try { await apiRequest("/api/logout", { method: "POST", body: "{}" }); } catch (e) {}
    try { if (serviceRegistration) { const sub = await serviceRegistration.pushManager.getSubscription(); if (sub) { await apiRequest("/api/push/unsubscribe", { method: "POST", body: JSON.stringify({ endpoint: sub.endpoint }) }); await sub.unsubscribe(); } } } catch (e) {}
    currentChat = null;
    clearChatKeyCache();
    currentAccount = null;
    currentUser = null;
    
    // Очищаем состояние серверов/автовхода, но НЕ трогаем PERSONALIZATION_KEY
    localStorage.removeItem(STORAGE_KEY);
    state = { servers: [], active_server_id: null };
    loadState();
    currentServer = getActiveServer();
    
    closeWebSocketIntentionally();
    stopChatPolling();
    showAuth();
}

// ПРОЧИЕ ОБРАБОТЧИКИ
function bindEvents() {
    // Переключатель тем
    document.querySelectorAll(".theme-toggle-btn").forEach(btn => {
        btn.addEventListener("click", () => {
            personalization.theme = btn.dataset.theme;
            savePersonalization();
            applyPersonalization();
        });
    });

    // Закрытие профиля и клик по аватарке
    $("profile-close")?.addEventListener("click", () => closeModal("profile-modal"));
    $("profile-avatar")?.addEventListener("click", () => {
        const img = $("profile-avatar").querySelector("img");
        if (img && img.src) {
            openMediaViewer(img.src, 'image', $("profile-name").textContent, "", null);
        }
    });

    // Кнопки выхода
    $("logout-btn")?.addEventListener("click", handleLogout);
    $("mobile-btn-logout")?.addEventListener("click", handleLogout);
    $("settings-logout-btn")?.addEventListener("click", handleLogout);

    $("search-input")?.addEventListener("input", (e) => { clearTimeout(searchTimeout); const panel = $("search-panel"); if (e.target.value.trim().length > 0) panel.classList.remove("hidden"); else panel.classList.add("hidden"); searchTimeout = setTimeout(() => { performSearch(); }, 300); });
    document.querySelectorAll(".search-tab").forEach(btn => { btn.addEventListener("click", () => { document.querySelectorAll(".search-tab").forEach(b => b.classList.remove("active")); btn.classList.add("active"); searchMode = btn.dataset.search; performSearch(); }); });
    
    $("create-chat-btn")?.addEventListener("click", () => openModal("create-choice-modal"));
    $("create-chat-submit")?.addEventListener("click", submitCreateChat);
    $("create-chat-avatar")?.addEventListener("click", () => $("create-chat-avatar-input")?.click());
    $("create-chat-avatar-input")?.addEventListener("change", (e) => { const f = e.target.files?.[0]; if (f) { createChatAvatarFile = f; setPreviewAvatar($("create-chat-avatar"), f, "+"); } });
    $("hint-switch")?.addEventListener("click", (e) => { e.preventDefault(); setAuthMode("register"); });
    $("add-server-btn-settings")?.addEventListener("click", () => openModal("add-server-modal"));
    $("mobile-add-server-btn")?.addEventListener("click", () => openModal("add-server-modal"));
    $("btn-reset-all")?.addEventListener("click", resetAllData);
    $("btn-reset-all-desktop")?.addEventListener("click", resetAllData);
    $("delete-account-btn")?.addEventListener("click", deleteOwnAccount);
    $("join-invite-btn")?.addEventListener("click", joinInvite);
    $("settings-btn")?.addEventListener("click", () => { if (window.innerWidth <= 768) $("nav-settings")?.click(); else { switchSettingsSection("profile"); openModal("settings-modal"); } });
    $("settings-close")?.addEventListener("click", () => closeModal("settings-modal"));
    document.querySelectorAll(".settings-nav[data-section]").forEach((btn) => btn.addEventListener("click", () => switchSettingsSection(btn.dataset.section)));
    $("settings-profile-save")?.addEventListener("click", saveProfile);
    
    $("tab-login")?.addEventListener("click", () => setAuthMode("login")); 
    $("tab-register")?.addEventListener("click", () => setAuthMode("register")); 
    $("auth-submit")?.addEventListener("click", doAuth);
    $("send-btn")?.addEventListener("click", sendMessage); 
    $("msg-input")?.addEventListener("keydown", (e) => { if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); sendMessage(); } });
    
    $("back-btn")?.addEventListener("click", () => { $("app-screen").classList.remove("chat-open"); document.body.classList.remove("chat-open"); });
    $("attach-btn")?.addEventListener("click", (e) => { e.stopPropagation(); $("attach-menu")?.classList.toggle("hidden"); });
    
    $("attach-file-btn")?.addEventListener("click", () => { $("attach-menu")?.classList.add("hidden"); const inp = $("file-input"); inp.accept = ""; inp.click(); });
    $("attach-gallery-btn")?.addEventListener("click", () => { $("attach-menu")?.classList.add("hidden"); const inp = $("file-input"); inp.accept = "image/*,video/*"; inp.click(); inp.addEventListener("change", () => { inp.accept = ""; }, { once: true }); });
    $("attach-camera-btn")?.addEventListener("click", () => { $("attach-menu")?.classList.add("hidden"); $("camera-input").click(); });
    
    $("file-input")?.addEventListener("change", (e) => { const files = e.target.files; if (!files.length) return; for (let i = 0; i < files.length; i++) pendingFiles.push(files[i]); renderPendingFiles(); $("msg-input").placeholder = `Файлов выбрано: ${pendingFiles.length} (нажми Enter)`; $("attach-menu")?.classList.add("hidden"); e.target.value = ""; });
    $("camera-input")?.addEventListener("change", (e) => { const file = e.target.files[0]; if (!file) return; pendingFiles.push(file); renderPendingFiles(); $("msg-input").placeholder = `Файл: ${file.name} (нажми Enter)`; $("attach-menu")?.classList.add("hidden"); e.target.value = ""; });

    // ВСТАВКА ИЗ БУФЕРА (CTRL+V)
    $("msg-input")?.addEventListener("paste", (e) => {
        const items = e.clipboardData?.items;
        if (!items) return;
        for (const item of items) {
            if (item.type.indexOf("image") === 0) {
                const file = item.getAsFile();
                if (file) { pendingFiles.push(file); renderPendingFiles(); $("msg-input").placeholder = `Файлов выбрано: ${pendingFiles.length} (нажми Enter)`; }
            }
        }
    });

    $("cancel-reply")?.addEventListener("click", () => { replyingTo = null; $("reply-preview").style.display = "none"; $("msg-input").placeholder = "Пиши что-нибудь..."; });

    $("sticker-toggle-btn")?.addEventListener("click", toggleStickers);
    $("stickers-close-btn")?.addEventListener("click", () => $("stickers-popover").classList.add("hidden"));
    $("btn-create-pack")?.addEventListener("click", createStickerPack);

    document.querySelectorAll("#msg-context-menu .ctx-item").forEach(btn => {
        btn.addEventListener("click", async () => {
            const action = btn.dataset.action; const msgId = ctxTargetMsgId; $("msg-context-menu").classList.add("hidden");
            if (!msgId) return;
            if (action === "reply") { const cached = messagesCache.find(m => m.id === msgId); if (cached) { replyingTo = { id: msgId, text: (cached.text || "").substring(0, 40), username: cached.sender_username }; $("reply-preview").style.display = "flex"; $("reply-text").textContent = cached.text ? (cached.text.substring(0, 40) + (cached.text.length > 40 ? "…" : "")) : "Файл"; $("msg-input").placeholder = `Ответ ${cached.sender_username}...`; $("msg-input").focus(); } }
            else if (action === "edit") { const cached = messagesCache.find(m => m.id === msgId); const newText = prompt("Новый текст:", cached?.text || ""); if (newText === null || !newText.trim()) return; try { const enc = await encryptTextFor(currentChat.id, newText); await apiRequest("/api/messages/edit", { method: "POST", body: JSON.stringify({ msg_id: msgId, content_encrypted: enc.ciphertext, iv: enc.iv }) }); } catch (e) { alert("Ошибка: " + e.message); } }
            else if (action === "delete") { if (!confirm("Удалить сообщение?")) return; try { await apiRequest("/api/messages/delete", { method: "POST", body: JSON.stringify({ msg_id: msgId }) }); } catch (e) { alert("Ошибка: " + e.message); } }
            else if (action === "pin") { try { await apiRequest("/api/messages/pin", { method: "POST", body: JSON.stringify({ msg_id: msgId }) }); showToast("Сообщение закреплено"); } catch (e) { showToast(translateError(e.message)); } }
            else if (action === "report") { const reason = prompt("Причина жалобы:"); if (!reason) return; try { await apiRequest("/api/messages/report", { method: "POST", body: JSON.stringify({ msg_id: msgId, reason }) }); showToast("Жалоба отправлена"); } catch (e) { showToast(translateError(e.message)); } }
        });
    });

    document.querySelectorAll("#chat-context-menu .ctx-item").forEach(btn => {
        btn.addEventListener("click", async () => {
            const action = btn.dataset.action; const chatId = ctxTargetChatId; $("chat-context-menu").classList.add("hidden");
            if (!chatId) return;
            if (action === "pin_chat") { const chat = chatsCache.find(c => c.id === chatId); const newPin = !(chat?.is_pinned); try { await apiRequest("/api/chats/pin", { method: "POST", body: JSON.stringify({ chat_id: chatId, pin: newPin }) }); loadChats(); } catch (e) { alert("Ошибка"); } }
            else if (action === "block_chat") { try { await apiRequest("/api/chats/block", { method: "POST", body: JSON.stringify({ chat_id: chatId, block: true }) }); loadChats(); } catch (e) { alert("Ошибка"); } }
            else if (action === "report_chat") { const reason = prompt("Причина жалобы:"); if (!reason) return; try { await apiRequest("/api/chats/report", { method: "POST", body: JSON.stringify({ chat_id: chatId, reason }) }); showToast("Жалоба отправлена"); } catch (e) { showToast(translateError(e.message)); } }
            else if (action === "delete_chat") { if (!confirm("Удалить чат навсегда?")) return; try { await apiRequest(`/api/chats/${chatId}/delete`, { method: "POST" }); if (currentChat?.id === chatId) { currentChat = null; $("empty-state").classList.remove("hidden"); $("active-chat").classList.add("hidden"); } loadChats(); } catch (e) { alert("Ошибка: " + e.message); } }
        });
    });

    document.addEventListener("click", (e) => {
        if (!e.target.closest("#msg-context-menu") && !e.target.closest(".msg-bubble")) $("msg-context-menu")?.classList.add("hidden");
        if (!e.target.closest("#attach-menu") && !e.target.closest("#attach-btn")) $("attach-menu")?.classList.add("hidden");
        if (!e.target.closest("#chat-context-menu") && !e.target.closest(".chat-item")) $("chat-context-menu")?.classList.add("hidden");
    });
    $("messages")?.addEventListener("scroll", () => { $("msg-context-menu")?.classList.add("hidden"); });

    // СЕРВЕРЫ
    $("auth-server-info")?.addEventListener("click", () => { renderServersList(); openModal("auth-servers-modal"); });
    $("auth-add-server-btn")?.addEventListener("click", () => { closeModal("auth-servers-modal"); openModal("add-server-modal"); });
    $("add-server-submit")?.addEventListener("click", async () => {
        const addr = $("add-server-address").value.trim(); const pass = $("add-server-password").value; const status = $("add-server-status");
        if (!addr) { status.textContent = "Введи адрес"; return; }
        const norm = normalizeServerAddr(addr);
        if (state.servers.some(s => normalizeServerAddr(s.address) === norm)) { status.textContent = "Такой сервер уже есть"; return; }
        const server = { id: crypto.randomUUID(), address: norm, password: pass, account: null, auto_login: true };
        const info = await checkServerInfo(server);
        if (info.status !== "online") { status.textContent = "Сервер недоступен"; return; }
        if (info.info.password_required && pass) { const conn = await connectToServer(server); if (conn.status !== "online") { status.textContent = "Неверный пароль сервера"; return; } }
        state.servers.push(server); saveState(); status.textContent = "Добавлено!";
        setTimeout(() => { closeModal("add-server-modal"); renderServersList(); $("add-server-address").value = ""; $("add-server-password").value = ""; status.textContent = ""; }, 1000);
    });

    // ПЕРСОНАЛИЗАЦИЯ
    const applyCustomWallpaper = (inputId) => {
        const file = $(inputId)?.files[0]; if (!file) return;
        const reader = new FileReader(); reader.onload = (e) => { personalization.wallpaper = "custom"; personalization.customWallpaper = `url(${e.target.result})`; savePersonalization(); applyPersonalization(); renderPersonalizationPickers(); }; reader.readAsDataURL(file);
    };
    $("wallpaper-upload-input-desktop")?.addEventListener("change", () => applyCustomWallpaper("wallpaper-upload-input-desktop"));
    $("wallpaper-upload-input")?.addEventListener("change", () => applyCustomWallpaper("wallpaper-upload-input"));
    $("personalization-reset")?.addEventListener("click", resetPersonalization);
    $("personalization-reset-desktop")?.addEventListener("click", resetPersonalization);

    // МОБИЛЬНЫЕ
    $("nav-chats")?.addEventListener("click", () => { $("nav-chats").classList.add("active"); $("nav-settings").classList.remove("active"); closeMobileSettings(); $("app-screen").classList.add("active"); });
    $("nav-settings")?.addEventListener("click", () => { $("nav-settings").classList.add("active"); $("nav-chats").classList.remove("active"); loadMobileSettings(); $("mobile-settings-screen").classList.add("active"); });
    document.querySelectorAll(".mobile-section-btn").forEach(btn => { btn.addEventListener("click", () => { const sec = btn.dataset.mobileSection; if (sec === "personalization") { renderPersonalizationPickers(); showMobileSubScreen("mobile-personalization-screen"); } else if (sec === "servers") { renderServersList(); showMobileSubScreen("mobile-servers-screen"); } else if (sec === "about") { showMobileSubScreen("mobile-about-screen"); } }); });
    document.querySelectorAll(".mobile-sub-back").forEach(btn => btn.addEventListener("click", () => hideMobileSubScreens()));
    $("mobile-settings-save")?.addEventListener("click", async () => {
        const username = $("mobile-input-username").value.trim().toLowerCase(); const displayName = $("mobile-input-display").value.trim(); const bio = $("mobile-input-bio").value.trim();
        if (!username) return alert("Ник не может быть пустым");
        const clean = username.replace(/[^a-z0-9_]/g, ""); if (clean.length < 3) return alert("Ник минимум 3 символа");
        try { const result = await apiRequest("/api/profile", { method: "POST", body: JSON.stringify({ username: clean, display_name: displayName, bio }) }); currentUser = result.user; if (currentServer && currentServer.auto_login !== false) { currentAccount.user = result.user; currentServer.account = currentAccount; saveState(); } loadMobileSettings(); alert("Сохранено"); } catch (e) { alert(translateError(e.message)); }
    });
    $("mobile-avatar-input")?.addEventListener("change", async (e) => { const file = e.target.files[0]; if (!file) return; try { const url = await uploadAvatarFile(file); if (url) { currentUser.avatar_url = url; if (currentServer && currentServer.auto_login !== false) { currentAccount.user.avatar_url = url; currentServer.account = currentAccount; saveState(); } loadMobileSettings(); } } catch (err) { alert("Ошибка загрузки аватарки"); } });

    // РЕГИСТРАЦИЯ
    $("reg-avatar-input")?.addEventListener("change", (e) => { const file = e.target.files[0]; setPreviewAvatar($("reg-avatar-preview"), file, tempRegData?.username[0].toUpperCase()); });
    $("reg-finish-btn")?.addEventListener("click", finishRegistration);
    $("reg-back-btn")?.addEventListener("click", () => { 
        $("reg-step-2-screen").classList.remove("active"); 
        $("auth-screen").classList.add("active"); 
        registrationStep = 1; 
        $("auth-submit").textContent = "Далее"; 
    });

    // ЗАКРЫТИЕ ПО ФОНУ
    document.querySelectorAll(".modal").forEach(modal => { modal.addEventListener("click", (e) => { if (e.target === modal) modal.classList.add("hidden"); }); });
}

function resetAllData() {
    if (!confirm("Сбросить все серверы и настройки?")) return;
    try { localStorage.removeItem(STORAGE_KEY); localStorage.removeItem(PERSONALIZATION_KEY); } catch (e) {}
    location.reload();
}
async function deleteOwnAccount() {
    if (!confirm("Удалить аккаунт и все сообщения? Это нельзя отменить.")) return;
    try {
        await apiRequest("/api/account", { method: "DELETE" });
        showToast("Аккаунт удалён");
        setTimeout(() => location.reload(), 800);
    } catch (e) { showToast(translateError(e.message)); }
}

function resetPersonalization() { personalization = { accent: "#ff2d6f", wallpaper: "default", customWallpaper: "", theme: "dark" }; savePersonalization(); applyPersonalization(); renderPersonalizationPickers(); }

// ИНИЦИАЛИЗАЦИЯ
async function init() {
    loadState(); loadPersonalization(); renderPersonalizationPickers();
    await registerPush();
    currentServer = getActiveServer();
    if (!currentServer) { showAuth(); return; }
    if (currentServer.account?.token && currentServer.auto_login !== false) {
        currentAccount = currentServer.account; currentUser = currentServer.account.user;
        try { const me = await apiRequest("/api/me"); currentUser = me; currentAccount.user = me; currentServer.account = currentAccount; saveState(); await showApp(); }
        catch (e) { currentAccount = null; currentUser = null; currentServer.account = null; saveState(); showAuth(); }
    } else { showAuth(); }
    bindEvents(); renderServersList(); await handleInviteParam();
}
document.addEventListener("DOMContentLoaded", init);
