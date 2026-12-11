import { useStore } from "../store";
import { decryptText } from "./crypto";
import { getApiContext } from "./api";
import { loadChats, loadMessages, normalizeIncoming, resolveReply } from "./chats";
import type { DecryptedMessage, Message } from "../types";
import { handleCallSignal, onSocketClosed, onSocketOpen } from "./calls";

type Outgoing = Record<string, unknown>;

let notifyCtx: AudioContext | null = null;

function playNotifySound() {
    try {
        const Ctx =
            window.AudioContext ||
            (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
        if (!Ctx) return;
        if (!notifyCtx) notifyCtx = new Ctx();
        if (notifyCtx.state === "suspended") void notifyCtx.resume();
        const now = notifyCtx.currentTime;
        const gain = notifyCtx.createGain();
        gain.gain.setValueAtTime(0.0001, now);
        gain.gain.exponentialRampToValueAtTime(0.09, now + 0.02);
        gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.35);
        gain.connect(notifyCtx.destination);
        const osc = notifyCtx.createOscillator();
        osc.type = "sine";
        osc.frequency.setValueAtTime(880, now);
        osc.frequency.exponentialRampToValueAtTime(1320, now + 0.12);
        osc.connect(gain);
        osc.start(now);
        osc.stop(now + 0.36);
    } catch {
        /* ignore */
    }
}

class LiveConnection {
    private ws: WebSocket | null = null;
    private pingTimer: number | null = null;
    private reconnectTimer: number | null = null;
    private attempts = 0;
    private intentional = false;
    private lastReadSent = 0;

    connect() {
        const { serverUrl, token } = getApiContext();
        if (!token || !serverUrl) return;
        this.intentional = false;
        this.cleanup();

        const store = useStore.getState();
        store.setWsStatus("connecting");
        const url = serverUrl.replace(/^http/, "ws").replace(/\/$/, "") + "/ws?token=" + encodeURIComponent(token);

        let ws: WebSocket;
        try {
            ws = new WebSocket(url);
        } catch {
            store.setWsStatus("offline");
            this.scheduleReconnect();
            return;
        }
        this.ws = ws;

        ws.onopen = () => {
            this.attempts = 0;
            useStore.getState().setWsStatus("online");
            onSocketOpen();
            this.pingTimer = window.setInterval(() => this.send({ type: "ping" }), 30_000);
        };

        ws.onmessage = (event) => {
            let data: Record<string, unknown>;
            try {
                data = JSON.parse(String(event.data));
            } catch {
                return;
            }
            void this.handle(data);
        };

        ws.onclose = (event) => {
            if (this.pingTimer) {
                clearInterval(this.pingTimer);
                this.pingTimer = null;
            }
            this.ws = null;
            useStore.getState().setWsStatus("offline");
            onSocketClosed();
            // 1008 = policy violation: the server rejected our token.
            if (event.code === 1008 && ["token_revoked", "invalid_token", "no_token", "banned", "user_deleted"].includes(event.reason)) {
                window.dispatchEvent(new CustomEvent("flash:session-expired", { detail: event.reason }));
            }
            if (!this.intentional) this.scheduleReconnect();
        };

        ws.onerror = () => {
            /* onclose follows */
        };
    }

    private scheduleReconnect() {
        if (this.intentional || this.reconnectTimer) return;
        this.attempts += 1;
        const delay = Math.min(15_000, 1200 * Math.pow(1.6, Math.min(this.attempts, 6)));
        this.reconnectTimer = window.setTimeout(() => {
            this.reconnectTimer = null;
            this.connect();
        }, delay);
    }

    disconnect() {
        this.intentional = true;
        this.cleanup();
        useStore.getState().setWsStatus("idle");
    }

    private cleanup() {
        if (this.pingTimer) {
            clearInterval(this.pingTimer);
            this.pingTimer = null;
        }
        if (this.reconnectTimer) {
            clearTimeout(this.reconnectTimer);
            this.reconnectTimer = null;
        }
        if (this.ws) {
            this.ws.onclose = null;
            this.ws.onmessage = null;
            this.ws.onopen = null;
            this.ws.onerror = null;
            try {
                this.ws.close();
            } catch {
                /* ignore */
            }
            this.ws = null;
        }
    }

    send(data: Outgoing) {
        if (this.ws?.readyState === WebSocket.OPEN) {
            try {
                this.ws.send(JSON.stringify(data));
            } catch {
                /* ignore */
            }
        }
    }

    private async handle(data: Record<string, unknown>) {
        const type = data.type as string;
        const store = useStore.getState();

        if (type.startsWith("call_")) {
            handleCallSignal(data);
            return;
        }

        switch (type) {
            case "pong":
                return;
            case "presence_snapshot": {
                store.setOnlineSnapshot((data.user_ids as string[]) || []);
                return;
            }
            case "presence": {
                const id = data.user_id as string;
                if (!id) return;
                store.setOnline(id, data.status === "online");
                return;
            }
            case "typing": {
                if (data.user_id === store.user?.id) return;
                if (data.chat_id === store.activeChatId) {
                    store.setTyping(data.chat_id as string, (data.username as string) || "кто-то");
                    window.setTimeout(() => {
                        const s = useStore.getState();
                        if (s.typing[data.chat_id as string] === data.username) s.setTyping(data.chat_id as string, null);
                    }, 2600);
                }
                return;
            }
            case "message": {
                await this.handleIncomingMessage(data.message as Message);
                void loadChats().catch(() => undefined);
                return;
            }
            case "message_deleted": {
                const id = data.msg_id as string;
                if (id) store.removeMessage(id);
                void loadChats().catch(() => undefined);
                return;
            }
            case "message_edited": {
                const id = data.msg_id as string;
                const message = useStore.getState().messages.find((m) => m.id === id);
                if (message) {
                    const text = await decryptText(
                        message.chat_id,
                        data.content_encrypted as string,
                        data.iv as string
                    );
                    useStore.getState().patchMessage(id, { text, edited: Date.now() });
                }
                return;
            }
            case "message_reaction": {
                const id = data.msg_id as string;
                useStore
                    .getState()
                    .patchMessage(id, { reactions: data.reactions as DecryptedMessage["reactions"] });
                return;
            }
            case "message_pinned": {
                void loadMessages(store.activeChatId || "").catch(() => undefined);
                return;
            }
            case "chat_updated":
            case "member_updated": {
                void loadChats().catch(() => undefined);
                if (data.chat_id === store.activeChatId) {
                    const { api } = await import("./api");
                    const info = await api(`/api/chats/${data.chat_id}/info`).catch(() => null);
                    if (info) useStore.getState().setChatInfo(info as never);
                }
                return;
            }
            case "chat_deleted": {
                if (data.chat_id === store.activeChatId) {
                    store.setActiveChatId(null);
                    store.setMessages([]);
                }
                void loadChats().catch(() => undefined);
                return;
            }
            case "read": {
                if (data.chat_id !== store.activeChatId) return;
                if (data.user_id === store.user?.id) return;
                store.setReaders([
                    ...store.readers.filter((r) => r.user_id !== data.user_id),
                    { user_id: data.user_id as string, last_read_at: Date.now() },
                ]);
                return;
            }
            case "broadcast": {
                store.toast((data.text as string) || "Системное сообщение");
                return;
            }
            default:
                return;
        }
    }

    private async handleIncomingMessage(message: Message) {
        if (!message) return;
        const store = useStore.getState();
        const isOwn = message.sender_id === store.user?.id;
        if (isOwn) return;
        if (store.messages.some((m) => m.id === message.id)) return;

        const text = await decryptText(message.chat_id, message.content_encrypted, message.iv);
        const senderName =
            message.sender_username ||
            store.chats.find((c) => c.id === message.chat_id)?.other_user?.username ||
            "User";
        const incoming = normalizeIncoming(message, text, senderName);

        if (message.chat_id === store.activeChatId) {
            useStore.getState().appendMessages([incoming]);
            const now = Date.now();
            if (document.visibilityState === "visible" && now - this.lastReadSent > 1500) {
                this.lastReadSent = now;
                const { api } = await import("./api");
                api("/api/chats/read", {
                    method: "POST",
                    body: JSON.stringify({ chat_id: message.chat_id }),
                }).catch(() => undefined);
            }
        }

        if (document.visibilityState !== "visible" || !document.hasFocus()) {
            this.notify(incoming, text, senderName);
        }
    }

    private notify(message: DecryptedMessage, text: string, senderName: string) {
        const store = useStore.getState();
        if (store.user && message.sender_id === store.user.id) return;
        const chat = store.chats.find((c) => c.id === message.chat_id);
        const title = chat?.type === "direct" ? senderName : chat?.name || "Flash";
        const body =
            message.kind === "voice"
                ? "Голосовое сообщение"
                : message.kind === "video_note"
                  ? "Видеосообщение"
                  : message.file_id
                    ? message.is_sticker
                        ? "Стикер"
                        : "Файл"
                    : text || "Новое сообщение";
        playNotifySound();

        const flashApp = (window as unknown as { flashApp?: { showNotification?: (p: unknown) => void } }).flashApp;
        if (flashApp?.showNotification) {
            flashApp.showNotification({
                title,
                body,
                chat_id: message.chat_id,
                sender_id: message.sender_id,
                sender_username: message.sender_username,
                my_id: store.user?.id,
                my_username: store.user?.username,
                is_own: false,
            });
            return;
        }

        if (!("Notification" in window)) return;
        if (Notification.permission === "granted") {
            try {
                const n = new Notification(title, {
                    body,
                    icon: "/favicon.ico",
                    tag: "flash-" + message.chat_id,
                    data: { chat_id: message.chat_id },
                });
                n.onclick = () => {
                    window.focus();
                    window.dispatchEvent(new CustomEvent("flash:open-chat", { detail: message.chat_id }));
                    n.close();
                };
            } catch {
                /* ignore */
            }
        }
    }
}

export const live = new LiveConnection();

export async function resolveReplyPreview(message: DecryptedMessage) {
    return resolveReply(message);
}
