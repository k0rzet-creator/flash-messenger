import { useEffect, useRef, useState } from "react";
import type { Chat, DecryptedMessage } from "../types";
import { useStore } from "../store";
import { Icon } from "./Icons";
import { Sheet } from "./ui";
import { StickerPicker } from "./StickerPicker";
import { sendMessage, sendTyping } from "../lib/chats";
import { translateError } from "../lib/errors";

export function Composer({
    chat,
    replyTo,
    onCancelReply,
}: {
    chat: Chat;
    replyTo: DecryptedMessage | null;
    onCancelReply: () => void;
}) {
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

    const canSend = !blocked && (text.trim().length > 0 || files.length > 0);

    return (
        <div className="composer">
            {showStickers && <StickerPicker onPick={sendSticker} onClose={() => setShowStickers(false)} />}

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
                        placeholder={blocked || (files.length ? `Файлов: ${files.length} — Enter, чтобы отправить` : "Сообщение")}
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
                <button className="send-btn" onClick={() => void send()} disabled={!canSend || sending} aria-label="Отправить">
                    <Icon name="send" size={19} />
                </button>
            </div>

            <div className="composer-hint">
                {blocked || (sending ? "Отправляем…" : "Enter — отправить · Shift+Enter — новая строка")}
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
