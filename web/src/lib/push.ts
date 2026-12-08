import { api } from "./api";

function urlBase64ToUint8Array(base64: string): Uint8Array {
    const padding = "=".repeat((4 - (base64.length % 4)) % 4);
    const normalized = (base64 + padding).replace(/-/g, "+").replace(/_/g, "/");
    const raw = atob(normalized);
    const output = new Uint8Array(raw.length);
    for (let i = 0; i < raw.length; i++) output[i] = raw.charCodeAt(i);
    return output;
}

export function pushSupported() {
    return "serviceWorker" in navigator && "PushManager" in window && "Notification" in window;
}

export function pushPermission() {
    if (!("Notification" in window)) return "unsupported" as const;
    return Notification.permission;
}

export async function enablePush(): Promise<boolean> {
    if (!pushSupported()) return false;
    const permission =
        Notification.permission === "granted" ? "granted" : await Notification.requestPermission();
    if (permission !== "granted") return false;

    const registration = await navigator.serviceWorker.ready;
    const { public_key } = await api<{ public_key: string | null }>("/api/push/vapid-key");
    if (!public_key) return false;

    let subscription = await registration.pushManager.getSubscription();
    if (!subscription) {
        subscription = await registration.pushManager.subscribe({
            userVisibleOnly: true,
            applicationServerKey: urlBase64ToUint8Array(public_key) as BufferSource,
        });
    }
    await api("/api/push/subscribe", {
        method: "POST",
        body: JSON.stringify({ subscription: subscription.toJSON() }),
    });
    return true;
}

export async function disablePush(): Promise<void> {
    if (!pushSupported()) return;
    const registration = await navigator.serviceWorker.ready;
    const subscription = await registration.pushManager.getSubscription();
    if (!subscription) return;
    await api("/api/push/unsubscribe", {
        method: "POST",
        body: JSON.stringify({ endpoint: subscription.endpoint }),
    }).catch(() => undefined);
    await subscription.unsubscribe().catch(() => undefined);
}

/** Called after login when permission was already granted — never prompts by itself. */
export async function syncPush() {
    if (!pushSupported() || Notification.permission !== "granted") return;
    await enablePush().catch(() => undefined);
}
