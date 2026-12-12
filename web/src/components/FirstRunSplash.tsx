import { useEffect, useState } from "react";

const SEEN_KEY = "flash_splash_seen";

/** One-time animated intro shown only on the very first launch. */
export function FirstRunSplash() {
    const [visible, setVisible] = useState(() => {
        try {
            if (new URLSearchParams(window.location.search).has("splash")) return true;
            return !localStorage.getItem(SEEN_KEY);
        } catch {
            return false;
        }
    });
    const [leaving, setLeaving] = useState(false);

    function finish() {
        setLeaving(true);
        window.setTimeout(() => {
            setVisible(false);
            try {
                localStorage.setItem(SEEN_KEY, "1");
            } catch {
                /* ignore */
            }
        }, 420);
    }

    useEffect(() => {
        if (!visible) return;
        const hide = window.setTimeout(() => setLeaving(true), 1700);
        const done = window.setTimeout(() => {
            setVisible(false);
            try {
                localStorage.setItem(SEEN_KEY, "1");
            } catch {
                /* ignore */
            }
        }, 2200);
        return () => {
            window.clearTimeout(hide);
            window.clearTimeout(done);
        };
    }, [visible]);

    if (!visible) return null;
    return (
        <div className={`first-splash${leaving ? " leaving" : ""}`} onClick={finish}>
            <div className="first-splash-glow" />
            <div className="first-splash-bolt">
                <svg viewBox="0 0 64 64" width="64" height="64" aria-hidden>
                    <defs>
                        <linearGradient id="splash-grad" x1="0" y1="0" x2="1" y2="1">
                            <stop offset="0" stopColor="#ffd34d" />
                            <stop offset="0.5" stopColor="#ff2d6f" />
                            <stop offset="1" stopColor="#8b5cf6" />
                        </linearGradient>
                    </defs>
                    <path
                        d="M36 4 12 36h14l-4 24 26-34H34z"
                        fill="url(#splash-grad)"
                        stroke="url(#splash-grad)"
                        strokeWidth="2"
                        strokeLinejoin="round"
                    />
                </svg>
            </div>
            <div className="first-splash-name">Flash</div>
            <div className="first-splash-tag">мгновенные сообщения</div>
            <div className="first-splash-dots">
                <span />
                <span />
                <span />
            </div>
        </div>
    );
}
