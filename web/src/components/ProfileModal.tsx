import { useUi } from "../uiStore";
import { useStore } from "../store";
import { Icon } from "./Icons";
import { Avatar, Modal } from "./ui";
import { UserName } from "./UserName";
import { openChat, openDirect } from "../lib/chats";
import { startCall } from "../lib/calls";
import { formatLastSeen } from "../lib/format";
import { useT } from "../lib/i18n";

export function ProfileModal() {
    const profileUser = useUi((s) => s.profileUser);
    const close = useUi((s) => s.closeProfile);
    const online = useStore((s) => (profileUser ? !!s.online[profileUser.id] : false));
    const me = useStore((s) => s.user);
    const personalization = useStore((s) => s.personalization);
    const t = useT();

    if (!profileUser) return null;
    const isMe = profileUser.id === me?.id;
    const onlineText = personalization.onlineLabel.trim() || t("в сети", "online");

    async function writeMessage() {
        if (!profileUser) return;
        const id = await openDirect(profileUser);
        close();
        await openChat(id);
    }

    return (
        <Modal title="Профиль" onClose={close}>
            <div className="settings-profile-head">
                <Avatar user={profileUser} size="xl" online={online} />
                <div style={{ minWidth: 0 }}>
                    <div className="name">
                        <UserName
                            name={profileUser.display_name || profileUser.username}
                            styleId={profileUser.name_style}
                        />
                        {profileUser.badge && <span className="badge">{profileUser.badge}</span>}
                    </div>
                    <div className="username">@{profileUser.username}</div>
                    <div className="username" style={{ marginTop: 3, color: online ? "var(--green)" : "var(--text-muted)" }}>
                        {online
                            ? onlineText
                            : formatLastSeen(profileUser.last_seen, personalization.awayLabel, personalization.language)}
                    </div>
                </div>
            </div>

            {profileUser.bio && <p className="form-hint" style={{ margin: 0 }}>{profileUser.bio}</p>}

            {!isMe && (
                <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                    <button className="btn btn-primary btn-sm" onClick={() => void writeMessage()}>
                        <Icon name="send" size={15} /> Написать
                    </button>
                    <button className="btn btn-outline btn-sm" onClick={() => void startCall(false)}>
                        <Icon name="phone" size={15} /> Позвонить
                    </button>
                    <button className="btn btn-outline btn-sm" onClick={() => void startCall(true)}>
                        <Icon name="video" size={15} /> Видео
                    </button>
                </div>
            )}
        </Modal>
    );
}
