import { useEffect, useMemo, useRef, useState } from "react";
import { useStore } from "../store";
import { useUi } from "../uiStore";
import { checkServer, normalizeServerAddress } from "../lib/api";
import type { ServerInfo } from "../types";
import {
    addServer,
    login,
    register,
    removeServer,
    selectServer,
    uploadAvatar,
    getActiveServer,
} from "../lib/session";
import { translateError } from "../lib/errors";
import { useT } from "../lib/i18n";
import { BrandLogo, Icon } from "../components/Icons";
import { Avatar, ContextMenu, Modal, useContextMenu } from "../components/ui";

declare global {
    interface Window {
        grecaptcha?: {
            ready: (cb: () => void) => void;
            execute: (key: string, opts: { action: string }) => Promise<string>;
        };
    }
}

function useRecaptcha(info: ServerInfo | null) {
    useEffect(() => {
        if (!info?.captcha_enabled || !info.captcha_site_key) return;
        if (document.getElementById("recaptcha-script")) return;
        const script = document.createElement("script");
        script.id = "recaptcha-script";
        script.src = `https://www.google.com/recaptcha/api.js?render=${info.captcha_site_key}`;
        script.async = true;
        script.defer = true;
        document.head.appendChild(script);
    }, [info?.captcha_enabled, info?.captcha_site_key]);

    return async (action: string) => {
        if (!info?.captcha_enabled || !info.captcha_site_key) return "";
        return new Promise<string>((resolve) => {
            if (!window.grecaptcha) return resolve("");
            window.grecaptcha.ready(() => {
                window
                    .grecaptcha!.execute(info.captcha_site_key!, { action })
                    .then(resolve)
                    .catch(() => resolve(""));
            });
        });
    };
}

export function AuthScreen() {
    const servers = useStore((s) => s.servers);
    const activeServerId = useStore((s) => s.activeServerId);
    const invite = useStore((s) => s.invite);
    const sessionNotice = useStore((s) => s.sessionNotice);
    const activeServer = servers.find((s) => s.id === activeServerId) || null;

    const t = useT();
    const [mode, setMode] = useState<"login" | "register">("login");
    const [step, setStep] = useState(1);
    const [username, setUsername] = useState("");
    const [password, setPassword] = useState("");
    const [displayName, setDisplayName] = useState("");
    const [bio, setBio] = useState("");
    const [autoLogin, setAutoLogin] = useState(true);
    const [error, setError] = useState("");
    const [busy, setBusy] = useState(false);
    const [info, setInfo] = useState<ServerInfo | null>(null);
    const [serversOpen, setServersOpen] = useState(false);
    const [addOpen, setAddOpen] = useState(false);
    const [newAddress, setNewAddress] = useState("");
    const [newPassword, setNewPassword] = useState("");
    const [serverError, setServerError] = useState("");
    const [avatarFile, setAvatarFile] = useState<File | null>(null);
    const avatarInput = useRef<HTMLInputElement>(null);
    const avatarPreview = useMemo(() => (avatarFile ? URL.createObjectURL(avatarFile) : ""), [avatarFile]);
    const getCaptcha = useRecaptcha(info);
    const menu = useContextMenu();

    useEffect(() => {
        let cancelled = false;
        setInfo(null);
        if (!activeServer) return;
        checkServer(activeServer.address).then((r) => {
            if (!cancelled) setInfo(r.status === "online" ? r.info || null : null);
        });
        return () => {
            cancelled = true;
        };
    }, [activeServer?.address]);

    function resetForm(nextMode: "login" | "register") {
        setMode(nextMode);
        setStep(1);
        setError("");
        setPassword("");
        setDisplayName("");
        setBio("");
        setAvatarFile(null);
    }

    async function onSubmit(e: React.FormEvent) {
        e.preventDefault();
        setError("");

        if (mode === "register" && step === 1) {
            const clean = username.trim().toLowerCase().replace(/[^a-z0-9_]/g, "");
            if (clean.length < 3) return setError(translateError("username_too_short"));
            if (password.length < 6) return setError(translateError("password_too_short"));
            setUsername(clean);
            setDisplayName(clean);
            setStep(2);
            return;
        }

        setBusy(true);
        try {
            if (mode === "login") {
                const token = await getCaptcha("login");
                await login(username, password, autoLogin, token);
            } else {
                const token = await getCaptcha("register");
                await register(username, password, displayName || username, bio, token);
                if (avatarFile) {
                    try {
                        await uploadAvatar(avatarFile);
                    } catch {
                        /* avatar is optional */
                    }
                }
            }
        } catch (err) {
            setError(translateError((err as Error).message));
        } finally {
            setBusy(false);
        }
    }

    async function addNewServer(e: React.FormEvent) {
        e.preventDefault();
        setServerError("");
        try {
            await addServer(newAddress, newPassword);
            setAddOpen(false);
            setServersOpen(false);
            setNewAddress("");
            setNewPassword("");
        } catch (err) {
            setServerError(translateError((err as Error).message));
        }
    }

    return (
        <div className="auth-screen">
            <aside className="auth-hero">
                <div className="brand">
                    <BrandLogo size={42} />
                    Flash
                </div>
                <div className="auth-hero-copy">
                    <h1>
                        {t("Общение без", "Communication without")}
                        <br />
                        {t("лишнего шума.", "the extra noise.")}
                    </h1>
                    <p>
                        {t(
                            "Свой сервер, шифрование сообщений и никакой рекламы. Flash - это мессенджер, который принадлежит тебе.",
                            "Your own server, message encryption and no ads. Flash is a messenger that belongs to you."
                        )}
                    </p>
                    <div className="hero-points">
                        <span className="hero-point">
                            <Icon name="lock" size={14} /> AES-256-GCM
                        </span>
                        <span className="hero-point">
                            <Icon name="server" size={14} /> {t("свои серверы", "your own servers")}
                        </span>
                        <span className="hero-point">
                            <Icon name="eye" size={14} /> {t("ноль трекеров", "zero trackers")}
                        </span>
                    </div>
                </div>
                <div className="auth-hero-foot">
                    Flash Messenger · {t("открытый исходный код", "open source")}
                </div>
            </aside>

            <main className="auth-panel">
                <form className="auth-card" onSubmit={onSubmit}>
                    <div>
                        <h2>
                            {mode === "login"
                                ? t("С возвращением", "Welcome back")
                                : step === 1
                                  ? t("Создать аккаунт", "Create account")
                                  : t("Почти готово", "Almost there")}
                        </h2>
                        <p className="sub" style={{ marginTop: 6 }}>
                            {mode === "login"
                                ? t("Войди, чтобы продолжить общение", "Sign in to keep chatting")
                                : step === 1
                                  ? t("Придумай ник и пароль", "Pick a username and password")
                                  : t("Расскажи немного о себе", "Tell us a little about yourself")}
                        </p>
                    </div>

                    {sessionNotice && (
                        <div className="auth-notice">
                            <Icon name="lock" size={15} />
                            <span>{sessionNotice}</span>
                        </div>
                    )}

                    {step === 1 && (
                        <>
                            {invite && (
                                <div className="server-status" style={{ cursor: "default" }}>
                                    <span className="server-dot online" />
                                    <span>Приглашение: {invite.name || "чат"}</span>
                                    <span className="addr">войди, чтобы вступить</span>
                                </div>
                            )}
                            <div className="segmented" role="tablist">
                                <button
                                    type="button"
                                    className={mode === "login" ? "active" : ""}
                                    onClick={() => resetForm("login")}
                                >
                                    Вход
                                </button>
                                <button
                                    type="button"
                                    className={mode === "register" ? "active" : ""}
                                    onClick={() => resetForm("register")}
                                    disabled={info?.registration_open === false}
                                    title={info?.registration_open === false ? "Регистрация закрыта на этом сервере" : undefined}
                                >
                                    Регистрация
                                </button>
                            </div>

                            <button
                                type="button"
                                className="server-status"
                                onClick={() => setServersOpen(true)}
                            >
                                <span className={`server-dot ${info ? "online" : "offline"}`} />
                                <span>{info?.name || "Сервер недоступен"}</span>
                                <span className="addr">{activeServer?.address.replace(/^https?:\/\//, "")}</span>
                            </button>
                        </>
                    )}

                    {step === 1 ? (
                        <>
                            <div className="field">
                                <label htmlFor="auth-username">Ник</label>
                                <input
                                    id="auth-username"
                                    className="input"
                                    autoComplete="username"
                                    placeholder="например, korzet"
                                    value={username}
                                    onChange={(e) => setUsername(e.target.value)}
                                    autoFocus
                                />
                            </div>
                            <div className="field">
                                <label htmlFor="auth-password">Пароль</label>
                                <input
                                    id="auth-password"
                                    className="input"
                                    type="password"
                                    autoComplete={mode === "login" ? "current-password" : "new-password"}
                                    placeholder="Минимум 6 символов"
                                    value={password}
                                    onChange={(e) => setPassword(e.target.value)}
                                />
                            </div>
                            {mode === "login" && (
                                <label className="settings-row" style={{ cursor: "pointer" }}>
                                    <span>
                                        <span className="label">Запомнить меня</span>
                                        <span className="sub">Автовход на этом устройстве</span>
                                    </span>
                                    <input
                                        type="checkbox"
                                        checked={autoLogin}
                                        onChange={(e) => setAutoLogin(e.target.checked)}
                                        style={{ width: 18, height: 18, accentColor: "var(--accent)" }}
                                    />
                                </label>
                            )}
                        </>
                    ) : (
                        <>
                            <div className="settings-profile-head">
                                <input
                                    ref={avatarInput}
                                    type="file"
                                    accept="image/*"
                                    hidden
                                    onChange={(e) => setAvatarFile(e.target.files?.[0] || null)}
                                />
                                <button type="button" className="avatar-editable" onClick={() => avatarInput.current?.click()}>
                                    <Avatar
                                        user={{ display_name: displayName || username }}
                                        size="lg"
                                        className={avatarFile ? "" : ""}
                                    />
                                    {avatarPreview && (
                                        <img
                                            src={avatarPreview}
                                            alt=""
                                            style={{
                                                position: "absolute",
                                                inset: 0,
                                                width: "100%",
                                                height: "100%",
                                                objectFit: "cover",
                                                borderRadius: "50%",
                                                zIndex: 2,
                                            }}
                                        />
                                    )}
                                    <span className="cam">
                                        <Icon name="camera" size={20} />
                                    </span>
                                </button>
                                <div>
                                    <div className="name">@{username}</div>
                                    <div className="username">Аватарку можно добавить позже</div>
                                </div>
                            </div>
                            <div className="field">
                                <label htmlFor="reg-name">Отображаемое имя</label>
                                <input
                                    id="reg-name"
                                    className="input"
                                    value={displayName}
                                    onChange={(e) => setDisplayName(e.target.value)}
                                    placeholder="Как тебя показывать"
                                />
                            </div>
                            <div className="field">
                                <label htmlFor="reg-bio">О себе</label>
                                <textarea
                                    id="reg-bio"
                                    className="textarea"
                                    rows={2}
                                    value={bio}
                                    onChange={(e) => setBio(e.target.value)}
                                    placeholder="Пара слов о тебе (необязательно)"
                                />
                            </div>
                        </>
                    )}

                    <p className="form-error">{error}</p>

                    <button className="btn btn-primary btn-block" style={{ minHeight: 50 }} disabled={busy}>
                        {busy
                            ? t("Подключение…", "Connecting…")
                            : mode === "login"
                              ? t("Войти", "Sign in")
                              : step === 1
                                ? t("Далее", "Next")
                                : t("Создать аккаунт", "Create account")}
                    </button>

                    {step === 2 && (
                        <button
                            type="button"
                            className="btn btn-ghost btn-block"
                            onClick={() => {
                                setStep(1);
                                setError("");
                            }}
                        >
                            <Icon name="arrowLeft" size={16} /> Назад
                        </button>
                    )}

                    <p className="form-hint" style={{ textAlign: "center" }}>
                        Нажимая кнопку, ты соглашаешься с{" "}
                        {activeServer ? (
                            <a
                                href={`${normalizeServerAddress(activeServer.address)}/privacy`}
                                target="_blank"
                                rel="noopener noreferrer"
                            >
                                политикой конфиденциальности этого сервера
                            </a>
                        ) : (
                            "политикой конфиденциальности сервера"
                        )}
                        .
                    </p>
                </form>
            </main>

            {serversOpen && (
                <Modal title="Серверы" onClose={() => setServersOpen(false)}>
                    <div className="server-list">
                        {servers.map((server) => (
                            <div
                                key={server.id}
                                className={`server-item${server.id === activeServerId ? " active" : ""}`}
                                onClick={async () => {
                                    await selectServer(server.id);
                                    setServersOpen(false);
                                }}
                                role="button"
                                tabIndex={0}
                            >
                                <span className="ico" style={{ color: server.id === activeServerId ? "var(--accent)" : undefined }}>
                                    <Icon name="server" size={18} />
                                </span>
                                <span className="info">
                                    <span className="name">{server.address.replace(/^https?:\/\//, "")}</span>
                                    <span className="addr">
                                        {server.id === activeServerId ? "Активный сервер" : "Нажми, чтобы переключиться"}
                                    </span>
                                </span>
                                <button
                                    className="icon-btn sm"
                                    onClick={(e) => {
                                        e.stopPropagation();
                                        menu.open(e, [
                                            {
                                                label: "Удалить сервер",
                                                icon: "trash",
                                                danger: true,
                                                onClick: async () => {
                                                    try {
                                                        await removeServer(server.id);
                                                    } catch {
                                                        useStore.getState().toast("Нельзя удалить последний сервер", "error");
                                                    }
                                                },
                                            },
                                        ]);
                                    }}
                                    aria-label="Действия"
                                >
                                    <Icon name="more" size={17} />
                                </button>
                            </div>
                        ))}
                    </div>
                    <button className="btn btn-outline btn-block" onClick={() => setAddOpen(true)}>
                        <Icon name="plus" size={16} /> Добавить сервер
                    </button>
                </Modal>
            )}

            {addOpen && (
                <Modal
                    title="Новый сервер"
                    onClose={() => {
                        setAddOpen(false);
                        setServerError("");
                    }}
                    footer={
                        <>
                            <button className="btn btn-ghost" onClick={() => setAddOpen(false)}>
                                Отмена
                            </button>
                            <button className="btn btn-primary" onClick={addNewServer}>
                                Добавить
                            </button>
                        </>
                    }
                >
                    <form onSubmit={addNewServer} style={{ display: "contents" }}>
                        <div className="field">
                            <label>Адрес сервера</label>
                            <input
                                className="input"
                                placeholder="https://flash.example.com"
                                value={newAddress}
                                onChange={(e) => setNewAddress(e.target.value)}
                                autoFocus
                            />
                        </div>
                        <div className="field">
                            <label>Пароль сервера</label>
                            <input
                                className="input"
                                type="password"
                                placeholder="Если сервер закрыт паролем"
                                value={newPassword}
                                onChange={(e) => setNewPassword(e.target.value)}
                            />
                        </div>
                        <p className="form-error">{serverError}</p>
                    </form>
                </Modal>
            )}

            {menu.menu && (
                <ContextMenu x={menu.menu.x} y={menu.menu.y} items={menu.menu.items} onClose={menu.close} />
            )}
        </div>
    );
}
