import { useEffect, useRef, useState } from "react";
import { useStore } from "../store";
import { useUi } from "../uiStore";
import { Icon } from "./Icons";
import { Spinner } from "./ui";
import {
    addStickerToPack,
    createStickerPack,
    deleteSticker,
    deleteStickerPack,
    loadStickers,
    subscribeStickerPack,
} from "../lib/chats";
import { fetchFileUrl, serverAsset } from "../lib/files";
import { translateError } from "../lib/errors";

export function StickerImage({ fileId, className }: { fileId: string; className?: string }) {
    const [url, setUrl] = useState("");
    useEffect(() => {
        let alive = true;
        fetchFileUrl(fileId)
            .then((u) => alive && setUrl(u))
            .catch(() => undefined);
        return () => {
            alive = false;
        };
    }, [fileId]);
    if (!url) return <span className="skeleton" style={{ width: 64, height: 64, display: "block" }} />;
    return <img src={url} className={className} alt="Стикер" loading="lazy" />;
}

export function StickerPicker({ onPick, onClose }: { onPick: (fileId: string) => void; onClose: () => void }) {
    const packs = useStore((s) => s.stickerPacks);
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState("");
    const fileInput = useRef<HTMLInputElement>(null);
    const [uploadPack, setUploadPack] = useState<string | null>(null);
    const openPackViewer = useUi((s) => s.openPackViewer);

    useEffect(() => {
        loadStickers()
            .catch((e) => setError(translateError((e as Error).message)))
            .finally(() => setLoading(false));
    }, []);

    async function createPack() {
        const name = window.prompt("Название пака:");
        if (!name?.trim()) return;
        try {
            await createStickerPack(name.trim());
        } catch (e) {
            useStore.getState().toast(translateError((e as Error).message), "error");
        }
    }

    function pickFile(packId: string) {
        setUploadPack(packId);
        fileInput.current?.click();
    }

    return (
        <div className="sticker-popover" onClick={(e) => e.stopPropagation()}>
            <div className="sticker-popover-head">
                <h4>Стикеры</h4>
                <button className="icon-btn sm" onClick={createPack} title="Создать пак">
                    <Icon name="plus" size={16} />
                </button>
                <button className="icon-btn sm" onClick={onClose} title="Закрыть">
                    <Icon name="x" size={16} />
                </button>
            </div>
            <div className="sticker-popover-body">
                {loading && <div className="list-loading"><Spinner /></div>}
                {!loading && error && <div className="list-loading">{error}</div>}
                {!loading && !error && packs.length === 0 && (
                    <div className="list-loading">
                        <strong>Нет стикеров</strong>
                        <span>Создай свой первый пак</span>
                        <button className="btn btn-outline btn-sm" onClick={createPack}>
                            <Icon name="plus" size={14} /> Создать пак
                        </button>
                    </div>
                )}
                {packs.map((pack) => (
                    <div className="sticker-pack-row" key={pack.id}>
                        <div className="row-head">
                            <strong>{pack.name}</strong>
                            <span style={{ flex: 1 }} />
                            {pack.is_mine ? (
                                <>
                                    <button
                                        className="icon-btn sm"
                                        title="Добавить стикер"
                                        onClick={() => pickFile(pack.id)}
                                    >
                                        <Icon name="plus" size={14} />
                                    </button>
                                    <button
                                        className="icon-btn sm danger"
                                        title="Удалить пак"
                                        onClick={() => {
                                            if (window.confirm(`Удалить пак «${pack.name}»?`)) {
                                                void deleteStickerPack(pack.id).catch((e) =>
                                                    useStore.getState().toast(translateError((e as Error).message), "error")
                                                );
                                            }
                                        }}
                                    >
                                        <Icon name="trash" size={13} />
                                    </button>
                                </>
                            ) : (
                                <button
                                    className="chip"
                                    style={{ height: 24, padding: "0 9px", fontSize: 11 }}
                                    onClick={() =>
                                        void subscribeStickerPack(pack.id).catch((e) =>
                                            useStore.getState().toast(translateError((e as Error).message), "error")
                                        )
                                    }
                                >
                                    В мои
                                </button>
                            )}
                            <button
                                className="icon-btn sm"
                                title="Открыть пак"
                                onClick={() => openPackViewer(pack)}
                            >
                                <Icon name="eye" size={14} />
                            </button>
                        </div>
                        <div className="sticker-grid">
                            {pack.stickers.map((sticker) => (
                                <button
                                    key={sticker.id}
                                    className="sticker-cell"
                                    onClick={() => {
                                        onPick(sticker.file_id);
                                        onClose();
                                    }}
                                    onContextMenu={(e) => {
                                        e.preventDefault();
                                        if (!pack.is_mine) return;
                                        if (window.confirm("Удалить стикер из пака?")) {
                                            void deleteSticker(sticker.id, pack.id).catch((er) =>
                                                useStore.getState().toast(translateError((er as Error).message), "error")
                                            );
                                        }
                                    }}
                                >
                                    <StickerImage fileId={sticker.file_id} />
                                </button>
                            ))}
                            {pack.stickers.length === 0 && pack.is_mine && (
                                <button className="sticker-cell" onClick={() => pickFile(pack.id)}>
                                    <Icon name="plus" size={20} />
                                </button>
                            )}
                        </div>
                    </div>
                ))}
            </div>
            <input
                ref={fileInput}
                type="file"
                accept="image/*"
                hidden
                onChange={async (e) => {
                    const file = e.target.files?.[0];
                    e.target.value = "";
                    if (!file || !uploadPack) return;
                    try {
                        await addStickerToPack(uploadPack, file);
                        useStore.getState().toast("Стикер добавлен", "success");
                    } catch (err) {
                        useStore.getState().toast(translateError((err as Error).message), "error");
                    }
                }}
            />
        </div>
    );
}

export function PackViewer() {
    const pack = useUi((s) => s.packViewer);
    const close = useUi((s) => s.closePackViewer);
    if (!pack) return null;
    return (
        <div className="overlay" onMouseDown={(e) => e.target === e.currentTarget && close()}>
            <div className="modal">
                <div className="modal-head">
                    <h3>{pack.name}</h3>
                    <button className="icon-btn sm" onClick={close}>
                        <Icon name="x" size={18} />
                    </button>
                </div>
                <div className="modal-body flush">
                    <div className="pack-viewer-grid">
                        {pack.stickers.map((sticker) => (
                            <div key={sticker.id} className="sticker-cell" style={{ aspectRatio: "1" }}>
                                <StickerImage fileId={sticker.file_id} />
                            </div>
                        ))}
                    </div>
                </div>
            </div>
        </div>
    );
}

export function avatarUrlFor(file?: string | null) {
    return serverAsset(file);
}
