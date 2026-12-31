import { create } from "zustand";
import type {
    Account,
    CallState,
    Chat,
    ChatInfo,
    DecryptedMessage,
    InviteInfo,
    Personalization,
    ReadMark,
    ServerConfig,
    StickerPack,
    Toast,
    User,
    WsStatus,
} from "./types";
import { normalizeServerAddress } from "./lib/api";
import { materialYouScheme } from "./lib/materialYou";

const STORAGE_KEY = "flash_web_v2";
const LEGACY_KEY = "flash_state_v1";
const PERSONALIZATION_KEY = "flash_web_personalization_v2";
const LEGACY_PERSONALIZATION_KEY = "flash_personalization_v1";
const DEFAULT_SERVER_URL = "https://flash-msg.site";

interface PersistedState {
    servers: ServerConfig[];
    activeServerId: string | null;
}

interface Store {
    ready: boolean;
    authorized: boolean;
    sessionNotice: string | null;

    servers: ServerConfig[];
    activeServerId: string | null;
    account: Account | null;
    user: User | null;

    personalization: Personalization;
    wsStatus: WsStatus;

    chats: Chat[];
    chatsLoading: boolean;
    activeChatId: string | null;
    chatInfo: ChatInfo | null;
    messages: DecryptedMessage[];
    messagesLoading: boolean;
    hasMore: boolean;
    readers: ReadMark[];
    online: Record<string, true>;
    typing: Record<string, string>;
    stickerPacks: StickerPack[];
    invite: InviteInfo | null;
    pendingInvite: string | null;

    call: CallState;
    toasts: Toast[];

    setReady: (v: boolean) => void;
    setAuthorized: (v: boolean) => void;
    setSessionNotice: (text: string | null) => void;
    setServers: (servers: ServerConfig[]) => void;
    setActiveServer: (id: string) => void;
    setSession: (account: Account | null, user: User | null) => void;
    setUser: (user: User) => void;
    updatePersonalization: (patch: Partial<Personalization>) => void;
    setWsStatus: (s: WsStatus) => void;

    setChats: (chats: Chat[]) => void;
    setChatsLoading: (v: boolean) => void;
    setActiveChatId: (id: string | null) => void;
    setChatInfo: (info: ChatInfo | null) => void;
    setMessages: (msgs: DecryptedMessage[]) => void;
    appendMessages: (msgs: DecryptedMessage[]) => void;
    patchMessage: (id: string, patch: Partial<DecryptedMessage>) => void;
    removeMessage: (id: string) => void;
    setMessagesLoading: (v: boolean) => void;
    setHasMore: (v: boolean) => void;
    setReaders: (r: ReadMark[]) => void;
    setOnline: (id: string, online: boolean) => void;
    setOnlineSnapshot: (ids: string[]) => void;
    setTyping: (chatId: string, username: string | null) => void;
    setStickerPacks: (p: StickerPack[]) => void;
    setInvite: (i: InviteInfo | null) => void;
    setPendingInvite: (code: string | null) => void;

    setCall: (patch: Partial<CallState>) => void;
    resetCall: () => void;

    toast: (text: string, kind?: Toast["kind"]) => void;
    dismissToast: (id: number) => void;
}

const DEFAULT_PERSONALIZATION: Personalization = {
    accent: "#ff2d6f",
    wallpaper: "default",
    customWallpaper: "",
    theme: "dark",
    radius: 16,
    onlineLabel: "",
    awayLabel: "",
    language: "ru",
    snow: true,
};

// CSS variables that are overridden by the Material You tonal scheme.
const M3_VARS = [
    "bg",
    "surface",
    "surface-high",
    "surface-higher",
    "surface-hover",
    "text",
    "text-secondary",
    "text-muted",
    "accent",
    "accent-hover",
    "accent-soft",
    "accent-contrast",
    "border",
    "border-strong",
    "shadow",
    "shadow-soft",
];

const EMPTY_CALL: CallState = {
    phase: "idle",
    callId: null,
    peer: null,
    isVideo: false,
    isCaller: false,
    muted: false,
    cameraOff: false,
    minimized: false,
    startedAt: 0,
};

function readJSON<T>(key: string): T | null {
    try {
        const raw = localStorage.getItem(key);
        return raw ? (JSON.parse(raw) as T) : null;
    } catch {
        return null;
    }
}

function selfOrigin(): string | null {
    try {
        const o = window.location.origin;
        if (!o || o === "null" || !/^https?:\/\//i.test(o)) return null;
        return o.replace(/\/$/, "");
    } catch {
        return null;
    }
}

function isDefaultOrigin(origin: string) {
    try {
        const o = new URL(origin);
        const d = new URL(DEFAULT_SERVER_URL);
        return o.protocol === d.protocol && o.hostname === d.hostname && (o.port || "") === (d.port || "");
    } catch {
        return false;
    }
}

function newId() {
    return crypto.randomUUID();
}

function loadPersisted(): PersistedState {
    const modern = readJSON<PersistedState>(STORAGE_KEY);
    if (modern && Array.isArray(modern.servers)) {
        return { servers: modern.servers, activeServerId: modern.activeServerId ?? null };
    }

    // migrate the legacy client state, so users keep their accounts and servers
    const legacy = readJSON<{
        servers?: Array<{
            id: string;
            address: string;
            password?: string;
            account?: Account | null;
            auto_login?: boolean;
        }>;
        active_server_id?: string | null;
    }>(LEGACY_KEY);
    if (legacy && Array.isArray(legacy.servers)) {
        return {
            servers: legacy.servers.map((s) => ({
                id: s.id || newId(),
                address: normalizeServerAddress(s.address),
                password: s.password || "",
                autoLogin: s.auto_login !== false,
                account: s.account || null,
            })),
            activeServerId: legacy.active_server_id ?? null,
        };
    }
    return { servers: [], activeServerId: null };
}

function loadPersonalization(): Personalization {
    const modern = readJSON<Partial<Personalization>>(PERSONALIZATION_KEY);
    const legacy = readJSON<Partial<Personalization>>(LEGACY_PERSONALIZATION_KEY);
    const p = modern || legacy;
    if (!p) return { ...DEFAULT_PERSONALIZATION };
    return {
        accent: /^#[0-9a-f]{6}$/i.test(p.accent || "") ? (p.accent as string).toLowerCase() : DEFAULT_PERSONALIZATION.accent,
        wallpaper: p.wallpaper === "accent" || p.wallpaper === "custom" ? p.wallpaper : "default",
        customWallpaper: p.customWallpaper || "",
        theme: p.theme === "light" || p.theme === "material_you" ? p.theme : "dark",
        radius: typeof p.radius === "number" && Number.isFinite(p.radius) ? Math.min(28, Math.max(0, p.radius)) : 16,
        onlineLabel: typeof p.onlineLabel === "string" ? p.onlineLabel.slice(0, 40) : "",
        awayLabel: typeof p.awayLabel === "string" ? p.awayLabel.slice(0, 40) : "",
        language: p.language === "en" ? "en" : "ru",
        snow: p.snow !== false,
    };
}

function initialServers(): PersistedState {
    const persisted = loadPersisted();
    const servers = [...persisted.servers];
    const defaultAddr = normalizeServerAddress(DEFAULT_SERVER_URL);
    let defaultServer = servers.find((s) => normalizeServerAddress(s.address) === defaultAddr);
    if (!defaultServer) {
        defaultServer = {
            id: newId(),
            address: DEFAULT_SERVER_URL,
            password: "",
            autoLogin: true,
            account: null,
        };
        servers.unshift(defaultServer);
    }

    const origin = selfOrigin();
    let own: ServerConfig | undefined;
    if (origin && !isDefaultOrigin(origin)) {
        const norm = normalizeServerAddress(origin);
        own = servers.find((s) => normalizeServerAddress(s.address) === norm);
        if (!own) {
            own = { id: newId(), address: origin, password: "", autoLogin: true, account: null };
            servers.unshift(own);
        }
    }

    const activeId =
        own?.id ??
        (persisted.activeServerId && servers.some((s) => s.id === persisted.activeServerId)
            ? persisted.activeServerId
            : defaultServer.id);

    return { servers, activeServerId: activeId };
}

function persist(state: Pick<Store, "servers" | "activeServerId">) {
    try {
        localStorage.setItem(
            STORAGE_KEY,
            JSON.stringify({ servers: state.servers, activeServerId: state.activeServerId })
        );
    } catch {
        /* ignore quota errors */
    }
}

function persistPersonalization(p: Personalization) {
    try {
        localStorage.setItem(PERSONALIZATION_KEY, JSON.stringify(p));
    } catch {
        /* ignore quota errors */
    }
}

function hexToRgba(hex: string, alpha: number) {
    const h = hex.replace("#", "");
    if (!/^[0-9a-f]{6}$/i.test(h)) return `rgba(255, 45, 111, ${alpha})`;
    return `rgba(${parseInt(h.slice(0, 2), 16)}, ${parseInt(h.slice(2, 4), 16)}, ${parseInt(h.slice(4, 6), 16)}, ${alpha})`;
}

function mixHex(hex: string, base: string, baseWeight: number) {
    const a = hex.replace("#", "");
    const b = base.replace("#", "");
    if (!/^[0-9a-f]{6}$/i.test(a) || !/^[0-9a-f]{6}$/i.test(b)) return base;
    const w = Math.min(1, Math.max(0, baseWeight));
    const channel = (i: number) => {
        const av = parseInt(a.slice(i, i + 2), 16);
        const bv = parseInt(b.slice(i, i + 2), 16);
        return Math.round(av * (1 - w) + bv * w)
            .toString(16)
            .padStart(2, "0");
    };
    return `#${channel(0)}${channel(2)}${channel(4)}`;
}

function lighten(hex: string, amount: number) {
    const h = hex.replace("#", "");
    if (!/^[0-9a-f]{6}$/i.test(h)) return hex;
    const r = Math.min(255, Math.round(parseInt(h.slice(0, 2), 16) + (255 - parseInt(h.slice(0, 2), 16)) * amount));
    const g = Math.min(255, Math.round(parseInt(h.slice(2, 4), 16) + (255 - parseInt(h.slice(2, 4), 16)) * amount));
    const b = Math.min(255, Math.round(parseInt(h.slice(4, 6), 16) + (255 - parseInt(h.slice(4, 6), 16)) * amount));
    return "#" + [r, g, b].map((x) => x.toString(16).padStart(2, "0")).join("");
}

export function applyPersonalization(p: Personalization) {
    const root = document.documentElement;
    const isMaterial = p.theme === "material_you";
    const isLight = p.theme === "light";

    for (const name of M3_VARS) root.style.removeProperty(`--${name}`);
    root.classList.toggle("material-you", isMaterial);
    root.classList.toggle("light", isLight);
    root.style.colorScheme = isMaterial ? "dark" : p.theme;

    let effectiveAccent = p.accent;
    if (isMaterial) {
        const scheme = materialYouScheme(p.accent, false);
        effectiveAccent = scheme.accent;
        root.style.setProperty("--bg", scheme.bg);
        root.style.setProperty("--surface", scheme.surface);
        root.style.setProperty("--surface-high", scheme.surfaceHigh);
        root.style.setProperty("--surface-higher", scheme.surfaceHigher);
        root.style.setProperty("--surface-hover", scheme.surfaceHover);
        root.style.setProperty("--text", scheme.text);
        root.style.setProperty("--text-secondary", scheme.textSecondary);
        root.style.setProperty("--text-muted", scheme.textMuted);
        root.style.setProperty("--accent", scheme.accent);
        root.style.setProperty("--accent-hover", scheme.accentHover);
        root.style.setProperty("--accent-soft", scheme.accentSoft);
        root.style.setProperty("--accent-contrast", scheme.accentContrast);
        root.style.setProperty("--border", scheme.border);
        root.style.setProperty("--border-strong", scheme.borderStrong);
        root.style.setProperty("--shadow", scheme.shadow);
        root.style.setProperty("--shadow-soft", scheme.shadowSoft);
    } else {
        root.style.setProperty("--accent", p.accent);
        root.style.setProperty("--accent-hover", lighten(p.accent, 0.15));
        root.style.setProperty("--accent-soft", hexToRgba(p.accent, 0.18));
        root.style.setProperty("--accent-contrast", "#ffffff");
    }

    // Скругления: единый радиус для карточек, сообщений, кнопок и полей.
    const r = Math.min(28, Math.max(0, Number.isFinite(p.radius) ? p.radius : 16));
    root.style.setProperty("--radius-sm", `${Math.max(2, Math.round(r * 0.62))}px`);
    root.style.setProperty("--radius", `${r}px`);
    root.style.setProperty("--radius-lg", `${Math.min(32, r + 4)}px`);
    root.style.setProperty("--radius-xl", `${Math.min(40, r + 12)}px`);
    root.style.setProperty("--ui-radius", `${r}px`);

    // Один фон на всё приложение: обычный фон темы, градиент от акцента или
    // своя картинка. Снег рисуется под контентом (см. .snow-layer в CSS).
    let appBg = "none";
    if (p.wallpaper === "custom" && p.customWallpaper) {
        appBg = `linear-gradient(rgba(0, 0, 0, 0.45), rgba(0, 0, 0, 0.45)), url(${p.customWallpaper})`;
    } else if (p.wallpaper === "accent") {
        const top = mixHex(p.accent, "#101014", 0.66);
        const middle = mixHex(p.accent, "#0b0b10", 0.88);
        appBg = `linear-gradient(135deg, ${top} 0%, ${middle} 45%, #0b0b10 100%)`;
    }
    root.style.setProperty("--app-bg", appBg);
    root.style.setProperty("--chat-wallpaper", "none");
    root.classList.toggle("has-bg", appBg !== "none");

    const meta = document.querySelector('meta[name="theme-color"]');
    if (meta) {
        meta.setAttribute(
            "content",
            isMaterial ? materialYouScheme(p.accent, false).bg : isLight ? "#f3f3f7" : "#08080a"
        );
    }

    // Windows-клиент: рамка окна подстраивается под тему и акцент из персонализации.
    const flashApp = (
        window as unknown as { flashApp?: { setTheme?: (theme: { accent: string; theme: string }) => void } }
    ).flashApp;
    flashApp?.setTheme?.({ accent: effectiveAccent, theme: isLight ? "light" : "dark" });
}

const initialState = initialServers();
const personalization = loadPersonalization();

let toastId = 0;
let lastToast = { text: "", at: 0 };

export const useStore = create<Store>()((set, get) => ({
    ready: false,
    authorized: false,
    sessionNotice: null,

    servers: initialState.servers,
    activeServerId: initialState.activeServerId,
    account: null,
    user: null,

    personalization,
    wsStatus: "idle",

    chats: [],
    chatsLoading: false,
    activeChatId: null,
    chatInfo: null,
    messages: [],
    messagesLoading: false,
    hasMore: false,
    readers: [],
    online: {},
    typing: {},
    stickerPacks: [],
    invite: null,
    pendingInvite: null,

    call: { ...EMPTY_CALL },
    toasts: [],

    setReady: (v) => set({ ready: v }),
    setAuthorized: (v) => set({ authorized: v }),
    setSessionNotice: (sessionNotice) => set({ sessionNotice }),

    setServers: (servers) => {
        set({ servers });
        persist(get());
    },
    setActiveServer: (id) => {
        set({ activeServerId: id });
        persist(get());
    },
    setSession: (account, user) => {
        const state = get();
        const servers = state.servers.map((s) =>
            s.id === state.activeServerId ? { ...s, account: account ? { ...account, user: user || account.user } : null } : s
        );
        set({ account, user, servers });
        persist(get());
    },
    setUser: (user) => {
        const state = get();
        const account = state.account ? { ...state.account, user } : null;
        const servers = state.servers.map((s) =>
            s.id === state.activeServerId && s.account ? { ...s, account: { ...s.account, user } } : s
        );
        set({ user, account, servers });
        persist(get());
    },
    updatePersonalization: (patch) => {
        const next = { ...get().personalization, ...patch };
        applyPersonalization(next);
        persistPersonalization(next);
        set({ personalization: next });
    },
    setWsStatus: (wsStatus) => set({ wsStatus }),

    setChats: (chats) => set({ chats }),
    setChatsLoading: (chatsLoading) => set({ chatsLoading }),
    setActiveChatId: (activeChatId) => set({ activeChatId }),
    setChatInfo: (chatInfo) => set({ chatInfo }),
    setMessages: (messages) => set({ messages }),
    appendMessages: (msgs) =>
        set((s) => {
            const ids = new Set(s.messages.map((m) => m.id));
            return { messages: [...s.messages, ...msgs.filter((m) => !ids.has(m.id))] };
        }),
    patchMessage: (id, patch) =>
        set((s) => ({ messages: s.messages.map((m) => (m.id === id ? { ...m, ...patch } : m)) })),
    removeMessage: (id) => set((s) => ({ messages: s.messages.filter((m) => m.id !== id) })),
    setMessagesLoading: (messagesLoading) => set({ messagesLoading }),
    setHasMore: (hasMore) => set({ hasMore }),
    setReaders: (readers) => set({ readers }),
    setOnline: (id, online) =>
        set((s) => {
            const next = { ...s.online };
            if (online) next[id] = true;
            else delete next[id];
            return { online: next };
        }),
    setOnlineSnapshot: (ids) => {
        const next: Record<string, true> = {};
        ids.forEach((id) => (next[id] = true));
        set({ online: next });
    },
    setTyping: (chatId, username) =>
        set((s) => {
            const next = { ...s.typing };
            if (username) next[chatId] = username;
            else delete next[chatId];
            return { typing: next };
        }),
    setStickerPacks: (stickerPacks) => set({ stickerPacks }),
    setInvite: (invite) => set({ invite }),
    setPendingInvite: (pendingInvite) => set({ pendingInvite }),

    setCall: (patch) => set((s) => ({ call: { ...s.call, ...patch } })),
    resetCall: () => set({ call: { ...EMPTY_CALL } }),

    toast: (text, kind = "info") => {
        const now = Date.now();
        // A burst of failed requests used to stack identical toasts (e.g. an expired
        // session). Collapse repeats that arrive within a few seconds.
        if (lastToast.text === text && now - lastToast.at < 3500) return;
        lastToast = { text, at: now };
        const id = ++toastId;
        set((s) => ({ toasts: [...s.toasts, { id, text, kind }] }));
        window.setTimeout(() => {
            set((s) => ({ toasts: s.toasts.filter((t) => t.id !== id) }));
        }, 3200);
    },
    dismissToast: (id) => set((s) => ({ toasts: s.toasts.filter((t) => t.id !== id) })),
}));
