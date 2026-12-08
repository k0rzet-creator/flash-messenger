import { useEffect, useMemo, useRef, useState } from "react";
import { useUi } from "../uiStore";
import { useStore } from "../store";
import { Icon } from "./Icons";
import { Modal } from "./ui";
import { createChat, openChat } from "../lib/chats";
import { translateError } from "../lib/errors";

export function CreateChatModal() {
    const type = useUi((s) => s.createChatType);
    const close = useUi((s) => s.closeCreateChat);
    const [name, setName] = useState("");
    const [kind, setKind] = useState<"group" | "channel">("group");
    const [username, setUsername] = useState("");
    const [bio, setBio] = useState("");
    const [avatar, setAvatar] = useState<File | null>(null);
    const [busy, setBusy] = useState(false);
    const [error, setError] = useState("");
    const fileInput = useRef<HTMLInputElement>(null);

    if (!type) return null;

    async function submit() {
        if (!name.trim()) {
            setError("Введи название");
            return;
        }
        setBusy(true);
        setError("");
        try {
            const id = await createChat({
                name: name.trim(),
                type: kind,
                bio: bio.trim(),
                username: username.trim().toLowerCase() || undefined,
                avatar,
            });
            close();
            await openChat(id);
        } catch (e) {
            setError(translateError((e as Error).message));
        } finally {
            setBusy(false);
        }
    }

    return (
        <Modal
            title={kind === "channel" ? "Новый канал" : "Новая группа"}
            onClose={close}
            footer={
                <>
                    <button className="btn btn-ghost" onClick={close}>
                        Отмена
                    </button>
                    <button className="btn btn-primary" disabled={busy} onClick={() => void submit()}>
                        {busy ? "Создаём…" : "Создать"}
                    </button>
                </>
            }
        >
            <div className="segmented">
                <button className={kind === "group" ? "active" : ""} onClick={() => setKind("group")}>
                    Группа
                </button>
                <button className={kind === "channel" ? "active" : ""} onClick={() => setKind("channel")}>
                    Канал
                </button>
            </div>

            <div className="settings-profile-head">
                <input
                    ref={fileInput}
                    type="file"
                    accept="image/*"
                    hidden
                    onChange={(e) => setAvatar(e.target.files?.[0] || null)}
                />
                <button className="avatar-editable" onClick={() => fileInput.current?.click()}>
                    <AvatarPreview file={avatar} name={name} />
                    <span className="cam">
                        <Icon name="camera" size={18} />
                    </span>
                </button>
                <div>
                    <div className="name">{name || (kind === "channel" ? "Новый канал" : "Новая группа")}</div>
                    <div className="username">Нажми на аватарку, чтобы выбрать</div>
                </div>
            </div>

            <div className="field">
                <label>Название</label>
                <input
                    className="input"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    placeholder={kind === "channel" ? "Например, Flash News" : "Например, Друзья"}
                    autoFocus
                />
            </div>
            <div className="field">
                <label>Описание</label>
                <textarea
                    className="textarea"
                    rows={2}
                    value={bio}
                    onChange={(e) => setBio(e.target.value)}
                    placeholder="О чём этот чат (необязательно)"
                />
            </div>
            <div className="field">
                <label>Публичный username</label>
                <input
                    className="input"
                    value={username}
                    onChange={(e) => setUsername(e.target.value)}
                    placeholder="flash_news (необязательно)"
                />
            </div>
            <p className="form-error">{error}</p>
        </Modal>
    );
}

function AvatarPreview({ file, name }: { file: File | null; name: string }) {
    const url = useMemo(() => (file ? URL.createObjectURL(file) : ""), [file]);
    useEffect(() => {
        return () => {
            if (url) URL.revokeObjectURL(url);
        };
    }, [url]);
    return (
        <span className="avatar lg">
            {url ? <img src={url} alt="" /> : (name[0] || "?").toUpperCase()}
        </span>
    );
}
