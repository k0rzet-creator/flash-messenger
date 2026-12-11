import { useEffect, useRef, useState } from "react";
import type { Chat, ChatMember, DecryptedMessage } from "../types";
import { useStore } from "../store";
import { useUi } from "../uiStore";
import { Icon } from "./Icons";
import { Avatar } from "./ui";
import { StickerImage } from "./StickerPicker";
import { UserName } from "./UserName";
import { fetchFileMeta, downloadUrl, formatBytes } from "../lib/files";
import { formatTime } from "../lib/format";
import { reactToMessage, resolveReply } from "../lib/chats";

function useMediaMeta(fileId?: string | null) {
    const [meta, setMeta] = useState<{ url: string; mime: string; size: number } | null>(null);
    const [failed, setFailed] = useState(false);
    useEffect(() => {
        let alive = true;
        if (!fileId) return;
        setMeta(null);
        setFailed(false);
        fetchFileMeta(fileId)
            .then((m) => alive && setMeta(m))
            .catch(() => alive && setFailed(true));
        return () => {
            alive = false;
        };
    }, [fileId]);
    return { meta, failed };
}

function formatDuration(seconds: number) {
    const value = Math.max(0, Math.round(seconds));
    return `${Math.floor(value / 60)}:${String(value % 60).padStart(2, "0")}`;
}

const WAVE_HEIGHTS = [6, 12, 18, 10, 22, 14, 8, 20, 16, 24, 12, 18, 9, 21, 15, 11, 19, 13, 7, 17];

function VoiceContent({ message }: { message: DecryptedMessage }) {
    const { meta, failed } = useMediaMeta(message.file_id);
    const audio = useRef<HTMLAudioElement>(null);
    const [playing, setPlaying] = useState(false);
    const [progress, setProgress] = useState(0);
    const [elapsed, setElapsed] = useState(0);
    const total = Number(message.duration || 0) / 1000;

    if (failed) {
        return (
            <div className="voice-note failed">
                <Icon name="volumeOff" size={18} />
                <span>Голосовое сообщение недоступно</span>
            </div>
        );
    }
    if (!meta) return <div className="skeleton" style={{ width: 220, height: 46, borderRadius: 16, marginBottom: 4 }} />;

    return (
        <div className={`voice-note${playing ? " playing" : ""}`}>
            <audio
                ref={audio}
                src={meta.url}
                preload="metadata"
                onPlay={() => setPlaying(true)}
                onPause={() => setPlaying(false)}
                onEnded={() => {
                    setPlaying(false);
                    setProgress(0);
                    setElapsed(0);
                }}
                onTimeUpdate={(e) => {
                    const el = e.currentTarget;
                    if (el.duration && Number.isFinite(el.duration)) {
                        setProgress(el.currentTime / el.duration);
                        setElapsed(el.currentTime);
                    }
                }}
            />
            <button
                className="voice-play"
                onClick={() => {
                    const el = audio.current;
                    if (!el) return;
                    if (el.paused) void el.play().catch(() => undefined);
                    else el.pause();
                }}
                aria-label={playing ? "Пауза" : "Воспроизвести"}
            >
                <Icon name={playing ? "pause" : "play"} size={16} />
            </button>
            <span className="voice-wave" aria-hidden>
                {WAVE_HEIGHTS.map((height, index) => (
                    <span
                        key={index}
                        style={{
                            height,
                            opacity: index / WAVE_HEIGHTS.length <= progress ? 1 : 0.35,
                        }}
                    />
                ))}
            </span>
            <span className="voice-time">{formatDuration(elapsed || total)}</span>
        </div>
    );
}

function VideoNoteContent({ message }: { message: DecryptedMessage }) {
    const { meta, failed } = useMediaMeta(message.file_id);
    const video = useRef<HTMLVideoElement>(null);
    const [muted, setMuted] = useState(true);

    if (failed) {
        return (
            <div className="video-note failed">
                <Icon name="video" size={20} />
                <span>Видеосообщение недоступно</span>
            </div>
        );
    }
    if (!meta) return <div className="skeleton video-note" style={{ width: 220, height: 220 }} />;

    return (
        <div className="video-note-wrap">
            <video
                ref={video}
                className="video-note"
                src={meta.url}
                autoPlay
                loop
                muted={muted}
                playsInline
                preload="metadata"
                onClick={(e) => {
                    e.stopPropagation();
                    const el = video.current;
                    if (!el) return;
                    if (el.paused) void el.play().catch(() => undefined);
                    else el.pause();
                    setMuted((v) => !v);
                }}
            />
            <span className="video-note-badge">
                <Icon name={muted ? "volumeOff" : "volume"} size={13} />
                {message.duration ? formatDuration(Number(message.duration) / 1000) : ""}
            </span>
        </div>
    );
}

function FileContent({ message }: { message: DecryptedMessage }) {
    const [meta, setMeta] = useState<{ url: string; mime: string; size: number } | null>(null);
    const [failed, setFailed] = useState(false);
    const openMedia = useUi((s) => s.openMedia);

    useEffect(() => {
        let alive = true;
        if (!message.file_id) return;
        fetchFileMeta(message.file_id)
            .then((m) => alive && setMeta(m))
            .catch(() => alive && setFailed(true));
        return () => {
            alive = false;
        };
    }, [message.file_id]);

    if (failed)
        return (
            <div className="file-card">
                <span className="file-card-icon">
                    <Icon name="file" size={18} />
                </span>
                <span className="file-card-body">
                    <span className="file-card-name">Файл недоступен</span>
                    <span className="file-card-sub">Не удалось загрузить</span>
                </span>
            </div>
        );

    if (!meta) return <div className="skeleton" style={{ width: 200, height: 120, borderRadius: 10, marginBottom: 4 }} />;

    if (meta.mime.startsWith("image/")) {
        return (
            <img
                className="file-media"
                src={meta.url}
                alt="Изображение"
                loading="lazy"
                onClick={(e) => {
                    e.stopPropagation();
                    openMedia({
                        url: meta.url,
                        kind: "image",
                        messageId: message.id,
                        name: message.sender_username,
                    });
                }}
            />
        );
    }

    if (meta.mime.startsWith("video/")) {
        return (
            <video
                className="file-media"
                src={meta.url}
                controls
                preload="metadata"
                onClick={(e) => e.stopPropagation()}
            />
        );
    }

    if (meta.mime.startsWith("audio/")) {
        return <audio className="file-audio" src={meta.url} controls onClick={(e) => e.stopPropagation()} />;
    }

    return (
        <div className="file-card" onClick={() => downloadUrl(meta.url, "file")}>
            <span className="file-card-icon">
                <Icon name="file" size={18} />
            </span>
            <span className="file-card-body">
                <span className="file-card-name">Файл</span>
                <span className="file-card-sub">{formatBytes(meta.size)} · нажми, чтобы скачать</span>
            </span>
            <Icon name="download" size={16} />
        </div>
    );
}

function ReplyPreview({ message, onClick }: { message: DecryptedMessage; onClick: () => void }) {
    const local = useStore((s) =>
        s.messages.find((m) => m.id === message.reply_to)
    );
    const [remote, setRemote] = useState<DecryptedMessage | null>(null);

    useEffect(() => {
        let alive = true;
        if (!message.reply_to || local) return;
        resolveReply(message).then((m) => alive && setRemote(m));
        return () => {
            alive = false;
        };
    }, [message.reply_to, local, message]);

    const target = local || remote;
    if (!message.reply_to) return null;
    return (
        <div className="msg-reply" onClick={onClick}>
            {target ? (
                <>
                    <span className="msg-reply-author">
                        {target.sender_id === useStore.getState().user?.id ? (
                            "Ты"
                        ) : (
                            <UserName name={target.sender_username} styleId={target.sender_name_style} />
                        )}
                    </span>
                    <span className="msg-reply-text">
                        {target.kind === "voice"
                            ? "Голосовое сообщение"
                            : target.kind === "video_note"
                              ? "Видеосообщение"
                              : target.text || (target.is_sticker ? "Стикер" : "Файл")}
                    </span>
                </>
            ) : (
                <span className="msg-reply-text" style={{ opacity: 0.65 }}>
                    Сообщение удалено
                </span>
            )}
        </div>
    );
}

function renderText(text: string) {
    const parts = text.split(/(https?:\/\/[^\s]+)/g);
    return parts.map((part, i) => {
        if (!part) return null;
        if (/^https?:\/\//i.test(part)) {
            return (
                <a key={i} href={part} target="_blank" rel="noopener noreferrer" onClick={(e) => e.stopPropagation()}>
                    {part}
                </a>
            );
        }
        return <span key={i}>{part}</span>;
    });
}

export function MessageBubble({
    message,
    chat,
    showAvatar,
    showAuthor,
    member,
    onReply,
    onContextMenu,
}: {
    message: DecryptedMessage;
    chat: Chat;
    showAvatar: boolean;
    showAuthor: boolean;
    member?: ChatMember;
    onReply: (message: DecryptedMessage) => void;
    onContextMenu: (e: React.MouseEvent, message: DecryptedMessage) => void;
}) {
    const user = useStore((s) => s.user);
    const readers = useStore((s) => s.readers);
    const isOut = message.sender_id === user?.id;
    const isSticker = Boolean(message.is_sticker);
    const read = readers.some((r) => r.user_id !== user?.id && r.last_read_at > message.created_at);
    const myReactions = (message.reactions || []).filter((r) => r.users.includes(user?.id || ""));

    return (
        <div
            className={`msg-row ${isOut ? "out" : "in"}${isSticker ? " sticker-row" : ""}`}
            data-msg-id={message.id}
        >
            {showAuthor && !isOut && (
                <div className="msg-author">
                    <UserName
                        name={member?.display_name || message.sender_username}
                        styleId={member?.name_style || message.sender_name_style}
                    />
                </div>
            )}
            <div className="msg-line">
                {showAvatar && !isOut && (
                    <span className="msg-avatar">
                        <Avatar
                            user={member || { username: message.sender_username, display_name: message.sender_username }}
                            size="sm"
                        />
                    </span>
                )}
                <div
                    className={`msg-bubble${isSticker ? " sticker" : ""}${message.kind === "video_note" ? " video-note-bubble" : ""}`}
                    onDoubleClick={() => onReply(message)}
                    onContextMenu={(e) => {
                        e.preventDefault();
                        onContextMenu(e, message);
                    }}
                >
                    <ReplyPreview
                        message={message}
                        onClick={() => {
                            const el = document.querySelector(`[data-msg-id="${message.reply_to}"]`);
                            el?.scrollIntoView({ behavior: "smooth", block: "center" });
                            el?.classList.remove("msg-highlight");
                            void (el as HTMLElement)?.offsetWidth;
                            el?.classList.add("msg-highlight");
                        }}
                    />

                    {isSticker && message.file_id ? (
                        <div
                            onClick={(e) => {
                                e.stopPropagation();
                                window.dispatchEvent(new CustomEvent("flash:open-pack", { detail: message.file_id }));
                            }}
                        >
                            <StickerImage fileId={message.file_id} className="sticker-image" />
                        </div>
                    ) : null}

                    {message.kind === "voice" && message.file_id ? (
                        <VoiceContent message={message} />
                    ) : message.kind === "video_note" && message.file_id ? (
                        <VideoNoteContent message={message} />
                    ) : !isSticker && message.file_id ? (
                        <FileContent message={message} />
                    ) : null}

                    {message.text && <div className="msg-text">{renderText(message.text)}</div>}

                    <div className="msg-time">
                        {message.edited ? <span className="edited">изм. </span> : null}
                        <span>{formatTime(message.created_at)}</span>
                        {isOut && (
                            <span className={`msg-tick${read ? " read" : ""}`}>
                                {read ? "✓✓" : message.pending ? "…" : "✓"}
                            </span>
                        )}
                    </div>

                    {!!(message.reactions || []).length && (
                        <div className="reactions">
                            {(message.reactions || []).map((reaction) => {
                                const mine = reaction.users.includes(user?.id || "");
                                return (
                                    <button
                                        key={reaction.emoji}
                                        className={`reaction${mine ? " mine" : ""}`}
                                        onClick={(e) => {
                                            e.stopPropagation();
                                            void reactToMessage(message.id, mine ? "" : reaction.emoji).catch(() => undefined);
                                        }}
                                    >
                                        {reaction.emoji} <small>{reaction.count}</small>
                                    </button>
                                );
                            })}
                        </div>
                    )}
                </div>
            </div>
            {myReactions.length > 0 && <span className="sr-only">Твои реакции: {myReactions.map((r) => r.emoji).join(" ")}</span>}
        </div>
    );
}
