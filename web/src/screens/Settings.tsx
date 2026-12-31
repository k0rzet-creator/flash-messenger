import { useEffect, useMemo, useRef, useState } from "react";
import { useStore } from "../store";
import { useUi } from "../uiStore";
import { BrandLogo, Icon } from "../components/Icons";
import { Avatar, Modal } from "../components/ui";
import { UserName } from "../components/UserName";
import { NAME_STYLES, nameStylePreview } from "../lib/nameStyles";
import { getCustomStatus, setCustomStatus } from "../lib/customStatus";
import { api } from "../lib/api";
import { translateError } from "../lib/errors";
import { disablePush, enablePush, pushPermission, pushSupported } from "../lib/push";
import { useT } from "../lib/i18n";
import {
    addServer,
    logout,
    refreshMe,
    removeServer,
    selectServer,
    uploadAvatar,
} from "../lib/session";

const ACCENTS = [
    { name: "Flash", value: "#ff2d6f" },
    { name: "Океан", value: "#0ea5e9" },
    { name: "Изумруд", value: "#10b981" },
    { name: "Аметист", value: "#8b5cf6" },
    { name: "Закат", value: "#f97316" },
    { name: "Золото", value: "#eab308" },
    { name: "Малина", value: "#e11d48" },
    { name: "Лаванда", value: "#a78bfa" },
];

const THEME_PRESETS = [
    { id: "flash-dark", ru: "Flash", en: "Flash", theme: "dark" as const, accent: "#ff2d6f", radius: 16, wallpaper: "default" },
    { id: "flash-light", ru: "Светлый", en: "Light", theme: "light" as const, accent: "#ff2d6f", radius: 16, wallpaper: "default" },
    { id: "material-you", ru: "Material You", en: "Material You", theme: "material_you" as const, accent: "#6750a4", radius: 26, wallpaper: "default" },
    { id: "neon", ru: "Неон", en: "Neon", theme: "dark" as const, accent: "#22d3ee", radius: 22, wallpaper: "accent" },
    { id: "paper", ru: "Бумага", en: "Paper", theme: "light" as const, accent: "#2563eb", radius: 8, wallpaper: "default" },
    { id: "wine", ru: "Вино", en: "Wine", theme: "dark" as const, accent: "#e11d48", radius: 12, wallpaper: "accent" },
];

const BASE_TABS = [
    { id: "profile", label: "Профиль", icon: "user" },
    { id: "appearance", label: "Оформление", icon: "palette" },
    { id: "language", label: "Язык", icon: "globe" },
    { id: "sessions", label: "Сессии", icon: "server" },
    { id: "servers", label: "Серверы", icon: "server" },
    { id: "about", label: "О приложении", icon: "info" },
] as const;

type TabId = (typeof BASE_TABS)[number]["id"] | "desktop";

type DesktopSettings = {
    launch_at_login: boolean;
    start_minimized: boolean;
    close_to_tray: boolean;
    notifications: boolean;
    frame_follows_theme: boolean;
};

type FlashDesktop = {
    isElectron?: boolean;
    platform?: string;
    getDesktopSettings?: () => Promise<DesktopSettings>;
    setDesktopSettings?: (patch: Partial<DesktopSettings>) => Promise<DesktopSettings>;
    onDesktopSettings?: (callback: (settings: DesktopSettings) => void) => () => void;
};

function getFlashDesktop(): FlashDesktop | null {
    const f = (window as unknown as { flashApp?: FlashDesktop }).flashApp;
    return f && f.isElectron && f.getDesktopSettings ? f : null;
}

type SessionRow = {
    id: string;
    created_at: number;
    last_seen: number;
    expires_at: number;
    ip: string;
    platform: string;
    user_agent: string;
    current: boolean;
};

const PLATFORM_LABELS: Record<string, string> = {
    android: "Android",
    ios: "iOS",
    windows: "Windows",
    macos: "macOS",
    linux: "Linux",
    web: "Веб-браузер",
};

function sessionPlatformLabel(platform: string) {
    return PLATFORM_LABELS[platform] || "Устройство";
}

function formatSessionTime(timestamp: number) {
    if (!timestamp) return "—";
    const d = new Date(timestamp);
    return d.toLocaleString("ru-RU", { day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" });
}

async function downscaleImage(file: File, max = 1600): Promise<string> {
    const bitmap = await createImageBitmap(file);
    const scale = Math.min(1, max / Math.max(bitmap.width, bitmap.height));
    const canvas = document.createElement("canvas");
    canvas.width = Math.round(bitmap.width * scale);
    canvas.height = Math.round(bitmap.height * scale);
    const ctx = canvas.getContext("2d");
    if (!ctx) throw new Error("canvas_unavailable");
    ctx.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    return canvas.toDataURL("image/jpeg", 0.82);
}

export function Settings() {
    const open = useUi((s) => s.settingsOpen);
    const close = useUi((s) => s.closeSettings);
    if (!open) return null;
    return <SettingsInner onClose={close} />;
}

function SettingsInner({ onClose }: { onClose: () => void }) {
    const user = useStore((s) => s.user);
    const servers = useStore((s) => s.servers);
    const activeServerId = useStore((s) => s.activeServerId);
    const personalization = useStore((s) => s.personalization);
    const updatePersonalization = useStore((s) => s.updatePersonalization);
    const t = useT();

    const [tab, setTab] = useState<TabId>("profile");
    const desktop = useMemo(() => getFlashDesktop(), []);
    const tabs = useMemo(() => {
        const labels: Record<string, [string, string]> = {
            profile: ["Профиль", "Profile"],
            appearance: ["Оформление", "Appearance"],
            language: ["Язык", "Language"],
            sessions: ["Сессии", "Sessions"],
            servers: ["Серверы", "Servers"],
            about: ["О приложении", "About"],
            desktop: ["Приложение", "Desktop app"],
        };
        const base = BASE_TABS.map((item) => ({ ...item, label: t(labels[item.id][0], labels[item.id][1]) }));
        return desktop ? [...base, { id: "desktop" as const, label: t("Приложение", "Desktop app"), icon: "settings" as const }] : base;
    }, [desktop, t]);
    const [desktopSettings, setDesktopSettings] = useState<DesktopSettings | null>(null);
    const [username, setUsername] = useState(user?.username || "");
    const [displayName, setDisplayName] = useState(user?.display_name || "");
    const [bio, setBio] = useState(user?.bio || "");
    const [nameStyle, setNameStyle] = useState(user?.name_style || "");
    const [customStatus, setCustomStatusValue] = useState(getCustomStatus);
    const [status, setStatus] = useState("");
    const [statusError, setStatusError] = useState(false);
    const [pushOn, setPushOn] = useState(pushPermission() === "granted");
    const [addServerOpen, setAddServerOpen] = useState(false);
    const [sessions, setSessions] = useState<SessionRow[]>([]);
    const [sessionsLoading, setSessionsLoading] = useState(false);
    const avatarInput = useRef<HTMLInputElement>(null);
    const wallpaperInput = useRef<HTMLInputElement>(null);

    async function loadSessions() {
        setSessionsLoading(true);
        try {
            const rows = await api<SessionRow[]>("/api/sessions");
            setSessions(rows);
        } catch (e) {
            useStore.getState().toast(translateError((e as Error).message), "error");
        } finally {
            setSessionsLoading(false);
        }
    }

    async function revokeSession(id: string) {
        try {
            await api("/api/sessions/revoke", { method: "POST", body: JSON.stringify({ session_id: id }) });
            await loadSessions();
        } catch (e) {
            useStore.getState().toast(translateError((e as Error).message), "error");
        }
    }

    async function revokeOtherSessions() {
        if (!window.confirm("Завершить все сессии, кроме текущей?")) return;
        try {
            const res = await api<{ revoked: number }>("/api/sessions/revoke-others", { method: "POST" });
            useStore.getState().toast(res.revoked > 0 ? `Завершено сессий: ${res.revoked}` : "Других сессий нет", "success");
            await loadSessions();
        } catch (e) {
            useStore.getState().toast(translateError((e as Error).message), "error");
        }
    }

    useEffect(() => {
        if (tab === "sessions") void loadSessions();
    }, [tab]);

    useEffect(() => {
        if (!desktop) return;
        let alive = true;
        desktop
            .getDesktopSettings?.()
            .then((s) => {
                if (alive) setDesktopSettings(s);
            })
            .catch(() => {});
        const off = desktop.onDesktopSettings?.((s) => setDesktopSettings(s));
        return () => {
            alive = false;
            off?.();
        };
    }, [desktop]);

    async function patchDesktop(patch: Partial<DesktopSettings>) {
        if (!desktop?.setDesktopSettings) return;
        try {
            const next = await desktop.setDesktopSettings(patch);
            if (next) setDesktopSettings(next);
        } catch {
            useStore.getState().toast("Не удалось сохранить настройку", "error");
        }
    }

    useEffect(() => {
        const onKey = (e: KeyboardEvent) => {
            if (e.key === "Escape") onClose();
        };
        window.addEventListener("keydown", onKey);
        return () => window.removeEventListener("keydown", onKey);
    }, [onClose]);

    async function saveProfile() {
        setStatus("Сохранение…");
        setStatusError(false);
        try {
            const clean = username.trim().toLowerCase().replace(/[^a-z0-9_]/g, "");
            if (clean.length < 3) throw new Error("username_too_short");
            await api("/api/profile", {
                method: "POST",
                body: JSON.stringify({ username: clean, display_name: displayName, bio, name_style: nameStyle }),
            });
            await refreshMe();
            setStatus("Сохранено");
        } catch (e) {
            setStatusError(true);
            setStatus(translateError((e as Error).message));
        }
    }

    async function onAvatar(file?: File | null) {
        if (!file) return;
        try {
            await uploadAvatar(file);
            useStore.getState().toast("Аватарка обновлена", "success");
        } catch (e) {
            useStore.getState().toast(translateError((e as Error).message), "error");
        }
    }

    async function onWallpaper(file?: File | null) {
        if (!file) return;
        try {
            const data = await downscaleImage(file);
            updatePersonalization({ wallpaper: "custom", customWallpaper: data });
        } catch {
            useStore.getState().toast("Не удалось обработать изображение", "error");
        }
    }

    return (
        <>
            <div className="overlay" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
                <div className="modal settings-modal" role="dialog" aria-modal="true">
                    <div className="modal-head">
                        <h3>Настройки</h3>
                        <button className="icon-btn sm" onClick={onClose} aria-label="Закрыть">
                            <Icon name="x" size={18} />
                        </button>
                    </div>
                    <div className="settings-body">
                        <nav className="settings-nav" aria-label="Разделы настроек">
                            {tabs.map((item) => (
                                <button
                                    key={item.id}
                                    className={tab === item.id ? "active" : ""}
                                    onClick={() => setTab(item.id)}
                                >
                                    <Icon name={item.icon} size={18} />
                                    <span>{item.label}</span>
                                </button>
                            ))}
                        </nav>
                        <div className="settings-content">
                            <h4 className="settings-heading">
                                {tabs.find((item) => item.id === tab)?.label}
                            </h4>

            {tab === "profile" && (
                <>
                    <div className="settings-profile-head">
                        <input
                            ref={avatarInput}
                            type="file"
                            accept="image/*"
                            hidden
                            onChange={(e) => void onAvatar(e.target.files?.[0])}
                        />
                        <button className="avatar-editable" onClick={() => avatarInput.current?.click()}>
                            <Avatar user={user} size="lg" />
                            <span className="cam">
                                <Icon name="camera" size={20} />
                            </span>
                        </button>
                        <div>
                            <div className="name">
                                <UserName name={user?.display_name || user?.username} styleId={user?.name_style} />
                            </div>
                            <div className="username">@{user?.username}</div>
                            <div className="user-status">{customStatus || "В сети"}</div>
                        </div>
                    </div>

                    <div className="field">
                        <label>Ник</label>
                        <input className="input" value={username} onChange={(e) => setUsername(e.target.value)} />
                    </div>
                    <div className="field">
                        <label>Отображаемое имя</label>
                        <input className="input" value={displayName} onChange={(e) => setDisplayName(e.target.value)} />
                    </div>
                    <div className="field">
                        <label>О себе</label>
                        <textarea className="textarea" rows={2} value={bio} onChange={(e) => setBio(e.target.value)} />
                    </div>
                    <div className="field">
                        <label>Статус</label>
                        <input
                            className="input"
                            maxLength={40}
                            placeholder="В сети"
                            value={customStatus}
                            onChange={(e) => {
                                setCustomStatusValue(e.target.value);
                                setCustomStatus(e.target.value);
                            }}
                        />
                        <span className="form-hint">Виден только на вашем экране</span>
                    </div>
                    <div className="field">
                        <label>Стиль имени</label>
                        <div className="name-style-grid">
                            {(() => {
                                const previewName =
                                    displayName.trim() || (username.trim() ? `@${username.trim()}` : "Имя");
                                return (
                                    <>
                                        <button
                                            type="button"
                                            className={`name-style-chip${!nameStyle ? " active" : ""}`}
                                            onClick={() => setNameStyle("")}
                                        >
                                            {previewName}
                                        </button>
                                        {NAME_STYLES.map((item) => (
                                            <button
                                                key={item.id}
                                                type="button"
                                                className={`name-style-chip${nameStyle === item.id ? " active" : ""}`}
                                                onClick={() => setNameStyle(item.id)}
                                            >
                                                <UserName name={previewName} styleId={item.id} />
                                            </button>
                                        ))}
                                    </>
                                );
                            })()}
                        </div>
                        <span className="form-hint">Стиль виден всем в чатах и профиле</span>
                    </div>
                    <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
                        <button className="btn btn-primary" onClick={() => void saveProfile()}>
                            Сохранить
                        </button>
                        <span className="form-hint" style={{ color: statusError ? "var(--red)" : "var(--green)" }}>
                            {status}
                        </span>
                    </div>

                    <hr className="divider" />
                    {pushSupported() && (
                        <label className="settings-row" style={{ cursor: "pointer" }}>
                            <span>
                                <span className="label">Push-уведомления</span>
                                <span className="sub">
                                    {pushPermission() === "denied"
                                        ? "Запрещены в настройках браузера"
                                        : "Уведомления о новых сообщениях"}
                                </span>
                            </span>
                            <input
                                type="checkbox"
                                checked={pushOn}
                                disabled={pushPermission() === "denied"}
                                onChange={async (e) => {
                                    const next = e.target.checked;
                                    try {
                                        if (next) {
                                            const ok = await enablePush();
                                            setPushOn(ok);
                                            if (!ok) useStore.getState().toast("Браузер не разрешил уведомления", "error");
                                        } else {
                                            await disablePush();
                                            setPushOn(false);
                                        }
                                    } catch (err) {
                                        useStore.getState().toast(translateError((err as Error).message), "error");
                                    }
                                }}
                                style={{ width: 18, height: 18, accentColor: "var(--accent)" }}
                            />
                        </label>
                    )}
                    <button className="sheet-item" onClick={() => void logout().then(onClose)}>
                        <span className="ico"><Icon name="logout" size={18} /></span>
                        Выйти из аккаунта
                    </button>
                </>
            )}

            {tab === "language" && (
                <>
                    <div className="settings-group">
                        <h3 className="settings-group-title">{t("Язык интерфейса", "Interface language")}</h3>
                        <p className="form-hint">
                            {t(
                                "Выберите язык интерфейса. Изменение применяется сразу и сохраняется в этом браузере.",
                                "Choose the interface language. The change applies immediately and is saved in this browser."
                            )}
                        </p>
                        <div className="theme-toggle">
                            <button
                                className={personalization.language === "ru" ? "active" : ""}
                                onClick={() => updatePersonalization({ language: "ru" })}
                            >
                                Русский
                            </button>
                            <button
                                className={personalization.language === "en" ? "active" : ""}
                                onClick={() => updatePersonalization({ language: "en" })}
                            >
                                English
                            </button>
                        </div>
                    </div>
                </>
            )}

            {tab === "appearance" && (
                <>
                    <div className="settings-group">
                        <h3 className="settings-group-title">{t("Тема", "Theme")}</h3>
                        <p className="form-hint">
                            {t(
                                "Начните с готового образа или соберите свой: стиль и главный цвет.",
                                "Start from a ready-made look or build your own: style and main colour."
                            )}
                        </p>
                    <div className="field">
                        <label>{t("Готовые образы", "Ready-made looks")}</label>
                        <div className="theme-presets">
                            {THEME_PRESETS.map((preset) => (
                                <button
                                    key={preset.id}
                                    className={`theme-preset${
                                        personalization.theme === preset.theme &&
                                        personalization.accent === preset.accent &&
                                        Math.round(personalization.radius) === preset.radius
                                            ? " active"
                                            : ""
                                    }`}
                                    onClick={() =>
                                        updatePersonalization({
                                            theme: preset.theme,
                                            accent: preset.accent,
                                            radius: preset.radius,
                                            wallpaper: preset.wallpaper,
                                            customWallpaper: "",
                                        })
                                    }
                                >
                                    <span className="theme-preset-dot" style={{ background: preset.accent }} />
                                    <span className="theme-preset-name">{t(preset.ru, preset.en)}</span>
                                    <span className="theme-preset-preview" data-theme={preset.theme} />
                                </button>
                            ))}
                        </div>
                    </div>

                    <div className="field">
                        <label>{t("Стиль", "Style")}</label>
                        <div className="theme-toggle">
                            <button
                                className={personalization.theme === "dark" ? "active" : ""}
                                onClick={() => updatePersonalization({ theme: "dark" })}
                            >
                                {t("Тёмная", "Dark")}
                            </button>
                            <button
                                className={personalization.theme === "light" ? "active" : ""}
                                onClick={() => updatePersonalization({ theme: "light" })}
                            >
                                {t("Светлая", "Light")}
                            </button>
                            <button
                                className={personalization.theme === "material_you" ? "active" : ""}
                                onClick={() => updatePersonalization({ theme: "material_you" })}
                            >
                                Material You
                            </button>
                        </div>
                        {personalization.theme === "material_you" && (
                            <p className="form-hint">
                                {t(
                                    "Material You: мягкие тональные цвета и поверхности генерируются из акцента, как в Android Material 3. Меняйте акцент — меняется вся палитра.",
                                    "Material You: soft tonal colours and surfaces are generated from the accent, like Android Material 3. Change the accent to recolour the whole app."
                                )}
                            </p>
                        )}
                    </div>

                    <div className="field">
                        <label>{t("Главный цвет", "Main colour")}</label>
                        <div className="swatches">
                            {ACCENTS.map((accent) => (
                                <button
                                    key={accent.value}
                                    className={`swatch${personalization.accent === accent.value ? " active" : ""}`}
                                    style={{ background: accent.value }}
                                    title={accent.name}
                                    onClick={() => updatePersonalization({ accent: accent.value })}
                                />
                            ))}
                            <label className="swatch swatch-custom" title={t("Свой цвет", "Custom colour")}>
                                <input
                                    type="color"
                                    value={personalization.accent}
                                    onChange={(e) => updatePersonalization({ accent: e.target.value })}
                                />
                            </label>
                        </div>
                    </div>

                    </div>
                    <div className="settings-group">
                        <h3 className="settings-group-title">{t("Форма", "Shape")}</h3>
                        <p className="form-hint">
                            {t(
                                "Насколько скруглёнными будут карточки, сообщения, поля и кнопки. Больше — мягче, меньше — строже.",
                                "How rounded cards, messages, fields and buttons look. More means softer, less means sharper."
                            )}
                        </p>
                    <div className="field">
                        <label>
                            {t("Скругления", "Corner radius")}: {Math.round(personalization.radius)} px
                        </label>
                        <input
                            className="range"
                            type="range"
                            min={0}
                            max={28}
                            step={1}
                            value={personalization.radius}
                            onChange={(e) => updatePersonalization({ radius: Number(e.target.value) })}
                        />
                        <div className="radius-presets">
                            {[0, 8, 16, 24].map((value) => (
                                <button
                                    key={value}
                                    className={`chip${Math.round(personalization.radius) === value ? " active" : ""}`}
                                    onClick={() => updatePersonalization({ radius: value })}
                                >
                                    {value === 0 ? t("Острые", "Sharp") : `${value} px`}
                                </button>
                            ))}
                        </div>
                    </div>

                    </div>
                    <div className="settings-group">
                        <h3 className="settings-group-title">{t("Слова статусов", "Status words")}</h3>
                        <p className="form-hint">
                            {t(
                                "Чем заменить «в сети» и «был(а)». Пиши что угодно — эти слова будут показываться только у тебя.",
                                "What to show instead of “online” and “last seen”. Type anything — these words are shown only in your client."
                            )}
                        </p>
                        <div className="field">
                            <label>{t("Вместо «В сети»", "Instead of “Online”")}</label>
                        <input
                            className="input"
                            maxLength={40}
                            placeholder={t("В сети", "Online")}
                            value={personalization.onlineLabel}
                            onChange={(e) => updatePersonalization({ onlineLabel: e.target.value.slice(0, 40) })}
                        />
                        </div>
                        <div className="field">
                            <label>{t("Вместо «Был(а)»", "Instead of “Last seen”")}</label>
                        <input
                            className="input"
                            maxLength={40}
                            placeholder={t("Был(а)", "Last seen")}
                            value={personalization.awayLabel}
                            onChange={(e) => updatePersonalization({ awayLabel: e.target.value.slice(0, 40) })}
                        />
                        </div>
                    </div>

                    <div className="settings-group">
                        <h3 className="settings-group-title">{t("Фон приложения", "App background")}</h3>
                        <p className="form-hint">
                            {t(
                                "Один фон для всего приложения: чаты, настройки, профиль. Обычный, в цвет акцента или своя картинка.",
                                "One background for the whole app: chats, settings, profile. Plain, accent-tinted or your own picture."
                            )}
                        </p>
                        <div className="wallpapers">
                            <button
                                className={`wallpaper-item${
                                    personalization.wallpaper === "default" ? " active" : ""
                                }`}
                                style={{
                                    background:
                                        "repeating-linear-gradient(45deg, var(--surface) 0, var(--surface) 4px, var(--surface-high) 4px, var(--surface-high) 8px)",
                                }}
                                onClick={() => updatePersonalization({ wallpaper: "default", customWallpaper: "" })}
                            >
                                <span>{t("Обычный", "Plain")}</span>
                            </button>
                            <button
                                className={`wallpaper-item${
                                    personalization.wallpaper === "accent" ? " active" : ""
                                }`}
                                style={{
                                    background: `linear-gradient(135deg, ${personalization.accent}66, ${personalization.accent}1f 45%, var(--surface))`,
                                }}
                                onClick={() => updatePersonalization({ wallpaper: "accent", customWallpaper: "" })}
                            >
                                <span>{t("В цвет акцента", "Accent tint")}</span>
                            </button>
                            {personalization.wallpaper === "custom" && personalization.customWallpaper && (
                                <button
                                    className="wallpaper-item active"
                                    style={{
                                        backgroundImage: `url(${personalization.customWallpaper})`,
                                        backgroundSize: "cover",
                                        backgroundPosition: "center",
                                    }}
                                    onClick={() => wallpaperInput.current?.click()}
                                >
                                    <span>{t("Свои обои", "Custom")}</span>
                                </button>
                            )}
                        </div>
                        <input
                            ref={wallpaperInput}
                            type="file"
                            accept="image/*"
                            hidden
                            onChange={(e) => void onWallpaper(e.target.files?.[0])}
                        />
                        <button className="wallpaper-upload" onClick={() => wallpaperInput.current?.click()}>
                            <Icon name="image" size={15} />{" "}
                            {personalization.wallpaper === "custom" && personalization.customWallpaper
                                ? t("Заменить свою картинку", "Replace custom picture")
                                : t("Загрузить свою картинку", "Upload custom picture")}
                        </button>
                    </div>

                    <div className="settings-group">
                        <h3 className="settings-group-title">{t("Снег", "Snow")}</h3>
                        <p className="form-hint">
                            {t(
                                "Новогодний снег идёт с 25 декабря по 5 января. Его можно выключить — снежинки не мешают нажимать на кнопки.",
                                "New Year snow falls from December 25 to January 5. You can turn it off — flakes never block clicks."
                            )}
                        </p>
                        <div className="theme-toggle">
                            <button
                                className={personalization.snow ? "active" : ""}
                                onClick={() => updatePersonalization({ snow: true })}
                            >
                                {t("Включён", "On")}
                            </button>
                            <button
                                className={!personalization.snow ? "active" : ""}
                                onClick={() => updatePersonalization({ snow: false })}
                            >
                                {t("Выключен", "Off")}
                            </button>
                        </div>
                    </div>

                    <button
                        className="btn btn-outline btn-sm"
                        onClick={() =>
                            updatePersonalization({
                                accent: "#ff2d6f",
                                wallpaper: "default",
                                customWallpaper: "",
                                theme: "dark",
                                radius: 16,
                                onlineLabel: "",
                                awayLabel: "",
                            })
                        }
                    >
                        {t("Сбросить оформление", "Reset appearance")}
                    </button>
                </>
            )}

            {tab === "sessions" && (
                <>
                    <p className="form-hint">
                        Устройства и приложения, где выполнен вход в ваш аккаунт. Если видите незнакомую сессию —
                        завершите её.
                    </p>
                    {sessionsLoading && sessions.length === 0 ? (
                        <p className="form-hint">Загрузка…</p>
                    ) : (
                        <div className="server-list">
                            {sessions.map((session) => (
                                <div key={session.id} className={`server-item${session.current ? " active" : ""}`}>
                                    <span className="ico" style={{ color: "var(--text-secondary)" }}>
                                        <Icon name="server" size={18} />
                                    </span>
                                    <span className="info">
                                        <span className="name">
                                            {sessionPlatformLabel(session.platform)}
                                            {session.current ? " · это устройство" : ""}
                                        </span>
                                        <span className="addr">
                                            {session.ip ? `${session.ip} · ` : ""}
                                            активна {formatSessionTime(session.last_seen)}
                                        </span>
                                    </span>
                                    {!session.current && (
                                        <button
                                            className="icon-btn sm danger"
                                            onClick={() => void revokeSession(session.id)}
                                            aria-label="Завершить сессию"
                                        >
                                            <Icon name="logout" size={15} />
                                        </button>
                                    )}
                                </div>
                            ))}
                            {!sessionsLoading && sessions.length === 0 && (
                                <p className="form-hint">Активных сессий не найдено.</p>
                            )}
                        </div>
                    )}
                    <button
                        className="btn btn-outline btn-sm"
                        disabled={!sessions.some((s) => !s.current)}
                        onClick={() => void revokeOtherSessions()}
                    >
                        <Icon name="logout" size={15} /> Выйти на всех других устройствах
                    </button>
                </>
            )}

            {tab === "servers" && (
                <>
                    <div className="server-list">
                        {servers.map((server) => (
                            <div
                                key={server.id}
                                className={`server-item${server.id === activeServerId ? " active" : ""}`}
                                onClick={() => void selectServer(server.id).then(onClose)}
                                role="button"
                                tabIndex={0}
                            >
                                <span className="ico" style={{ color: "var(--text-secondary)" }}>
                                    <Icon name="server" size={18} />
                                </span>
                                <span className="info">
                                    <span className="name">{server.address.replace(/^https?:\/\//, "")}</span>
                                    <span className="addr">
                                        {server.id === activeServerId ? "Активный" : "Переключиться"}
                                        {server.account ? ` · @${server.account.user.username}` : ""}
                                    </span>
                                </span>
                                {server.id !== activeServerId && (
                                    <button
                                        className="icon-btn sm danger"
                                        onClick={async (e) => {
                                            e.stopPropagation();
                                            try {
                                                await removeServer(server.id);
                                            } catch {
                                                useStore.getState().toast("Нельзя удалить последний сервер", "error");
                                            }
                                        }}
                                        aria-label="Удалить сервер"
                                    >
                                        <Icon name="trash" size={15} />
                                    </button>
                                )}
                            </div>
                        ))}
                    </div>
                    <button className="btn btn-outline btn-sm" onClick={() => setAddServerOpen(true)}>
                        <Icon name="plus" size={15} /> Добавить сервер
                    </button>
                    <p className="form-hint">
                        Flash поддерживает несколько серверов. Аккаунты и чаты на каждом сервере независимы.
                    </p>
                </>
            )}

            {tab === "desktop" && desktop && (
                <>
                    <p className="form-hint">Эти настройки действуют только в приложении Flash для Windows.</p>
                    {!desktopSettings ? (
                        <p className="form-hint">Загрузка…</p>
                    ) : (
                        <>
                            <label className="settings-row" style={{ cursor: "pointer" }}>
                                <span>
                                    <span className="label">Запускать при входе в Windows</span>
                                    <span className="sub">Приложение будет стартовать вместе с системой</span>
                                </span>
                                <input
                                    type="checkbox"
                                    checked={desktopSettings.launch_at_login}
                                    onChange={(e) => void patchDesktop({ launch_at_login: e.target.checked })}
                                    style={{ width: 18, height: 18, accentColor: "var(--accent)" }}
                                />
                            </label>
                            <label className="settings-row" style={{ cursor: "pointer", opacity: desktopSettings.launch_at_login ? 1 : 0.55 }}>
                                <span>
                                    <span className="label">Запускать свёрнутым в трей</span>
                                    <span className="sub">Окно не появится сразу, приложение будет ждать в трее</span>
                                </span>
                                <input
                                    type="checkbox"
                                    checked={desktopSettings.start_minimized}
                                    disabled={!desktopSettings.launch_at_login}
                                    onChange={(e) => void patchDesktop({ start_minimized: e.target.checked })}
                                    style={{ width: 18, height: 18, accentColor: "var(--accent)" }}
                                />
                            </label>
                            <label className="settings-row" style={{ cursor: "pointer" }}>
                                <span>
                                    <span className="label">Сворачивать в трей при закрытии</span>
                                    <span className="sub">Крестик прячет окно, приложение продолжает работать. Выход — через меню в трее</span>
                                </span>
                                <input
                                    type="checkbox"
                                    checked={desktopSettings.close_to_tray}
                                    onChange={(e) => void patchDesktop({ close_to_tray: e.target.checked })}
                                    style={{ width: 18, height: 18, accentColor: "var(--accent)" }}
                                />
                            </label>
                            <label className="settings-row" style={{ cursor: "pointer" }}>
                                <span>
                                    <span className="label">Уведомления о сообщениях</span>
                                    <span className="sub">Показывать системные уведомления, когда окно не в фокусе</span>
                                </span>
                                <input
                                    type="checkbox"
                                    checked={desktopSettings.notifications}
                                    onChange={(e) => void patchDesktop({ notifications: e.target.checked })}
                                    style={{ width: 18, height: 18, accentColor: "var(--accent)" }}
                                />
                            </label>
                            <label className="settings-row" style={{ cursor: "pointer" }}>
                                <span>
                                    <span className="label">Рамка окна под стиль приложения</span>
                                    <span className="sub">Цвет и светлая/тёмная тема заголовка следуют за оформлением из вкладки «Оформление»</span>
                                </span>
                                <input
                                    type="checkbox"
                                    checked={desktopSettings.frame_follows_theme}
                                    onChange={(e) => void patchDesktop({ frame_follows_theme: e.target.checked })}
                                    style={{ width: 18, height: 18, accentColor: "var(--accent)" }}
                                />
                            </label>
                        </>
                    )}
                </>
            )}

            {tab === "about" && (
                <div className="about-box">
                    <div className="brand" style={{ fontSize: 22 }}>
                        <BrandLogo size={42} />
                        Flash Messenger
                    </div>
                    <span>Версия 1.0</span>
                    <span>Открытый мессенджер. Без рекламы и трекеров.</span>
                    <hr className="divider" />
                    <div className="danger-zone">
                        <h5>Опасная зона</h5>
                        <p className="form-hint" style={{ margin: 0 }}>
                            Удаление аккаунта необратимо: сообщения и участие в чатах будут удалены с сервера.
                        </p>
                        <button
                            className="btn btn-danger btn-sm"
                            onClick={async () => {
                                if (!window.confirm("Удалить аккаунт навсегда? Это нельзя отменить.")) return;
                                try {
                                    await api("/api/account", { method: "DELETE" });
                                    localStorage.clear();
                                    window.location.reload();
                                } catch (e) {
                                    useStore.getState().toast(translateError((e as Error).message), "error");
                                }
                            }}
                        >
                            Удалить аккаунт
                        </button>
                        <button
                            className="btn btn-outline btn-sm"
                            onClick={() => {
                                if (!window.confirm("Сбросить все серверы и настройки на этом устройстве?")) return;
                                localStorage.clear();
                                window.location.reload();
                            }}
                        >
                            Сбросить локальные данные
                        </button>
                    </div>
                </div>
            )}
                        </div>
                    </div>
                </div>
            </div>

            {addServerOpen && (
                <AddServerModal
                    onClose={() => setAddServerOpen(false)}
                    onAdded={() => {
                        setAddServerOpen(false);
                        onClose();
                    }}
                />
            )}
        </>
    );
}

function AddServerModal({ onClose, onAdded }: { onClose: () => void; onAdded: () => void }) {
    const [address, setAddress] = useState("");
    const [password, setPassword] = useState("");
    const [error, setError] = useState("");
    const [busy, setBusy] = useState(false);

    return (
        <Modal
            title="Новый сервер"
            onClose={onClose}
            footer={
                <>
                    <button className="btn btn-ghost" onClick={onClose}>
                        Отмена
                    </button>
                    <button
                        className="btn btn-primary"
                        disabled={busy}
                        onClick={async () => {
                            setBusy(true);
                            setError("");
                            try {
                                await addServer(address, password);
                                onAdded();
                            } catch (e) {
                                setError(translateError((e as Error).message));
                            } finally {
                                setBusy(false);
                            }
                        }}
                    >
                        Подключиться
                    </button>
                </>
            }
        >
            <div className="field">
                <label>Адрес</label>
                <input
                    className="input"
                    placeholder="https://flash.example.com"
                    value={address}
                    onChange={(e) => setAddress(e.target.value)}
                    autoFocus
                />
            </div>
            <div className="field">
                <label>Пароль сервера</label>
                <input
                    className="input"
                    type="password"
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    placeholder="Если требуется"
                />
            </div>
            <p className="form-error">{error}</p>
        </Modal>
    );
}
