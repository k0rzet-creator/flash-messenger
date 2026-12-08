import { getApiContext } from "./api";

const urlCache = new Map<string, Promise<string>>();
const metaCache = new Map<string, Promise<{ url: string; mime: string; size: number }>>();
const objectUrls: string[] = [];

export function serverAsset(path?: string | null): string | undefined {
    if (!path) return undefined;
    if (/^(https?:|data:|blob:)/i.test(path)) return path;
    return getApiContext().serverUrl + path;
}

export function fetchFileMeta(fileId: string): Promise<{ url: string; mime: string; size: number }> {
    const cached = metaCache.get(fileId);
    if (cached) return cached;
    const promise = (async () => {
        const { serverUrl, token } = getApiContext();
        const res = await fetch(
            `${serverUrl}/api/files/${encodeURIComponent(fileId)}?_=${Date.now()}`,
            { headers: token ? { Authorization: `Bearer ${token}` } : {}, cache: "no-store" }
        );
        if (!res.ok) throw new Error("file_fetch_failed_" + res.status);
        const blob = await res.blob();
        const url = URL.createObjectURL(blob);
        objectUrls.push(url);
        return { url, mime: blob.type || "", size: blob.size };
    })();
    metaCache.set(fileId, promise);
    promise.catch(() => metaCache.delete(fileId));
    return promise;
}

export function fetchFileUrl(fileId: string): Promise<string> {
    const cached = urlCache.get(fileId);
    if (cached) return cached;
    const promise = fetchFileMeta(fileId).then((m) => m.url);
    urlCache.set(fileId, promise);
    promise.catch(() => urlCache.delete(fileId));
    return promise;
}

export function releaseFileUrls() {
    urlCache.clear();
    metaCache.clear();
    for (const url of objectUrls.splice(0)) {
        try {
            URL.revokeObjectURL(url);
        } catch {
            /* ignore */
        }
    }
}

export function formatBytes(bytes: number): string {
    if (!bytes) return "0 Б";
    const units = ["Б", "КБ", "МБ", "ГБ"];
    const i = Math.min(units.length - 1, Math.floor(Math.log(bytes) / Math.log(1024)));
    const value = bytes / Math.pow(1024, i);
    return `${value.toFixed(value >= 10 || i === 0 ? 0 : 1)} ${units[i]}`;
}

export function isImageMime(mime: string) {
    return mime.startsWith("image/");
}

export function isVideoMime(mime: string) {
    return mime.startsWith("video/");
}

export function isAudioMime(mime: string) {
    return mime.startsWith("audio/");
}

export function downloadUrl(url: string, name = "file") {
    const a = document.createElement("a");
    a.href = url;
    a.download = name;
    document.body.appendChild(a);
    a.click();
    a.remove();
}
