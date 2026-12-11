import { api, ApiError, getApiContext, upload } from "./api";
import { decryptText, encryptText, hashFile } from "./crypto";
import { fetchFileUrl } from "./files";
import { useStore } from "../store";
import type {
    Chat,
    ChatInfo,
    DecryptedMessage,
    Message,
    ReadMark,
    StickerPack,
    User,
} from "../types";
import { live } from "./live";

const replyCache = new Map<string, DecryptedMessage>();

export function resetChatCaches() {
    replyCache.clear();
}

export async function loadChats(): Promise<Chat[]> {
    const store = useStore.getState();
    if (!store.authorized) return [];
    store.setChatsLoading(store.chats.length === 0);
    try {
        const chats = await api<Chat[]>("/api/chats");
        useStore.getState().setChats(chats);
        return chats;
    } catch (e) {
        if (e instanceof ApiError && (e.code === "no_token" || e.code === "invalid_token")) {
            /* session module handles it on next bootstrap */
        }
        throw e;
    } finally {
        useStore.getState().setChatsLoading(false);
    }
}

export function findChat(id: string): Chat | undefined {
    return useStore.getState().chats.find((c) => c.id === id);
}

export async function openChat(chat: Chat | string) {
    const store = useStore.getState();
    const id = typeof chat === "string" ? chat : chat.id;
    const found = typeof chat === "string" ? findChat(chat) : chat;
    if (!found) return;

    store.setActiveChatId(id);
    store.setChatInfo(null);
    store.setMessages([]);
    store.setTyping(id, null);

    // clear unread locally
    const chats = store.chats.map((c) => (c.id === id ? { ...c, unread: 0 } : c));
    store.setChats(chats);

    window.history.replaceState({}, "", "/web.html?chat=" + encodeURIComponent(id));

    if (found.type !== "direct") {
        try {
            const info = await api<ChatInfo>(`/api/chats/${id}/info`);
            useStore.getState().setChatInfo(info);
        } catch {
            /* ignore */
        }
    }

    await loadMessages(id);
    void markRead(id);
}

export function closeChat() {
    window.history.replaceState({}, "", "/web.html");
    const store = useStore.getState();
    store.setActiveChatId(null);
    store.setChatInfo(null);
    store.setMessages([]);
}

export async function loadMessages(chatId: string, before = 0) {
    const store = useStore.getState();
    store.setMessagesLoading(true);
    try {
        const data = await api<{ messages: Message[]; readers: ReadMark[]; has_more: boolean }>(
            `/api/messages/${encodeURIComponent(chatId)}?limit=60${before ? `&before=${before}` : ""}`
        );

        const decrypted = await Promise.all(
            data.messages.map(async (m) => {
                const text = await decryptText(chatId, m.content_encrypted, m.iv);
                return { ...m, text } as DecryptedMessage;
            })
        );

        const current = useStore.getState();
        if (current.activeChatId !== chatId) return;

        const merged = before ? [...decrypted, ...current.messages] : decrypted;
        const unique = new Map<string, DecryptedMessage>();
        merged.forEach((m) => unique.set(m.id, m));
        current.setMessages([...unique.values()].sort((a, b) => a.created_at - b.created_at));
        current.setReaders(data.readers || []);
        current.setHasMore(!!data.has_more);

        decrypted.forEach((m) => replyCache.set(m.id, m));
    } finally {
        if (useStore.getState().activeChatId === chatId) useStore.getState().setMessagesLoading(false);
    }
}

export async function loadOlderMessages() {
    const store = useStore.getState();
    const { activeChatId, messages } = store;
    if (!activeChatId || messages.length === 0) return;
    await loadMessages(activeChatId, messages[0].created_at);
}

export async function markRead(chatId: string) {
    try {
        await api("/api/chats/read", { method: "POST", body: JSON.stringify({ chat_id: chatId }) });
        useStore.getState().setChats(
            useStore.getState().chats.map((c) => (c.id === chatId ? { ...c, unread: 0 } : c))
        );
    } catch {
        /* ignore */
    }
}

export function normalizeIncoming(message: Message, text: string, senderName?: string): DecryptedMessage {
    return {
        ...message,
        sender_username: senderName || message.sender_username || "",
        text,
        reactions: message.reactions || [],
    };
}

export async function resolveReply(message: DecryptedMessage): Promise<DecryptedMessage | null> {
    if (!message.reply_to) return null;
    const local = replyCache.get(message.reply_to) || useStore.getState().messages.find((m) => m.id === message.reply_to);
    if (local) return local;
    try {
        const rows = await api<Message[]>(
            `/api/messages/${encodeURIComponent(message.chat_id)}/search?q=${encodeURIComponent(message.reply_to)}`
        );
        if (!rows[0]) return null;
        const text = await decryptText(message.chat_id, rows[0].content_encrypted, rows[0].iv);
        const resolved = { ...rows[0], text } as DecryptedMessage;
        replyCache.set(resolved.id, resolved);
        return resolved;
    } catch {
        return null;
    }
}

export async function sendMessage(payload: {
    text?: string;
    files?: File[];
    stickerFileId?: string;
    replyTo?: string | null;
    kind?: "text" | "voice" | "video_note";
    duration?: number;
}) {
    const store = useStore.getState();
    const chatId = store.activeChatId;
    if (!chatId) return;
    const text = payload.text || "";
    const files = payload.files || [];

    if (payload.stickerFileId) {
        const enc = await encryptText(chatId, "");
        const msg = await api<Message>("/api/messages", {
            method: "POST",
            body: JSON.stringify({
                chat_id: chatId,
                content_encrypted: enc.ciphertext,
                iv: enc.iv,
                file_id: payload.stickerFileId,
                is_sticker: 1,
                reply_to: payload.replyTo || null,
            }),
        });
        const real = normalizeIncoming(msg, "", store.user?.username);
        useStore.getState().appendMessages([real]);
        replyCache.set(real.id, real);
        return;
    }

    if (files.length > 0) {
        const uploaded: string[] = [];
        for (const file of files) {
            if (!file.size) continue;
            const hash = await hashFile(file);
            const check = await api<{ exists: boolean; file_id?: string }>("/api/upload/check", {
                method: "POST",
                body: JSON.stringify({ hash }),
            });
            if (check.exists && check.file_id) {
                uploaded.push(check.file_id);
            } else {
                const form = new FormData();
                form.append("file", file);
                form.append("chat_id", chatId);
                form.append("hash", hash);
                const data = await upload<{ file_id: string }>("/api/upload", form);
                uploaded.push(data.file_id);
            }
        }

        for (let i = 0; i < uploaded.length; i++) {
            const isLast = i === uploaded.length - 1;
            const enc = await encryptText(chatId, isLast ? text : "");
            const msg = await api<Message>("/api/messages", {
                method: "POST",
                body: JSON.stringify({
                    chat_id: chatId,
                    content_encrypted: enc.ciphertext,
                    iv: enc.iv,
                    file_id: uploaded[i],
                    is_sticker: 0,
                    reply_to: i === 0 ? payload.replyTo || null : null,
                    kind: payload.kind || "text",
                    duration: payload.duration || 0,
                }),
            });
            const real = normalizeIncoming(msg, isLast ? text : "", store.user?.username);
            useStore.getState().appendMessages([real]);
            replyCache.set(real.id, real);
        }
        return;
    }

    if (!text.trim()) return;
    const enc = await encryptText(chatId, text);
    const msg = await api<Message>("/api/messages", {
        method: "POST",
        body: JSON.stringify({
            chat_id: chatId,
            content_encrypted: enc.ciphertext,
            iv: enc.iv,
            reply_to: payload.replyTo || null,
        }),
    });
    const real = normalizeIncoming(msg, text, store.user?.username);
    useStore.getState().appendMessages([real]);
    replyCache.set(real.id, real);
}

export async function editMessage(id: string, text: string) {
    const store = useStore.getState();
    const chatId = store.activeChatId;
    if (!chatId) return;
    const enc = await encryptText(chatId, text);
    await api("/api/messages/edit", {
        method: "POST",
        body: JSON.stringify({ msg_id: id, content_encrypted: enc.ciphertext, iv: enc.iv }),
    });
    store.patchMessage(id, { text, content_encrypted: enc.ciphertext, iv: enc.iv, edited: Date.now() });
}

export async function deleteMessage(id: string) {
    await api("/api/messages/delete", { method: "POST", body: JSON.stringify({ msg_id: id }) });
    useStore.getState().removeMessage(id);
}

export async function pinMessage(id: string) {
    await api("/api/messages/pin", { method: "POST", body: JSON.stringify({ msg_id: id }) });
}

export async function reactToMessage(id: string, emoji: string) {
    const data = await api<{ reactions: NonNullable<DecryptedMessage["reactions"]> }>(
        "/api/messages/react",
        { method: "POST", body: JSON.stringify({ msg_id: id, emoji }) }
    );
    useStore.getState().patchMessage(id, { reactions: data.reactions });
}

export async function reportMessage(id: string, reason: string) {
    await api("/api/messages/report", { method: "POST", body: JSON.stringify({ msg_id: id, reason }) });
}

export async function createChat(params: {
    name: string;
    type: "group" | "channel";
    bio?: string;
    username?: string;
    avatar?: File | null;
}) {
    const data = await api<{ chat_id: string }>("/api/chats/create", {
        method: "POST",
        body: JSON.stringify({
            name: params.name,
            type: params.type,
            bio: params.bio || "",
            username: params.username || "",
        }),
    });
    if (params.avatar) {
        const form = new FormData();
        form.append("avatar", params.avatar);
        const { serverUrl, token } = getApiContext();
        await fetch(`${serverUrl}/api/chats/${encodeURIComponent(data.chat_id)}/avatar`, {
            method: "POST",
            headers: token ? { Authorization: "Bearer " + token } : {},
            body: form,
        }).catch(() => undefined);
    }
    await loadChats();
    return data.chat_id;
}

export async function openDirect(user: User): Promise<string> {
    const data = await api<{ chat_id: string }>("/api/chats/direct", {
        method: "POST",
        body: JSON.stringify({ other_user_id: user.id }),
    });
    await loadChats();
    return data.chat_id;
}

export async function joinByUsername(username: string) {
    const data = await api<{ chat_id: string }>("/api/chats/join", {
        method: "POST",
        body: JSON.stringify({ username }),
    });
    await loadChats();
    return data.chat_id;
}

export async function deleteChat(chatId: string) {
    await api(`/api/chats/${encodeURIComponent(chatId)}/delete`, { method: "POST", body: "{}" });
    if (useStore.getState().activeChatId === chatId) closeChat();
    await loadChats();
}

export async function setChatPinned(chatId: string, pin: boolean) {
    await api("/api/chats/pin", { method: "POST", body: JSON.stringify({ chat_id: chatId, pin }) });
    await loadChats();
}

export async function setChatBlocked(chatId: string, block: boolean) {
    await api("/api/chats/block", { method: "POST", body: JSON.stringify({ chat_id: chatId, block }) });
    await loadChats();
}

export async function reportChat(chatId: string, reason: string) {
    await api("/api/chats/report", { method: "POST", body: JSON.stringify({ chat_id: chatId, reason }) });
}

export async function updateChatInfo(
    chatId: string,
    patch: { name?: string; bio?: string; username?: string }
) {
    await api(`/api/chats/${encodeURIComponent(chatId)}/update`, {
        method: "POST",
        body: JSON.stringify(patch),
    });
    await loadChats();
}

export async function manageMember(
    chatId: string,
    userId: string,
    action: "kick" | "mute" | "promote",
    value?: boolean
) {
    const body: Record<string, unknown> = { user_id: userId, action };
    if (action === "mute") body.mute = !!value;
    if (action === "promote") body.promote = !!value;
    await api(`/api/chats/${encodeURIComponent(chatId)}/member/manage`, {
        method: "POST",
        body: JSON.stringify(body),
    });
    const info = await api<ChatInfo>(`/api/chats/${chatId}/info`);
    useStore.getState().setChatInfo(info);
}

export async function regenerateInvite(chatId: string): Promise<string> {
    const data = await api<{ invite_code: string }>(
        `/api/chats/${encodeURIComponent(chatId)}/invite/regenerate`,
        { method: "POST", body: "{}" }
    );
    return data.invite_code;
}

export async function searchAll(query: string, type: "users" | "chats" | "groups" | "channels") {
    return api<Array<Chat & { other_user?: User }>>(
        `/api/search?q=${encodeURIComponent(query)}&type=${type}`
    );
}

export async function createDirectByUsername(username: string) {
    const user = await api<User>(`/api/users/${encodeURIComponent(username)}`);
    return openDirect(user);
}

export async function loadStickers(): Promise<StickerPack[]> {
    const packs = await api<StickerPack[]>("/api/stickers/packs");
    useStore.getState().setStickerPacks(packs);
    return packs;
}

export async function createStickerPack(name: string) {
    await api("/api/stickers/packs/create", { method: "POST", body: JSON.stringify({ name }) });
    await loadStickers();
}

export async function subscribeStickerPack(packId: string) {
    await api("/api/stickers/packs/subscribe", { method: "POST", body: JSON.stringify({ pack_id: packId }) });
    await loadStickers();
}

export async function deleteStickerPack(packId: string) {
    await api("/api/stickers/packs/delete", { method: "POST", body: JSON.stringify({ pack_id: packId }) });
    await loadStickers();
}

export async function addStickerToPack(packId: string, file: File) {
    const hash = await hashFile(file);
    const form = new FormData();
    form.append("sticker", file);
    form.append("pack_id", packId);
    form.append("hash", hash);
    await upload("/api/stickers/add", form);
    await loadStickers();
}

export async function deleteSticker(stickerId: string, packId: string) {
    await api("/api/stickers/delete", {
        method: "POST",
        body: JSON.stringify({ sticker_id: stickerId, pack_id: packId }),
    });
    await loadStickers();
}

export function sendTyping() {
    const store = useStore.getState();
    if (store.activeChatId) live.send({ type: "typing", chat_id: store.activeChatId });
}

export function messageFileUrl(fileId: string) {
    return fetchFileUrl(fileId);
}
