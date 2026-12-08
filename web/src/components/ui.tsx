import { useEffect, useState, type ReactNode } from "react";
import type { User } from "../types";
import { serverAsset } from "../lib/files";
import { Icon } from "./Icons";
import { useStore } from "../store";
import type { Toast } from "../types";

/* ---------------- avatar ---------------- */

export function Avatar({
    user,
    name,
    size = "md",
    online,
    className = "",
}: {
    user?: Partial<User> | null;
    name?: string;
    size?: "xs" | "sm" | "md" | "lg" | "xl";
    online?: boolean;
    className?: string;
}) {
    const label = user?.display_name || user?.username || name || "?";
    const src = serverAsset(user?.avatar_url);
    return (
        <span className={`avatar-wrap ${className}`}>
            <span className={`avatar ${size}`}>
                {src ? <img src={src} alt="" loading="lazy" /> : (label[0] || "?").toUpperCase()}
            </span>
            {online ? <span className="online-dot" /> : null}
        </span>
    );
}

/* ---------------- modal ---------------- */

export function Modal({
    title,
    onClose,
    children,
    footer,
    wide,
}: {
    title?: ReactNode;
    onClose: () => void;
    children: ReactNode;
    footer?: ReactNode;
    wide?: boolean;
}) {
    useEffect(() => {
        const onKey = (e: KeyboardEvent) => {
            if (e.key === "Escape") onClose();
        };
        window.addEventListener("keydown", onKey);
        return () => window.removeEventListener("keydown", onKey);
    }, [onClose]);

    return (
        <div className="overlay" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
            <div className={`modal${wide ? " wide" : ""}`} role="dialog" aria-modal="true">
                {title !== undefined && (
                    <div className="modal-head">
                        <h3>{title}</h3>
                        <button className="icon-btn sm" onClick={onClose} aria-label="Закрыть">
                            <Icon name="x" size={18} />
                        </button>
                    </div>
                )}
                <div className={`modal-body${title === undefined ? " flush" : ""}`}>{children}</div>
                {footer && <div className="modal-foot">{footer}</div>}
            </div>
        </div>
    );
}

/* ---------------- bottom sheet ---------------- */

export function Sheet({
    title,
    onClose,
    children,
}: {
    title?: ReactNode;
    onClose: () => void;
    children: ReactNode;
}) {
    useEffect(() => {
        const onKey = (e: KeyboardEvent) => {
            if (e.key === "Escape") onClose();
        };
        window.addEventListener("keydown", onKey);
        return () => window.removeEventListener("keydown", onKey);
    }, [onClose]);

    return (
        <div className="sheet-backdrop" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
            <div className="sheet" role="dialog" aria-modal="true">
                <div className="sheet-handle" />
                {title !== undefined && (
                    <div className="sheet-head">
                        <h3>{title}</h3>
                        <button className="icon-btn sm" onClick={onClose} aria-label="Закрыть">
                            <Icon name="x" size={17} />
                        </button>
                    </div>
                )}
                <div className="sheet-body">{children}</div>
            </div>
        </div>
    );
}

/* ---------------- dropdown menu ---------------- */

export interface MenuEntry {
    label: string;
    icon?: string;
    danger?: boolean;
    onClick: () => void;
}

export function ContextMenu({
    x,
    y,
    items,
    onClose,
}: {
    x: number;
    y: number;
    items: MenuEntry[];
    onClose: () => void;
}) {
    useEffect(() => {
        const close = () => onClose();
        const key = (e: KeyboardEvent) => e.key === "Escape" && onClose();
        window.addEventListener("click", close);
        window.addEventListener("scroll", close, true);
        window.addEventListener("keydown", key);
        return () => {
            window.removeEventListener("click", close);
            window.removeEventListener("scroll", close, true);
            window.removeEventListener("keydown", key);
        };
    }, [onClose]);

    const width = 210;
    const left = Math.min(x, window.innerWidth - width - 8);
    const height = items.length * 38 + 12;
    const top = Math.min(y, window.innerHeight - height - 8);

    return (
        <div className="menu" style={{ left, top }} onClick={(e) => e.stopPropagation()}>
            {items.map((item) => (
                <button
                    key={item.label}
                    className={`menu-item${item.danger ? " danger" : ""}`}
                    onClick={() => {
                        onClose();
                        item.onClick();
                    }}
                >
                    {item.icon && <Icon name={item.icon} size={16} />}
                    {item.label}
                </button>
            ))}
        </div>
    );
}

export function useContextMenu() {
    const [menu, setMenu] = useState<{ x: number; y: number; items: MenuEntry[] } | null>(null);
    const close = () => setMenu(null);
    return {
        menu,
        close,
        open: (event: { clientX: number; clientY: number }, items: MenuEntry[]) =>
            setMenu({ x: event.clientX, y: event.clientY, items }),
    };
}

/* ---------------- toasts ---------------- */

export function Toasts() {
    const toasts = useStore((s) => s.toasts);
    if (!toasts.length) return null;
    return (
        <div className="toast-stack" aria-live="polite">
            {toasts.map((t: Toast) => (
                <div key={t.id} className={`toast ${t.kind}`}>
                    {t.text}
                </div>
            ))}
        </div>
    );
}

/* ---------------- misc ---------------- */

export function ConnectionBadge() {
    const status = useStore((s) => s.wsStatus);
    const label =
        status === "online" ? "в сети" : status === "connecting" ? "подключение" : status === "offline" ? "офлайн" : "нет связи";
    return (
        <span className={`connection ${status}`}>
            <span className="dot" />
            {label}
        </span>
    );
}

export function Spinner({ size = 20 }: { size?: number }) {
    return (
        <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-label="Загрузка">
            <circle cx="12" cy="12" r="9" stroke="currentColor" strokeOpacity="0.18" strokeWidth="3" />
            <path
                d="M21 12a9 9 0 0 0-9-9"
                stroke="currentColor"
                strokeWidth="3"
                strokeLinecap="round"
                style={{ transformOrigin: "12px 12px", animation: "spin 0.8s linear infinite" }}
            />
            <style>{`@keyframes spin{to{transform:rotate(360deg)}}`}</style>
        </svg>
    );
}

export function EmptyState({
    icon = "smile",
    title,
    text,
    action,
}: {
    icon?: string;
    title?: string;
    text?: string;
    action?: ReactNode;
}) {
    return (
        <div className="list-empty">
            <div className="chat-empty-icon" style={{ width: 64, height: 64, borderRadius: 20 }}>
                <Icon name={icon} size={26} />
            </div>
            {title && <strong>{title}</strong>}
            {text && <span>{text}</span>}
            {action}
        </div>
    );
}

export function ChatSkeleton() {
    return (
        <div className="chat-list" aria-hidden="true">
            {[0, 1, 2, 3, 4].map((i) => (
                <div className="skeleton-tile" key={i}>
                    <div className="skeleton skeleton-avatar" />
                    <div className="skeleton-lines">
                        <div className="skeleton skeleton-line" style={{ width: `${55 + ((i * 13) % 30)}%` }} />
                        <div className="skeleton skeleton-line" style={{ width: `${30 + ((i * 17) % 25)}%` }} />
                    </div>
                </div>
            ))}
        </div>
    );
}
