import type { ServerInfo } from "../types";

let serverUrl = "";
let token: string | null = null;
let connectToken: string | null = null;

export function setApiContext(next: {
    serverUrl?: string;
    token?: string | null;
    connectToken?: string | null;
}) {
    if (next.serverUrl !== undefined) serverUrl = next.serverUrl.replace(/\/+$/, "");
    if (next.token !== undefined) token = next.token;
    if (next.connectToken !== undefined) connectToken = next.connectToken;
}

export function getApiContext() {
    return { serverUrl, token, connectToken };
}

export class ApiError extends Error {
    status: number;
    code: string;
    constructor(code: string, status = 0) {
        super(code);
        this.code = code;
        this.status = status;
    }
}

const AUTH_FAILURE_CODES = new Set([
    "no_token",
    "invalid_token",
    "token_revoked",
    "user_deleted",
    "user_banned",
    "http_401",
]);

let lastAuthSignal = 0;

/** Tell the app once that the saved session is no longer usable. */
function signalAuthFailure(code: string) {
    if (!AUTH_FAILURE_CODES.has(code)) return;
    const now = Date.now();
    if (now - lastAuthSignal < 2000) return;
    lastAuthSignal = now;
    window.dispatchEvent(new CustomEvent("flash:session-expired", { detail: code }));
}

function buildUrl(path: string) {
    if (!serverUrl) throw new ApiError("no_server");
    const sep = path.includes("?") ? "&" : "?";
    return serverUrl + path + sep + "_=" + Date.now();
}

export async function api<T = unknown>(
    path: string,
    options: RequestInit & { raw?: boolean } = {}
): Promise<T> {
    const headers: Record<string, string> = {
        "Content-Type": "application/json",
        ...(options.headers as Record<string, string> | undefined),
    };
    if (token) headers.Authorization = "Bearer " + token;
    if (connectToken) headers["X-Connect-Token"] = connectToken;

    const { raw, ...init } = options;
    const res = await fetch(buildUrl(path), {
        ...init,
        headers,
        cache: "no-store",
    });

    if (raw) {
        if (!res.ok) {
            signalAuthFailure(`http_${res.status}`);
            throw new ApiError(`http_${res.status}`, res.status);
        }
        return res as unknown as T;
    }

    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
        const code = (data as { error?: string }).error || `http_${res.status}`;
        signalAuthFailure(code);
        throw new ApiError(code, res.status);
    }
    return data as T;
}

export async function upload<T = unknown>(path: string, form: FormData): Promise<T> {
    if (!serverUrl) throw new ApiError("no_server");
    const headers: Record<string, string> = {};
    if (token) headers.Authorization = "Bearer " + token;
    if (connectToken) headers["X-Connect-Token"] = connectToken;
    const res = await fetch(serverUrl + path, { method: "POST", headers, body: form });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
        const code = (data as { error?: string }).error || `http_${res.status}`;
        signalAuthFailure(code);
        throw new ApiError(code, res.status);
    }
    return data as T;
}

export function normalizeServerAddress(input: string): string {
    let a = String(input || "").trim().replace(/\/+$/, "");
    if (!/^https?:\/\//i.test(a)) a = "https://" + a;
    try {
        const u = new URL(a);
        const defaultPort =
            (u.protocol === "http:" && (u.port === "" || u.port === "80")) ||
            (u.protocol === "https:" && (u.port === "" || u.port === "443"));
        return (
            u.protocol +
            "//" +
            u.hostname.toLowerCase() +
            (defaultPort ? "" : u.port ? ":" + u.port : "") +
            u.pathname.replace(/\/+$/, "")
        );
    } catch {
        return a.toLowerCase();
    }
}

export async function checkServer(address: string): Promise<{ status: "online" | "offline" | "wrong"; info?: ServerInfo }> {
    const url = normalizeServerAddress(address);
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 6000);
    try {
        const res = await fetch(url + "/api/server-info?_=" + Date.now(), {
            cache: "no-store",
            signal: controller.signal,
        });
        clearTimeout(timer);
        if (!res.ok) return { status: "offline" };
        const data = (await res.json()) as ServerInfo;
        return data && typeof data.name === "string" ? { status: "online", info: data } : { status: "wrong" };
    } catch {
        clearTimeout(timer);
        return { status: "offline" };
    }
}

export async function connectToServer(
    address: string,
    password: string
): Promise<{ status: "online" | "offline" | "wrong" | "bad_password"; info?: ServerInfo; connect_token: string | null }> {
    const info = await checkServer(address);
    if (info.status !== "online") return { status: info.status, info: info.info, connect_token: null };
    if (!info.info?.password_required) return { status: "online", info: info.info, connect_token: null };
    try {
        const res = await fetch(normalizeServerAddress(address) + "/api/connect?_=" + Date.now(), {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ password: password || "" }),
        });
        if (!res.ok) return { status: "bad_password", info: info.info, connect_token: null };
        const data = (await res.json()) as { connect_token: string };
        return { status: "online", info: info.info, connect_token: data.connect_token };
    } catch {
        return { status: "offline", info: info.info, connect_token: null };
    }
}
