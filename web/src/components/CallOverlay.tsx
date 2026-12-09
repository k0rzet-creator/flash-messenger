import { useEffect, useRef, useState } from "react";
import { useStore } from "../store";
import { Icon } from "./Icons";
import { Avatar } from "./ui";
import {
    acceptCall,
    callLabel,
    declineCall,
    getCallMedia,
    hangUp,
    maximizeCall,
    minimizeCall,
    peerDisplayName,
    subscribeCallMedia,
    toggleCamera,
    toggleMute,
} from "../lib/calls";

function useTimer(startedAt: number, active: boolean) {
    const [, force] = useState(0);
    useEffect(() => {
        if (!active) return;
        const id = window.setInterval(() => force((n) => n + 1), 1000);
        return () => clearInterval(id);
    }, [active]);
    if (!startedAt) return "00:00";
    const total = Math.max(0, Math.floor((Date.now() - startedAt) / 1000));
    const mm = String(Math.floor(total / 60)).padStart(2, "0");
    const ss = String(total % 60).padStart(2, "0");
    return `${mm}:${ss}`;
}

export function CallOverlay() {
    const call = useStore((s) => s.call);
    const localRef = useRef<HTMLVideoElement>(null);
    const remoteRef = useRef<HTMLVideoElement>(null);
    const [, force] = useState(0);
    const timer = useTimer(call.startedAt, call.phase === "active");

    useEffect(() => subscribeCallMedia(() => force((n) => n + 1)), []);

    useEffect(() => {
        const { local, remote } = getCallMedia();
        if (localRef.current) localRef.current.srcObject = local;
        if (remoteRef.current) remoteRef.current.srcObject = remote;
    }, [call.phase, call.minimized, call.cameraOff]);

    if (call.phase === "idle") return null;

    const { local, remote } = getCallMedia();
    const name = peerDisplayName(call);

    if (call.phase === "ended" || call.minimized) {
        return (
            <button className="call-minimized" onClick={maximizeCall} title="Вернуться к звонку">
                <span className="dot" />
                <span className="txt">{call.phase === "ended" ? call.reason || "Звонок завершён" : `${name} · ${timer}`}</span>
                {call.phase !== "ended" && (
                    <span
                        role="button"
                        tabIndex={0}
                        className="icon-btn sm"
                        onClick={(e) => {
                            e.stopPropagation();
                            hangUp();
                        }}
                        aria-label="Завершить"
                    >
                        <Icon name="phoneOff" size={15} />
                    </span>
                )}
            </button>
        );
    }

    const ringing = call.phase === "ringing-in" || call.phase === "ringing-out";
    const label = call.phase === "active" ? timer : callLabel(call);

    return (
        <div className={`call-overlay${call.isVideo ? " video" : ""}`}>
            <div className="call-top">
                <div className="call-peer">
                    <Avatar user={call.peer} size="sm" />
                    <span style={{ minWidth: 0 }}>
                        <div className="name">{name}</div>
                        <div className="state">
                            {call.phase === "active" ? timer : call.phase === "connecting" ? "Соединяем…" : label}
                        </div>
                    </span>
                </div>
                <button className="call-btn" style={{ width: 40, height: 40 }} onClick={minimizeCall} title="Свернуть">
                    <Icon name="arrowDown" size={18} />
                </button>
            </div>

            <div className="call-stage">
                {call.isVideo && remote ? (
                    <video ref={remoteRef} className="call-remote" autoPlay playsInline />
                ) : (
                    <div className="call-placeholder">
                        <Avatar user={call.peer} size="xl" />
                        <div className="nm">{name}</div>
                        <div className="hint">
                            {ringing
                                ? call.isCaller
                                    ? "Звоним…"
                                    : call.isVideo
                                      ? "Входящий видеозвонок"
                                      : "Входящий звонок"
                                : call.phase === "connecting"
                                  ? "Соединяем…"
                                  : timer}
                        </div>
                    </div>
                )}
                {call.isVideo && local && !call.cameraOff && (
                    <video ref={localRef} className="call-local" autoPlay playsInline muted />
                )}
            </div>

            <div className="call-bottom">
                {call.phase === "ringing-in" ? (
                    <>
                        <button className="call-btn decline" onClick={declineCall} aria-label="Отклонить">
                            <Icon name="phoneOff" size={24} />
                        </button>
                        <button className="call-btn accept" onClick={() => void acceptCall()} aria-label="Принять">
                            <Icon name={call.isVideo ? "video" : "phone"} size={24} />
                        </button>
                    </>
                ) : (
                    <>
                        <button
                            className={`call-btn${call.muted ? " muted" : ""}`}
                            onClick={toggleMute}
                            disabled={call.phase !== "active"}
                            aria-label={call.muted ? "Включить микрофон" : "Выключить микрофон"}
                        >
                            <Icon name={call.muted ? "micOff" : "mic"} size={23} />
                        </button>
                        {call.isVideo && (
                            <button
                                className={`call-btn${call.cameraOff ? " muted" : ""}`}
                                onClick={toggleCamera}
                                disabled={call.phase !== "active"}
                                aria-label={call.cameraOff ? "Включить камеру" : "Выключить камеру"}
                            >
                                <Icon name={call.cameraOff ? "videoOff" : "video"} size={23} />
                            </button>
                        )}
                        <button className="call-btn end" onClick={hangUp} aria-label="Завершить">
                            <Icon name="phoneOff" size={24} />
                        </button>
                    </>
                )}
            </div>
        </div>
    );
}
