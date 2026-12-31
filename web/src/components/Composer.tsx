import { useEffect, useRef, useState } from "react";
import type { Chat, DecryptedMessage } from "../types";
import { useStore } from "../store";
import { Icon } from "./Icons";
import { Sheet } from "./ui";
import { StickerPicker } from "./StickerPicker";
import { sendMessage, sendTyping } from "../lib/chats";
import { translateError } from "../lib/errors";
import { useT } from "../lib/i18n";

type Recording = { mode: "voice" | "video_note"; seconds: number };

export function Composer({
    chat,
    replyTo,
    onCancelReply,
}: {
    chat: Chat;
    replyTo: DecryptedMessage | null;
    onCancelReply: () => void;
}) {
    const t = useT();
    const [text, setText] = useState("");
    const [files, setFiles] = useState<File[]>([]);
    const [sending, setSending] = useState(false);
    const [showAttach, setShowAttach] = useState(false);
    const [showStickers, setShowStickers] = useState(false);
    const textarea = useRef<HTMLTextAreaElement>(null);
    const fileInput = useRef<HTMLInputElement>(null);
    const galleryInput = useRef<HTMLInputElement>(null);
    const cameraInput = useRef<HTMLInputElement>(null);
    const lastTyping = useRef(0);
    const [recording, setRecording] = useState<Recording | null>(null);
    const recordingRef = useRef<{
        mode: "voice" | "video_note";
        recorder: MediaRecorder;
        chunks: BlobPart[];
        startedAt: number;
        stream: MediaStream;
        cancelled: boolean;
    } | null>(null);
    const recordTimer = useRef<number | null>(null);
    const recordLimit = useRef<number | null>(null);
    const videoPreview = useRef<HTMLVideoElement>(null);

    const blocked =
        (chat.type === "channel" && chat.role !== "admin") || chat.is_muted
            ? chat.type === "channel" && chat.role !== "admin"
                ? "Писать в канал могут только админы"
                : "Ты в муте в этом чате"
            : "";

    useEffect(() => {
        const el = textarea.current;
        if (!el) return;
        el.style.height = "auto";
        el.style.height = Math.min(150, el.scrollHeight) + "px";
    }, [text]);

    useEffect(() => {
        setText("");
        setFiles([]);
        setShowStickers(false);
        setShowAttach(false);
    }, [chat.id]);

    function addFiles(list: FileList | null) {
        if (!list) return;
        setFiles((prev) => [...prev, ...Array.from(list)]);
        setShowAttach(false);
    }

    async function send() {
        if (sending || blocked) return;
        if (!text.trim() && files.length === 0) return;
        setSending(true);
        try {
            await sendMessage({
                text: text.trim(),
                files,
                replyTo: replyTo?.id || null,
            });
            setText("");
            setFiles([]);
            onCancelReply();
        } catch (e) {
            useStore.getState().toast(translateError((e as Error).message), "error");
        } finally {
            setSending(false);
        }
    }

    async function sendSticker(fileId: string) {
        try {
            await sendMessage({ stickerFileId: fileId, replyTo: replyTo?.id || null });
            onCancelReply();
        } catch (e) {
            useStore.getState().toast(translateError((e as Error).message), "error");
        }
    }

    function stopRecording(cancel = false) {
        const active = recordingRef.current;
        if (!active) return;
        active.cancelled = cancel;
        if (recordTimer.current) {
            clearInterval(recordTimer.current);
            recordTimer.current = null;
        }
        if (recordLimit.current) {
            clearTimeout(recordLimit.current);
            recordLimit.current = null;
        }
        try {
            active.recorder.stop();
        } catch {
            /* ignore */
        }
    }

    async function startRecording(mode: "voice" | "video_note") {
        if (recordingRef.current) return;
        if (typeof MediaRecorder === "undefined" || !navigator.mediaDevices?.getUserMedia) {
            useStore.getState().toast("Запись не поддерживается этим браузером", "error");
            return;
        }
        try {
            const stream = await navigator.mediaDevices.getUserMedia(
                mode === "voice"
                    ? { audio: { echoCancellation: true, noiseSuppression: true } }
                    : {
                          audio: { echoCancellation: true, noiseSuppression: true },
                          video: { facingMode: "user", width: { ideal: 480 }, height: { ideal: 480 } },
                      }
            );
            const preferred =
                mode === "voice"
                    ? ["audio/webm;codecs=opus", "audio/mp4", "audio/webm"]
                    : ["video/webm;codecs=vp9,opus", "video/webm;codecs=vp8,opus", "video/mp4", "video/webm"];
            const mimeType = preferred.find((type) => MediaRecorder.isTypeSupported(type)) || "";
            const recorder = mimeType ? new MediaRecorder(stream, { mimeType }) : new MediaRecorder(stream);
            const chunks: BlobPart[] = [];
            const startedAt = Date.now();
            const active = { mode, recorder, chunks, startedAt, stream, cancelled: false };
            recordingRef.current = active;

            recorder.ondataavailable = (event) => {
                if (event.data.size) chunks.push(event.data);
            };
            recorder.onstop = () => {
                stream.getTracks().forEach((track) => track.stop());
                recordingRef.current = null;
                setRecording(null);
                if (active.cancelled) return;
                const type = recorder.mimeType || (mode === "voice" ? "audio/webm" : "video/webm");
                const blob = new Blob(chunks, { type });
                if (blob.size < 512) {
                    useStore.getState().toast("Запись слишком короткая", "error");
                    return;
                }
                const ext = type.includes("mp4") ? "mp4" : type.includes("ogg") ? "ogg" : "webm";
                const file = new File([blob], `${mode}-${Date.now()}.${ext}`, { type });
                const duration = Date.now() - startedAt;
                void sendMessage({ files: [file], kind: mode, duration, replyTo: replyTo?.id || null })
                    .then(() => onCancelReply())
                    .catch((e) => useStore.getState().toast(translateError((e as Error).message), "error"));
            };

            setShowAttach(false);
            setShowStickers(false);
            setRecording({ mode, seconds: 0 });
            recorder.start(250);
            recordTimer.current = window.setInterval(() => {
                const current = recordingRef.current;
                if (!current) return;
                setRecording((prev) =>
                    prev ? { ...prev, seconds: Math.floor((Date.now() - current.startedAt) / 1000) } : prev
                );
            }, 250);
            recordLimit.current = window.setTimeout(() => {
                stopRecording(false);
            }, mode === "voice" ? 5 * 60 * 1000 : 60 * 1000);
        } catch (e) {
            useStore.getState().toast(
                (e as Error).name === "NotAllowedError"
                    ? "Нет доступа к камере или микрофону"
                    : "Не удалось начать запись",
                "error"
            );
        }
    }

    useEffect(() => {
        if (recording?.mode === "video_note" && videoPreview.current && recordingRef.current) {
            videoPreview.current.srcObject = recordingRef.current.stream;
        }
    }, [recording?.mode]);

    useEffect(() => {
        return () => {
            if (recordingRef.current) {
                recordingRef.current.cancelled = true;
                try {
                    recordingRef.current.recorder.stop();
                } catch {
                    /* ignore */
                }
                recordingRef.current.stream.getTracks().forEach((track) => track.stop());
            }
            if (recordTimer.current) clearInterval(recordTimer.current);
            if (recordLimit.current) clearTimeout(recordLimit.current);
        };
    }, []);

    function clock(seconds: number) {
        return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
    }

    const canSend = !blocked && (text.trim().length > 0 || files.length > 0);

    return (
        <div className="composer">
            {showStickers && <StickerPicker onPick={sendSticker} onClose={() => setShowStickers(false)} />}

            {recording && recording.mode === "voice" && (
                <div className="record-bar">
                    <span className="record-dot" />
                    <span className="record-time">{clock(recording.seconds)}</span>
                    <span className="record-wave" aria-hidden>
                        {Array.from({ length: 16 }).map((_, index) => (
                            <span key={index} style={{ animationDelay: `${index * 70}ms` }} />
                        ))}
                    </span>
                    <button className="icon-btn sm" onClick={() => stopRecording(true)} aria-label="Отменить запись">
                        <Icon name="x" size={15} />
                    </button>
                    <button className="record-send" onClick={() => stopRecording(false)} aria-label="Отправить запись">
                        <Icon name="send" size={16} />
                    </button>
                </div>
            )}

            {recording && recording.mode === "video_note" && (
                <div className="video-record-overlay">
                    <div className="video-record-frame">
                        <video ref={videoPreview} autoPlay muted playsInline />
                        <span className="record-time">{clock(recording.seconds)}</span>
                        <div className="video-record-actions">
                            <button className="icon-btn" onClick={() => stopRecording(true)} aria-label="Отменить запись">
                                <Icon name="x" size={20} />
                            </button>
                            <button className="record-send big" onClick={() => stopRecording(false)} aria-label="Отправить видео">
                                <Icon name="send" size={20} />
                            </button>
                        </div>
                    </div>
                </div>
            )}

            {replyTo && (
                <div className="reply-bar">
                    <Icon name="reply" size={15} />
                    <span className="who">{replyTo.sender_username}</span>
                    <span className="what">{replyTo.text || (replyTo.is_sticker ? "Стикер" : "Файл")}</span>
                    <button className="icon-btn sm" onClick={onCancelReply} aria-label="Отменить ответ">
                        <Icon name="x" size={14} />
                    </button>
                </div>
            )}

            {files.length > 0 && (
                <div className="pending-files">
                    {files.map((file, index) => (
                        <span className="pending-file" key={`${file.name}-${index}`}>
                            <Icon name="file" size={13} />
                            <span>{file.name}</span>
                            <button
                                onClick={() => setFiles((prev) => prev.filter((_, i) => i !== index))}
                                aria-label="Убрать файл"
                            >
                                <Icon name="x" size={12} />
                            </button>
                        </span>
                    ))}
                </div>
            )}

            <div className="composer-row">
                <div className="composer-box">
                    <button
                        className="icon-btn"
                        onClick={() => setShowAttach(true)}
                        title="Прикрепить"
                        aria-label="Прикрепить"
                        disabled={!!blocked}
                    >
                        <Icon name="paperclip" size={19} />
                    </button>
                    <textarea
                        ref={textarea}
                        rows={1}
                        placeholder={
                            blocked ||
                            (files.length
                                ? t(`Файлов: ${files.length} - Enter, чтобы отправить`, `Files: ${files.length} - Enter to send`)
                                : t("Сообщение", "Message"))
                        }
                        value={text}
                        disabled={!!blocked}
                        onChange={(e) => {
                            setText(e.target.value);
                            const now = Date.now();
                            if (e.target.value && now - lastTyping.current > 1500) {
                                lastTyping.current = now;
                                sendTyping();
                            }
                        }}
                        onKeyDown={(e) => {
                            if (e.key === "Enter" && !e.shiftKey) {
                                e.preventDefault();
                                void send();
                            }
                        }}
                        onPaste={(e) => {
                            const items = e.clipboardData?.items;
                            if (!items) return;
                            const pasted: File[] = [];
                            for (const item of items) {
                                if (item.type.startsWith("image/")) {
                                    const file = item.getAsFile();
                                    if (file) pasted.push(file);
                                }
                            }
                            if (pasted.length) setFiles((prev) => [...prev, ...pasted]);
                        }}
                    />
                    <button
                        className="icon-btn"
                        onClick={() => setShowStickers((v) => !v)}
                        title="Стикеры"
                        aria-label="Стикеры"
                        disabled={!!blocked}
                    >
                        <Icon name="sticker" size={19} />
                    </button>
                </div>
                {canSend || sending ? (
                    <button
                        className="send-btn"
                        onClick={() => void send()}
                        disabled={!canSend || sending}
                        title={t("Отправить", "Send")}
                        aria-label={t("Отправить", "Send")}
                    >
                        <Icon name="send" size={19} />
                    </button>
                ) : recording?.mode === "voice" ? (
                    <button
                        className="send-btn recording"
                        onClick={() => stopRecording(false)}
                        title={t("Отправить голосовое", "Send voice message")}
                        aria-label={t("Отправить голосовое", "Send voice message")}
                    >
                        <Icon name="send" size={19} />
                    </button>
                ) : (
                    <button
                        className="send-btn mic"
                        onClick={() => void startRecording("voice")}
                        disabled={!!blocked}
                        title={t("Голосовое сообщение", "Voice message")}
                        aria-label={t("Голосовое сообщение", "Voice message")}
                    >
                        <Icon name="mic" size={19} />
                    </button>
                )}
            </div>

            <div className="composer-hint">
                {blocked || (sending ? "Отправляем…" : "Enter - отправить · Shift+Enter - новая строка")}
            </div>

            <input
                ref={fileInput}
                type="file"
                multiple
                hidden
                onChange={(e) => {
                    addFiles(e.target.files);
                    e.target.value = "";
                }}
            />
            <input
                ref={galleryInput}
                type="file"
                accept="image/*,video/*"
                multiple
                hidden
                onChange={(e) => {
                    addFiles(e.target.files);
                    e.target.value = "";
                }}
            />
            <input
                ref={cameraInput}
                type="file"
                accept="image/*,video/*"
                capture="environment"
                hidden
                onChange={(e) => {
                    addFiles(e.target.files);
                    e.target.value = "";
                }}
            />

            {showAttach && (
                <Sheet title="Прикрепить" onClose={() => setShowAttach(false)}>
                    <button className="sheet-item" onClick={() => fileInput.current?.click()}>
                        <span className="ico"><Icon name="file" size={19} /></span>
                        Файл
                    </button>
                    <button className="sheet-item" onClick={() => galleryInput.current?.click()}>
                        <span className="ico"><Icon name="image" size={19} /></span>
                        Фото или видео
                    </button>
                    <button className="sheet-item" onClick={() => cameraInput.current?.click()}>
                        <span className="ico"><Icon name="camera" size={19} /></span>
                        Камера
                    </button>
                </Sheet>
            )}
        </div>
    );
}
