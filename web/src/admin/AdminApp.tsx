import { useCallback, useEffect, useMemo, useState } from "react";
import { BrandLogo } from "../components/Icons";

interface AdminStats {
    users: number;
    chats: number;
    messages: number;
    online: number;
}

interface AdminUser {
    id: string;
    username: string;
    display_name: string;
    created_at: number;
    is_banned: number;
    is_admin: number;
    badge: string | null;
}

interface TechInfo {
    uptime: number;
    memory_rss: string;
    node_version: string;
    platform: string;
}

interface LogRow {
    id: number;
    admin_id: string;
    action: string;
    target_id: string | null;
    meta: string | null;
    created_at: number;
}

type Tab = "stats" | "users" | "tech" | "broadcast";

const SERVER = window.location.origin.replace(/\/$/, "");

function formatUptime(seconds: number) {
    const s = Math.floor(seconds);
    const d = Math.floor(s / 86400);
    const h = Math.floor((s % 86400) / 3600);
    const m = Math.floor((s % 3600) / 60);
    if (d) return `${d} д ${h} ч ${m} мин`;
    if (h) return `${h} ч ${m} мин`;
    return `${m} мин`;
}

function dateStr(ts: number) {
    return new Date(ts).toLocaleString("ru-RU", {
        day: "2-digit",
        month: "2-digit",
        year: "2-digit",
        hour: "2-digit",
        minute: "2-digit",
    });
}

export function AdminApp() {
    const [token, setToken] = useState<string | null>(null);
    const [online, setOnline] = useState(false);
    const [error, setError] = useState("");
    const [busy, setBusy] = useState(false);
    const [username, setUsername] = useState("");
    const [password, setPassword] = useState("");
    const [serverPassword, setServerPassword] = useState("");
    const [serverName, setServerName] = useState("Flash");
    const [passwordRequired, setPasswordRequired] = useState(false);
    const [tab, setTab] = useState<Tab>("stats");

    const [stats, setStats] = useState<AdminStats | null>(null);
    const [users, setUsers] = useState<AdminUser[]>([]);
    const [tech, setTech] = useState<TechInfo | null>(null);
    const [logs, setLogs] = useState<LogRow[]>([]);
    const [broadcastText, setBroadcastText] = useState("");
    const [notice, setNotice] = useState("");

    useEffect(() => {
        fetch(SERVER + "/api/server-info?_=" + Date.now(), { cache: "no-store" })
            .then((r) => (r.ok ? r.json() : null))
            .then((data) => {
                if (!data) return;
                setOnline(true);
                setServerName(data.name || "Flash");
                setPasswordRequired(!!data.password_required);
            })
            .catch(() => setOnline(false));
    }, []);

    const adminFetch = useCallback(
        async <T,>(path: string, init: RequestInit = {}): Promise<T> => {
            if (!token) throw new Error("no_token");
            const headers: Record<string, string> = {
                Authorization: "Bearer " + token,
                ...(init.body ? { "Content-Type": "application/json" } : {}),
            };
            const res = await fetch(SERVER + path, { ...init, headers });
            const data = await res.json().catch(() => ({}));
            if (!res.ok) throw new Error((data as { error?: string }).error || `http_${res.status}`);
            return data as T;
        },
        [token]
    );

    async function login(e: React.FormEvent) {
        e.preventDefault();
        setError("");
        setBusy(true);
        try {
            let connectToken: string | null = null;
            if (passwordRequired) {
                const conn = await fetch(SERVER + "/api/connect", {
                    method: "POST",
                    headers: { "Content-Type": "application/json" },
                    body: JSON.stringify({ password: serverPassword }),
                });
                if (!conn.ok) throw new Error("Неверный пароль сервера");
                connectToken = (await conn.json()).connect_token;
            }

            const res = await fetch(SERVER + "/api/login", {
                method: "POST",
                headers: {
                    "Content-Type": "application/json",
                    ...(connectToken ? { "X-Connect-Token": connectToken } : {}),
                },
                body: JSON.stringify({ username: username.trim().toLowerCase(), password }),
            });
            const data = await res.json().catch(() => ({}));
            if (!res.ok) throw new Error(data.error === "user_banned" ? "Аккаунт забанен" : "Неверный логин или пароль");

            const check = await fetch(SERVER + "/api/admin/check", {
                headers: { Authorization: "Bearer " + data.token },
            });
            const info = await check.json();
            if (!info.is_admin) throw new Error("Этот аккаунт не администратор");

            setToken(data.token);
            setPassword("");
            setServerPassword("");
        } catch (err) {
            setError((err as Error).message);
        } finally {
            setBusy(false);
        }
    }

    const reload = useCallback(async () => {
        if (!token) return;
        try {
            if (tab === "stats" || tab === "users") {
                setStats(await adminFetch<AdminStats>("/api/admin/stats"));
            }
            if (tab === "users") {
                setUsers(await adminFetch<AdminUser[]>("/api/admin/users"));
            }
            if (tab === "tech") {
                setTech(await adminFetch<TechInfo>("/api/admin/tech"));
                setUsers(await adminFetch<AdminUser[]>("/api/admin/users"));
                setLogs(await adminFetch<LogRow[]>("/api/admin/logs"));
            }
        } catch (err) {
            setNotice("Ошибка: " + (err as Error).message);
        }
    }, [token, tab, adminFetch]);

    useEffect(() => {
        void reload();
    }, [reload]);

    const actions = useMemo(
        () => ({
            async ban(user: AdminUser) {
                if (!confirm(`${user.is_banned ? "Разбанить" : "Забанить"} @${user.username}?`)) return;
                await adminFetch("/api/admin/ban", {
                    method: "POST",
                    body: JSON.stringify({ user_id: user.id, ban: !user.is_banned }),
                });
                await reload();
            },
            async promote(user: AdminUser) {
                if (!confirm(`${user.is_admin ? "Снять админку" : "Выдать админку"} @${user.username}?`)) return;
                await adminFetch("/api/admin/promote", {
                    method: "POST",
                    body: JSON.stringify({ user_id: user.id, promote: !user.is_admin }),
                });
                await reload();
            },
            async badge(user: AdminUser) {
                const badge = prompt("Бейдж (пусто - убрать):", user.badge || "");
                if (badge === null) return;
                await adminFetch("/api/admin/badge", {
                    method: "POST",
                    body: JSON.stringify({ user_id: user.id, badge }),
                });
                await reload();
            },
            async remove(user: AdminUser) {
                if (!confirm(`Удалить @${user.username} навсегда? Действие необратимо.`)) return;
                await adminFetch("/api/admin/delete", {
                    method: "POST",
                    body: JSON.stringify({ user_id: user.id }),
                });
                await reload();
            },
        }),
        [adminFetch, reload]
    );

    async function sendBroadcast() {
        if (!broadcastText.trim()) return;
        try {
            await adminFetch("/api/admin/broadcast", {
                method: "POST",
                body: JSON.stringify({ text: broadcastText.trim() }),
            });
            setBroadcastText("");
            setNotice("Рассылка отправлена");
        } catch (err) {
            setNotice("Ошибка: " + (err as Error).message);
        }
    }

    if (!token) {
        return (
            <div className="admin-login">
                <img className="admin-watermark" src="/android-chrome-192x192.png" alt="" aria-hidden="true" />
                <form className="admin-login-card" onSubmit={login}>
                    <div className="admin-brand">
                        <BrandLogo size={38} />
                        Flash Admin
                    </div>
                    <p className="admin-hint">
                        {online ? `${serverName} · ${SERVER.replace(/^https?:\/\//, "")}` : "Сервер недоступен"}
                    </p>
                    <div className="field">
                        <label>Ник</label>
                        <input className="input" value={username} onChange={(e) => setUsername(e.target.value)} autoFocus />
                    </div>
                    <div className="field">
                        <label>Пароль</label>
                        <input
                            className="input"
                            type="password"
                            value={password}
                            onChange={(e) => setPassword(e.target.value)}
                        />
                    </div>
                    {passwordRequired && (
                        <div className="field">
                            <label>Пароль сервера</label>
                            <input
                                className="input"
                                type="password"
                                value={serverPassword}
                                onChange={(e) => setServerPassword(e.target.value)}
                            />
                        </div>
                    )}
                    <p className="admin-error">{error}</p>
                    <button className="btn btn-primary btn-block" disabled={busy}>
                        {busy ? "Входим…" : "Войти"}
                    </button>
                    <p className="admin-hint">Токен хранится только в памяти вкладки. После перезагрузки нужно войти снова.</p>
                </form>
            </div>
        );
    }

    return (
        <div className="admin-layout">
            <div className="admin-top">
                <div className="admin-brand">
                    <BrandLogo size={38} />
                    Flash Admin
                </div>
                <span style={{ flex: 1 }} />
                <span className="admin-badge">{serverName}</span>
                <button className="btn btn-ghost btn-sm" onClick={() => setToken(null)}>
                    Выйти
                </button>
            </div>

            <div className="admin-tabs">
                {(
                    [
                        ["stats", "Обзор"],
                        ["users", "Пользователи"],
                        ["tech", "Сервер"],
                        ["broadcast", "Рассылка"],
                    ] as Array<[Tab, string]>
                ).map(([id, label]) => (
                    <button key={id} className={`chip${tab === id ? " active" : ""}`} onClick={() => setTab(id)}>
                        {label}
                    </button>
                ))}
            </div>

            {tab === "stats" && (
                <div className="admin-card">
                    <div className="admin-stats">
                        <div className="stat-tile">
                            <div className="n">{stats?.users ?? "-"}</div>
                            <div className="l">Пользователей</div>
                        </div>
                        <div className="stat-tile">
                            <div className="n">{stats?.chats ?? "-"}</div>
                            <div className="l">Чатов</div>
                        </div>
                        <div className="stat-tile">
                            <div className="n">{stats?.messages ?? "-"}</div>
                            <div className="l">Сообщений</div>
                        </div>
                        <div className="stat-tile">
                            <div className="n">{stats?.online ?? "-"}</div>
                            <div className="l">Онлайн-подключений</div>
                        </div>
                    </div>
                </div>
            )}

            {tab === "users" && (
                <div className="admin-card">
                    <div style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: 8 }}>
                        <strong>Пользователи · {users.length}</strong>
                        <span style={{ flex: 1 }} />
                        <button className="btn btn-ghost btn-sm" onClick={() => void reload()}>
                            Обновить
                        </button>
                    </div>
                    {users.map((user) => (
                        <div className="user-row" key={user.id}>
                            <div className="who">
                                <div className="nm">
                                    {user.display_name || user.username}
                                    {user.is_admin ? <span className="admin-badge pink">admin</span> : null}
                                    {user.is_banned ? <span className="admin-badge red">banned</span> : null}
                                    {user.badge ? <span className="admin-badge">{user.badge}</span> : null}
                                </div>
                                <div className="un">
                                    @{user.username} · с {dateStr(user.created_at)}
                                </div>
                            </div>
                            <div className="ops">
                                <button className="btn btn-ghost btn-sm" onClick={() => void actions.badge(user)}>
                                    Бейдж
                                </button>
                                <button className="btn btn-ghost btn-sm" onClick={() => void actions.promote(user)}>
                                    {user.is_admin ? "Снять админку" : "Админ"}
                                </button>
                                <button
                                    className={`btn btn-sm ${user.is_banned ? "btn-outline" : "btn-danger"}`}
                                    onClick={() => void actions.ban(user)}
                                >
                                    {user.is_banned ? "Разбанить" : "Забанить"}
                                </button>
                                <button className="btn btn-danger btn-sm" onClick={() => void actions.remove(user)}>
                                    Удалить
                                </button>
                            </div>
                        </div>
                    ))}
                    {users.length === 0 && <p className="admin-hint">Пользователей нет.</p>}
                </div>
            )}

            {tab === "tech" && (
                <>
                    <div className="admin-card">
                        <div className="tech-grid">
                            <div className="row">
                                <span>Аптайм</span>
                                <span>{tech ? formatUptime(tech.uptime) : "-"}</span>
                            </div>
                            <div className="row">
                                <span>Память (RSS)</span>
                                <span>{tech?.memory_rss || "-"}</span>
                            </div>
                            <div className="row">
                                <span>Node.js</span>
                                <span>{tech?.node_version || "-"}</span>
                            </div>
                            <div className="row">
                                <span>Платформа</span>
                                <span>{tech?.platform || "-"}</span>
                            </div>
                        </div>
                    </div>

                    <div className="admin-card">
                        <strong style={{ display: "block", marginBottom: 8 }}>Журнал действий</strong>
                        {logs.map((log) => (
                            <div className="log-row" key={log.id}>
                                <span className="t">{dateStr(log.created_at)}</span>
                                <span>{log.action}</span>
                                <span className="t">{log.target_id || ""}</span>
                                {log.meta && <span className="t">{log.meta}</span>}
                            </div>
                        ))}
                        {logs.length === 0 && <p className="admin-hint">Журнал пуст.</p>}
                    </div>
                </>
            )}

            {tab === "broadcast" && (
                <div className="admin-card">
                    <p className="admin-hint" style={{ marginBottom: 14 }}>
                        Системное сообщение получат все, кто сейчас в сети. Отправитель - System.
                    </p>
                    <div className="broadcast-box">
                        <input
                            className="input"
                            placeholder="Текст сообщения…"
                            value={broadcastText}
                            maxLength={500}
                            onChange={(e) => setBroadcastText(e.target.value)}
                            onKeyDown={(e) => e.key === "Enter" && void sendBroadcast()}
                        />
                        <button className="btn btn-primary" onClick={() => void sendBroadcast()}>
                            Отправить
                        </button>
                    </div>
                    {notice && <p className="admin-hint" style={{ marginTop: 12 }}>{notice}</p>}
                </div>
            )}
        </div>
    );
}
