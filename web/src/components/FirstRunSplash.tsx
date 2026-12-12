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
                <svg viewBox="0 0 64 64" width="56" height="56" aria-hidden fill="none">
                    <path
                        d="M36 4 14 35h13l-3 25 24-32H35z"
                        stroke="rgba(255,255,255,0.92)"
                        strokeWidth="3"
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
