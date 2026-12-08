import { useEffect } from "react";
import { useUi } from "../uiStore";
import { Icon } from "./Icons";
import { downloadUrl } from "../lib/files";

export function MediaViewer() {
    const media = useUi((s) => s.media);
    const close = useUi((s) => s.closeMedia);

    useEffect(() => {
        if (!media) return;
        const onKey = (e: KeyboardEvent) => {
            if (e.key === "Escape") close();
        };
        window.addEventListener("keydown", onKey);
        return () => window.removeEventListener("keydown", onKey);
    }, [media, close]);

    if (!media) return null;

    return (
        <div className="media-viewer" onClick={(e) => e.target === e.currentTarget && close()}>
            <div className="media-viewer-top">
                <span className="meta">{media.name || (media.kind === "video" ? "Видео" : "Изображение")}</span>
                <button className="icon-btn sm" onClick={close} aria-label="Закрыть">
                    <Icon name="x" size={20} />
                </button>
            </div>
            <div className="media-viewer-stage">
                {media.kind === "video" ? (
                    <video src={media.url} controls autoPlay playsInline />
                ) : (
                    <img src={media.url} alt="" />
                )}
            </div>
            <div className="media-viewer-foot">
                <button className="btn btn-sm" onClick={() => downloadUrl(media.url, media.name || "flash-media")}>
                    <Icon name="download" size={15} /> Скачать
                </button>
            </div>
        </div>
    );
}
