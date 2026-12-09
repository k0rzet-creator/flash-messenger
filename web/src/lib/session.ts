import {
    api,
    ApiError,
    connectToServer,
    normalizeServerAddress,
    setApiContext,
} from "./api";
import { clearKeyCache } from "./crypto";
import { releaseFileUrls } from "./files";
import { useStore } from "../store";
import type { Account, ServerConfig, User } from "../types";
import { live } from "./live";

export function getActiveServer(): ServerConfig | null {
    const { servers, activeServerId } = useStore.getState();
    return servers.find((s) => s.id === activeServerId) || null;
}

export function syncApiContext() {
    const server = getActiveServer();
    const account = server?.account || null;
    setApiContext({
        serverUrl: server?.address || "",
        token: account?.token || null,
    });
}

export async function bootstrap() {
    const store = useStore.getState();
    const server = getActiveServer();
    if (!server) {
        store.setReady(true);
        return;
    }

    setApiContext({ serverUrl: server.address, token: server.account?.token || null, connectToken: null });

    if (server.account?.token && server.autoLogin) {
        try {
            const me = await api<User>("/api/me");
            store.setSession(server.account, me);
            store.setAuthorized(true);
            live.connect();
        } catch (e) {
            const authFailure = e instanceof ApiError && (e.status === 401 || e.status === 403);
            store.setSession(null, null);
            store.setAuthorized(false);
            if (authFailure) store.setSessionNotice("Сессия истекла — войди заново");
        }
    }

    // Public invite info must not require auth.
    await loadInviteFromUrl();

    store.setReady(true);
}

export async function loadInviteFromUrl() {
    const params = new URLSearchParams(window.location.search);
    const code =
        params.get("invite") ||
        (window.location.pathname.startsWith("/join/") ? window.location.pathname.split("/").pop() : null);
    if (!code) return;
    const store = useStore.getState();
    try {
        const server = getActiveServer();
        if (!server) return;
        const res = await fetch(
            server.address + "/api/chats/invite-info?code=" + encodeURIComponent(code) + "&_=" + Date.now(),
            { cache: "no-store" }
        );
        if (!res.ok) throw new Error("not_found");
        const info = await res.json();
        store.setInvite({ code, ...info });
        if (!store.authorized) store.setPendingInvite(code);
    } catch {
        store.toast("Приглашение не найдено", "error");
    }
}

export async function login(
    username: string,
    password: string,
    autoLogin: boolean,
    recaptchaToken = ""
) {
    const store = useStore.getState();
    const server = getActiveServer();
    if (!server) throw new ApiError("no_server");

    const conn = await connectToServer(server.address, server.password);
    if (conn.status === "bad_password") throw new ApiError("invalid_server_password");
    if (conn.status !== "online") throw new ApiError("offline");

    setApiContext({ serverUrl: server.address, token: null, connectToken: conn.connect_token });
    const data = await api<{ token: string; user: User }>("/api/login", {
        method: "POST",
        body: JSON.stringify({
            username: username.trim().toLowerCase(),
            password,
            recaptcha_token: recaptchaToken,
        }),
    });

    const account: Account = { token: data.token, user: data.user };
    setApiContext({ token: data.token, connectToken: conn.connect_token });

    const servers = store.servers.map((s) =>
        s.id === server.id ? { ...s, autoLogin, account: autoLogin ? account : null } : s
    );
    store.setServers(servers);
    store.setSession(account, data.user);
    store.setAuthorized(true);
    store.setSessionNotice(null);
    live.connect();
    await maybeJoinPendingInvite();
}

export async function register(
    username: string,
    password: string,
    displayName: string,
    bio: string,
    recaptchaToken = ""
) {
    const store = useStore.getState();
    const server = getActiveServer();
    if (!server) throw new ApiError("no_server");

    const conn = await connectToServer(server.address, server.password);
    if (conn.status === "bad_password") throw new ApiError("invalid_server_password");
    if (conn.status !== "online") throw new ApiError("offline");

    setApiContext({ serverUrl: server.address, token: null, connectToken: conn.connect_token });
    const data = await api<{ token: string; user: User }>("/api/register", {
        method: "POST",
        body: JSON.stringify({
            username: username.trim().toLowerCase(),
            password,
            display_name: displayName,
            bio,
            recaptcha_token: recaptchaToken,
        }),
    });

    const account: Account = { token: data.token, user: data.user };
    setApiContext({ token: data.token, connectToken: conn.connect_token });

    const servers = store.servers.map((s) =>
        s.id === server.id ? { ...s, autoLogin: true, account } : s
    );
    store.setServers(servers);
    store.setSession(account, data.user);
    store.setAuthorized(true);
    store.setSessionNotice(null);
    live.connect();
    await maybeJoinPendingInvite();
    return data.user;
}

export async function refreshMe() {
    const me = await api<User>("/api/me");
    useStore.getState().setUser(me);
    return me;
}

export async function logout() {
    try {
        await api("/api/logout", { method: "POST", body: "{}" });
    } catch {
        /* best effort */
    }
    live.disconnect();
    clearKeyCache();
    releaseFileUrls();

    const store = useStore.getState();
    const { servers, activeServerId } = store;
    const updated = servers.map((s) => (s.id === activeServerId ? { ...s, account: null } : s));
    store.setServers(updated);
    store.setSession(null, null);
    store.setAuthorized(false);
    store.setSessionNotice(null);
    store.setChats([]);
    store.setActiveChatId(null);
    store.setChatInfo(null);
    store.setMessages([]);
    store.setOnlineSnapshot([]);
    setApiContext({ token: null, connectToken: null });
}

let lastExpiry = 0;

/**
 * The saved token stopped working (revoked, expired or the account was deleted).
 * Drop the session once and show the login screen with a clear explanation instead
 * of letting every background request spam toasts.
 */
export function expireSession() {
    const now = Date.now();
    if (now - lastExpiry < 3000) return;
    lastExpiry = now;

    const store = useStore.getState();
    const active = getActiveServer();
    const hadAccount = !!active?.account || store.authorized;

    live.disconnect();
    clearKeyCache();
    releaseFileUrls();

    const servers = store.servers.map((s) =>
        s.id === store.activeServerId ? { ...s, account: null } : s
    );
    store.setServers(servers);
    store.setSession(null, null);
    store.setAuthorized(false);
    store.setChats([]);
    store.setActiveChatId(null);
    store.setChatInfo(null);
    store.setMessages([]);
    store.setReaders([]);
    store.setOnlineSnapshot([]);
    setApiContext({ token: null, connectToken: null });

    if (hadAccount) {
        store.setSessionNotice("Сессия истекла — войди заново");
    }
}

export async function selectServer(id: string) {
    const store = useStore.getState();
    const server = store.servers.find((s) => s.id === id);
    if (!server || store.activeServerId === id) return;

    live.disconnect();
    clearKeyCache();
    releaseFileUrls();
    store.setSessionNotice(null);
    store.setActiveServer(id);
    store.setSession(server.account || null, server.account?.user || null);
    store.setChats([]);
    store.setActiveChatId(null);
    store.setChatInfo(null);
    store.setMessages([]);
    store.setInvite(null);
    setApiContext({ serverUrl: server.address, token: server.account?.token || null, connectToken: null });
    store.setWsStatus("idle");

    if (server.account?.token && server.autoLogin) {
        try {
            const me = await api<User>("/api/me");
            store.setSession(server.account, me);
            store.setAuthorized(true);
            store.setSessionNotice(null);
            live.connect();
            return;
        } catch (e) {
            const authFailure = e instanceof ApiError && (e.status === 401 || e.status === 403);
            store.setSession(null, null);
            if (authFailure) store.setSessionNotice("Сессия истекла — войди заново");
        }
    }
    store.setAuthorized(false);
}

export async function addServer(address: string, password: string) {
    const norm = normalizeServerAddress(address);
    const store = useStore.getState();
    if (store.servers.some((s) => normalizeServerAddress(s.address) === norm)) {
        throw new ApiError("server_exists");
    }
    const check = await connectToServer(norm, password);
    if (check.status === "bad_password") throw new ApiError("invalid_server_password");
    if (check.status !== "online") throw new ApiError("offline");
    const server: ServerConfig = {
        id: crypto.randomUUID(),
        address: norm,
        password,
        autoLogin: true,
        account: null,
    };
    store.setServers([...store.servers, server]);
    await selectServer(server.id);
    return server;
}

export async function removeServer(id: string) {
    const store = useStore.getState();
    if (store.servers.length <= 1) throw new ApiError("cannot_remove_last");
    const remaining = store.servers.filter((s) => s.id !== id);
    store.setServers(remaining);
    if (store.activeServerId === id) {
        live.disconnect();
        store.setAuthorized(false);
        store.setActiveServer(remaining[0].id);
        await selectServer(remaining[0].id);
    }
}

export async function joinInvite(code: string): Promise<string> {
    const data = await api<{ chat_id: string }>("/api/chats/join", {
        method: "POST",
        body: JSON.stringify({ invite_code: code }),
    });
    useStore.getState().setPendingInvite(null);
    useStore.getState().setInvite(null);
    return data.chat_id;
}

async function maybeJoinPendingInvite() {
    const store = useStore.getState();
    const code = store.pendingInvite;
    if (!code) return;
    try {
        const chatId = await joinInvite(code);
        window.history.replaceState({}, "", "/web.html?chat=" + encodeURIComponent(chatId));
        window.dispatchEvent(new CustomEvent("flash:open-chat", { detail: chatId }));
    } catch {
        store.toast("Не удалось вступить в чат по приглашению", "error");
    }
}

export async function uploadAvatar(file: File) {
    const form = new FormData();
    form.append("avatar", file);
    const { serverUrl, token } = (await import("./api")).getApiContext();
    const res = await fetch(serverUrl + "/api/profile/avatar", {
        method: "POST",
        headers: token ? { Authorization: "Bearer " + token } : {},
        body: form,
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new ApiError(data.error || "upload_failed", res.status);
    useStore.getState().setUser({ ...(useStore.getState().user as User), avatar_url: data.avatar_url });
    return data.avatar_url as string;
}
