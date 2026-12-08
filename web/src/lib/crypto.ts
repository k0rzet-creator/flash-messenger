import { api } from "./api";

const keyCache = new Map<string, CryptoKey>();

export function clearKeyCache() {
    keyCache.clear();
}

async function importChatKey(base64Key: string): Promise<CryptoKey> {
    const raw = Uint8Array.from(atob(base64Key), (c) => c.charCodeAt(0));
    if (raw.length !== 32) throw new Error("bad_chat_key_length");
    return crypto.subtle.importKey("raw", raw, { name: "AES-GCM" }, false, ["encrypt", "decrypt"]);
}

export async function getChatKey(chatId: string): Promise<CryptoKey> {
    const hit = keyCache.get(chatId);
    if (hit) return hit;
    const data = await api<{ chat_key?: string }>(`/api/chats/${encodeURIComponent(chatId)}/key`);
    if (!data.chat_key) throw new Error("no_chat_key");
    const key = await importChatKey(data.chat_key);
    keyCache.set(chatId, key);
    return key;
}

export async function encryptText(chatId: string, text: string) {
    const key = await getChatKey(chatId);
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const cipher = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, key, new TextEncoder().encode(text));
    return {
        ciphertext: btoa(String.fromCharCode(...new Uint8Array(cipher))),
        iv: btoa(String.fromCharCode(...new Uint8Array(iv))),
    };
}

export async function decryptText(
    chatId: string,
    ciphertextB64: string,
    ivB64: string
): Promise<string> {
    try {
        const key = await getChatKey(chatId);
        const cipher = Uint8Array.from(atob(ciphertextB64), (c) => c.charCodeAt(0));
        const iv = Uint8Array.from(atob(ivB64), (c) => c.charCodeAt(0));
        const plain = await crypto.subtle.decrypt({ name: "AES-GCM", iv }, key, cipher);
        return new TextDecoder().decode(plain);
    } catch {
        return "[не удалось расшифровать]";
    }
}

export async function hashFile(file: File): Promise<string> {
    try {
        const buffer = await file.arrayBuffer();
        const digest = await crypto.subtle.digest("SHA-256", buffer);
        return Array.from(new Uint8Array(digest))
            .map((b) => b.toString(16).padStart(2, "0"))
            .join("");
    } catch {
        return "fakehash_" + file.name + "_" + file.size;
    }
}
