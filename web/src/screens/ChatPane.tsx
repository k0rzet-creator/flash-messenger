import { useEffect, useRef, useState } from "react";
import type { Chat, ChatInfo, DecryptedMessage } from "../types";
import { useStore } from "../store";
import { useUi } from "../uiStore";
import { Icon } from "../components/Icons";
import { Avatar, ContextMenu, EmptyState, Modal, Sheet, Spinner, useContextMenu } from "../components/ui";
import type { MenuEntry } from "../components/ui";
import { MessageBubble } from "../components/MessageBubble";
import { UserName } from "../components/UserName";
import { Composer } from "../components/Composer";
import {
    deleteChat,
    deleteMessage,
    editMessage,
    loadOlderMessages,
    manageMember,
    openChat,
    reportMessage,
    setChatBlocked,
    setChatPinned,
    updateChatInfo,
    reactToMessage,
    regenerateInvite,
    resolveReply,
} from "../lib/chats";
import { startCall } from "../lib/calls";
import { formatDateDivider, formatLastSeen, plural } from "../lib/format";
import { translateError } from "../lib/errors";
import { useT } from "../lib/i18n";

const QUICK_REACTIONS = ["❤️", "🔥", "😂", "👍", "😮", "😢"];

function dayKey(ts: number) {
    const d = new Date(ts);
    return `${d.getFullYear()}-${d.getMonth()}-${d.getDate()}`;
}

export function ChatPane() {
    const activeChatId = useStore((s) => s.activeChatId);
    const chats = useStore((s) => s.chats);
    const chatInfo = useStore((s) => s.chatInfo);
    const messages = useStore((s) => s.messages);
    const messagesLoading = useStore((s) => s.messagesLoading);
    const hasMore = useStore((s) => s.hasMore);
    const typing = useStore((s) => s.typing);
    const online = useStore((s) => s.online);
    const user = useStore((s) => s.user);
    const personalization = useStore((s) => s.personalization);
    const t = useT();

    const openProfile = useUi((s) => s.openProfile);
    const menu = useContextMenu();

    const chat = chats.find((c) => c.id === activeChatId) || null;
    const [replyTo, setReplyTo] = useState<DecryptedMessage | null>(null);
    const [reactionTarget, setReactionTarget] = useState<DecryptedMessage | null>(null);
    const [infoOpen, setInfoOpen] = useState(false);
    const [editOpen, setEditOpen] = useState(false);
    const [atBottom, setAtBottom] = useState(true);
    const [newCount, setNewCount] = useState(0);
    const listRef = useRef<HTMLDivElement>(null);
    const prevCount = useRef(0);
    const loadingOlder = useRef(false);

    useEffect(() => {
        setReplyTo(null);
        setInfoOpen(false);
        setEditOpen(false);
        setAtBottom(true);
        setNewCount(0);
    }, [activeChatId]);

    useEffect(() => {
        const el = listRef.current;
        if (!el) return;
        if (messages.length > prevCount.current) {
            const last = messages[messages.length - 1];
            const mine = last?.sender_id === user?.id;
            if (atBottom || mine || prevCount.current === 0) {
                el.scrollTop = el.scrollHeight;
                setNewCount(0);
            } else {
                setNewCount((n) => n + (messages.length - prevCount.current));
            }
        }
        prevCount.current = messages.length;
    }, [messages, atBottom, user?.id]);

    if (!chat) {
        return (
            <section className="chat-pane">
                <div className="chat-empty">
                    <div className="chat-empty-icon">
                        <Icon name="send" size={38} />
                    </div>
                    <h2>{t("Выбери чат", "Pick a chat")}</h2>
                    <p>{t(
                        "Слева список твоих диалогов, групп и каналов. Или найди кого-нибудь через поиск.",
                        "Your chats, groups and channels are on the left. Or find someone with search."
                    )}</p>
                </div>
            </section>
        );
    }

    const isDirect = chat.type === "direct";
    const isSaved = chat.type === "saved";
    const title = isSaved
        ? t("Избранное", "Saved")
        : isDirect
          ? chat.other_user?.display_name || chat.other_user?.username || "Чат"
          : chat.name || "Чат";
    const isOnline = isDirect && !!chat.other_user && !!online[chat.other_user.id];
    const status = isSaved
        ? t("сохранённые сообщения", "saved messages")
        : isDirect
          ? isOnline
              ? personalization.onlineLabel.trim() || t("в сети", "online")
              : chat.other_user?.last_seen
                ? formatLastSeen(chat.other_user.last_seen, personalization.awayLabel, personalization.language)
                : t("не в сети", "offline")
          : chat.type === "channel"
            ? "Канал"
            : `${chatInfo?.members.length || 0} ${plural(chatInfo?.members.length || 0, "участник", "участника", "участников")}`;

    const pinned = [...messages].reverse().find((m) => m.is_pinned);

    function openMessageMenu(e: React.MouseEvent, message: DecryptedMessage) {
        const isMine = message.sender_id === user?.id;
        const isAdmin = chat!.type !== "direct" && chat!.type !== "saved" && chat!.role === "admin";
        const items: MenuEntry[] = [
            {
                label: "Ответить",
                icon: "reply",
                onClick: () => setReplyTo(message),
            },
            {
                label: "Реакция",
                icon: "smile",
                onClick: () => setReactionTarget(message),
            },
        ];
        if (isMine) {
            items.push({
                label: "Изменить",
                icon: "edit",
                onClick: async () => {
                    const next = window.prompt("Новый текст:", message.text);
                    if (next === null || !next.trim()) return;
                    try {
                        await editMessage(message.id, next.trim());
                    } catch (err) {
                        useStore.getState().toast(translateError((err as Error).message), "error");
                    }
                },
            });
        }
        if (isMine || isAdmin) {
            items.push({
                label: "Удалить",
                icon: "trash",
                danger: true,
                onClick: async () => {
                    if (!window.confirm("Удалить сообщение?")) return;
                    try {
                        await deleteMessage(message.id);
                    } catch (err) {
                        useStore.getState().toast(translateError((err as Error).message), "error");
                    }
                },
            });
        }
        if (isAdmin) {
            items.push({
                label: message.is_pinned ? "Открепить" : "Закрепить",
                icon: "pin",
                onClick: async () => {
                    try {
                        const { pinMessage } = await import("../lib/chats");
                        await pinMessage(message.id);
                    } catch (err) {
                        useStore.getState().toast(translateError((err as Error).message), "error");
                    }
                },
            });
        }
        items.push({
            label: "Пожаловаться",
            icon: "info",
            onClick: () => {
                const reason = window.prompt("Причина жалобы:");
                if (!reason) return;
                void reportMessage(message.id, reason).then(() =>
                    useStore.getState().toast("Жалоба отправлена", "success")
                );
            },
        });
        menu.open(e, items);
    }

    function openChatMenu(e: React.MouseEvent) {
        const saved = chat!.type === "saved";
        menu.open(e, [
            ...(saved
                ? []
                : chat!.type !== "direct"
                ? [
                      {
                          label: "Информация о чате",
                          icon: "info",
                          onClick: () => setInfoOpen(true),
                      },
                  ]
                : [
                      {
                          label: "Профиль",
                          icon: "user",
                          onClick: () => chat!.other_user && openProfile(chat!.other_user),
                      },
                  ]),
            {
                label: chat!.is_pinned ? "Открепить" : "Закрепить",
                icon: "pin",
                onClick: () => void setChatPinned(chat!.id, !chat!.is_pinned).catch(() => undefined),
            },
            ...(saved
                ? []
                : [
                      {
                          label: chat!.is_blocked ? "Разблокировать" : "Заблокировать",
                          icon: "block",
                          danger: !chat!.is_blocked,
                          onClick: () => void setChatBlocked(chat!.id, !chat!.is_blocked).catch(() => undefined),
                      },
                      {
                          label: "Ссылка-приглашение",
                          icon: "link",
                          onClick: async () => {
                              try {
                                  const code = await regenerateInvite(chat!.id);
                                  await navigator.clipboard.writeText(window.location.origin + "/join/" + code);
                                  useStore.getState().toast("Ссылка скопирована", "success");
                              } catch (err) {
                                  useStore.getState().toast(translateError((err as Error).message), "error");
                              }
                          },
                      },
                      {
                          label: "Удалить чат",
                          icon: "trash",
                          danger: true,
                          onClick: () => {
                              if (!window.confirm("Удалить чат навсегда?")) return;
                              void deleteChat(chat!.id).catch((err) =>
                                  useStore.getState().toast(translateError((err as Error).message), "error")
                              );
                          },
                      },
                  ]),
        ]);
    }

    const typingUser = typing[chat.id];

    return (
        <section className="chat-pane">
            <header className="chat-header">
                <button
                    className="icon-btn back-btn"
                    onClick={() => useStore.getState().setActiveChatId(null)}
                    aria-label="Назад"
                >
                    <Icon name="arrowLeft" size={20} />
                </button>
                <button
                    className="chat-header-info"
                    onClick={() => {
                        if (isSaved) return;
                        if (isDirect) {
                            if (chat.other_user) openProfile(chat.other_user);
                        } else setInfoOpen(true);
                    }}
                >
                    <Avatar
                        user={isDirect ? chat.other_user : { display_name: title, avatar_url: chat.avatar_url }}
                        size="sm"
                        online={isOnline}
                    />
                    <span style={{ minWidth: 0 }}>
                        <span className="chat-header-name">
                            <UserName
                                name={title}
                                styleId={isDirect ? chat.other_user?.name_style : null}
                            />
                            {chat.other_user?.badge && <span className="badge">{chat.other_user.badge}</span>}
                        </span>
                        <span className={`chat-header-status${isOnline ? " online" : ""}`}>{status}</span>
                    </span>
                </button>
                <span className="spacer" />
                <div className="chat-header-actions">
                    {isDirect && (
                        <>
                            <button
                                className="icon-btn"
                                onClick={() => void startCall(false)}
                                title="Аудиозвонок"
                                aria-label="Аудиозвонок"
                            >
                                <Icon name="phone" size={18} />
                            </button>
                            <button
                                className="icon-btn"
                                onClick={() => void startCall(true)}
                                title="Видеозвонок"
                                aria-label="Видеозвонок"
                            >
                                <Icon name="video" size={19} />
                            </button>
                        </>
                    )}
                    <button className="icon-btn" onClick={openChatMenu} aria-label="Ещё">
                        <Icon name="more" size={19} />
                    </button>
                </div>
            </header>

            {pinned && (
                <div
                    className="pinned-bar"
                    onClick={() => {
                        const el = document.querySelector(`[data-msg-id="${pinned.id}"]`);
                        el?.scrollIntoView({ behavior: "smooth", block: "center" });
                    }}
                >
                    <Icon name="pin" size={14} />
                    <span className="txt">{pinned.text || (pinned.is_sticker ? "Стикер" : "Файл")}</span>
                </div>
            )}

            <div
                className="messages"
                ref={listRef}
                onScroll={(e) => {
                    const el = e.currentTarget;
                    const bottom = el.scrollHeight - el.scrollTop - el.clientHeight < 80;
                    setAtBottom(bottom);
                    if (bottom) setNewCount(0);
                    if (el.scrollTop < 60 && hasMore && !loadingOlder.current) {
                        const prevHeight = el.scrollHeight;
                        loadingOlder.current = true;
                        void loadOlderMessages()
                            .then(() => {
                                requestAnimationFrame(() => {
                                    el.scrollTop = el.scrollHeight - prevHeight + 60;
                                });
                            })
                            .finally(() => {
                                loadingOlder.current = false;
                            });
                    }
                }}
            >
                {hasMore && (
                    <button
                        className="load-more"
                        onClick={() => {
                            const el = listRef.current;
                            const prevHeight = el?.scrollHeight || 0;
                            void loadOlderMessages().then(() => {
                                if (el) el.scrollTop = el.scrollHeight - prevHeight + 60;
                            });
                        }}
                    >
                        Загрузить ещё
                    </button>
                )}
                {messagesLoading && messages.length === 0 && (
                    <div className="messages-loading">
                        <Spinner size={22} />
                    </div>
                )}
                {messages.map((message, index) => {
                    const prev = messages[index - 1];
                    const sameDay = prev && dayKey(prev.created_at) === dayKey(message.created_at);
                    const grouped =
                        prev &&
                        sameDay &&
                        prev.sender_id === message.sender_id &&
                        message.created_at - prev.created_at < 5 * 60_000;
                    const member = chatInfo?.members.find((m) => m.username === message.sender_username);
                    const isMine = message.sender_id === user?.id;
                    return (
                        <div key={message.id} style={{ display: "contents" }}>
                            {!sameDay && <div className="day-divider">{formatDateDivider(message.created_at)}</div>}
                            <div className={grouped ? "" : "group-start"} style={{ display: "contents" }}>
                                <MessageBubble
                                    message={message}
                                    chat={chat}
                                    showAvatar={chat.type !== "direct" && !grouped && !isMine}
                                    showAuthor={chat.type !== "direct" && !grouped && !isMine}
                                    member={member}
                                    onReply={setReplyTo}
                                    onContextMenu={openMessageMenu}
                                />
                            </div>
                        </div>
                    );
                })}
            </div>

            {newCount > 0 && (
                <button
                    className="new-messages-pill"
                    onClick={() => {
                        const el = listRef.current;
                        if (el) el.scrollTop = el.scrollHeight;
                        setNewCount(0);
                    }}
                >
                    {newCount} новых сообщений
                </button>
            )}

            {!atBottom && newCount === 0 && (
                <button
                    className="scroll-down"
                    onClick={() => {
                        const el = listRef.current;
                        if (el) el.scrollTop = el.scrollHeight;
                    }}
                    aria-label="Вниз"
                >
                    <Icon name="arrowDown" size={18} />
                </button>
            )}

            <div className={`typing-line${typingUser ? " on" : ""}`}>
                {typingUser ? (
                    <>
                        <span>@{typingUser} печатает</span>
                        <span className="typing-dots" aria-hidden>
                            <span />
                            <span />
                            <span />
                        </span>
                    </>
                ) : (
                    ""
                )}
            </div>

            <Composer chat={chat} replyTo={replyTo} onCancelReply={() => setReplyTo(null)} />

            {reactionTarget && (
                <Modal title="Реакция" onClose={() => setReactionTarget(null)}>
                    <div className="swatches" style={{ justifyContent: "center", gap: 14 }}>
                        {QUICK_REACTIONS.map((emoji) => (
                            <button
                                key={emoji}
                                className="swatch"
                                style={{ fontSize: 24, display: "grid", placeItems: "center", background: "var(--surface-high)" }}
                                onClick={async () => {
                                    try {
                                        await reactToMessage(reactionTarget.id, emoji);
                                        setReactionTarget(null);
                                    } catch (e) {
                                        useStore.getState().toast(translateError((e as Error).message), "error");
                                    }
                                }}
                            >
                                {emoji}
                            </button>
                        ))}
                    </div>
                </Modal>
            )}

            {infoOpen && chatInfo && (
                <ChatInfoModal
                    chat={chat}
                    info={chatInfo}
                    onClose={() => setInfoOpen(false)}
                    onEdit={() => setEditOpen(true)}
                />
            )}
            {editOpen && chatInfo && (
                <ChatEditModal info={chatInfo} onClose={() => setEditOpen(false)} />
            )}

            {menu.menu && <ContextMenu x={menu.menu.x} y={menu.menu.y} items={menu.menu.items} onClose={menu.close} />}
        </section>
    );
}

function ChatInfoModal({
    chat,
    info,
    onClose,
    onEdit,
}: {
    chat: Chat;
    info: ChatInfo;
    onClose: () => void;
    onEdit: () => void;
}) {
    const [memberSheet, setMemberSheet] = useState<string | null>(null);
    const isAdmin = info.my_role === "admin";

    async function invite() {
        try {
            const code = await regenerateInvite(chat.id);
            await navigator.clipboard.writeText(window.location.origin + "/join/" + code);
            useStore.getState().toast("Ссылка скопирована", "success");
        } catch (e) {
            useStore.getState().toast(translateError((e as Error).message), "error");
        }
    }

    return (
        <Modal title={info.name} onClose={onClose} wide>
            <div className="settings-profile-head">
                <Avatar
                    user={{ display_name: info.name, avatar_url: info.avatar_url }}
                    size="lg"
                />
                <div>
                    <div className="name">{info.name}</div>
                    <div className="username">
                        {info.username ? "@" + info.username : "Приватный чат"} ·{" "}
                        {chat.type === "channel" ? "канал" : "группа"}
                    </div>
                    {info.bio && <div className="username" style={{ marginTop: 4 }}>{info.bio}</div>}
                </div>
            </div>

            <div style={{ display: "flex", gap: 8, flexWrap: "wrap" }}>
                <button className="btn btn-outline btn-sm" onClick={invite}>
                    <Icon name="link" size={14} /> Пригласить
                </button>
                {isAdmin && (
                    <button className="btn btn-outline btn-sm" onClick={onEdit}>
                        <Icon name="edit" size={14} /> Изменить
                    </button>
                )}
                <button
                    className="btn btn-danger btn-sm"
                    onClick={async () => {
                        if (!window.confirm("Удалить чат навсегда?")) return;
                        await deleteChat(chat.id).catch((e) =>
                            useStore.getState().toast(translateError((e as Error).message), "error")
                        );
                        onClose();
                    }}
                >
                    <Icon name="trash" size={14} /> Удалить
                </button>
            </div>

            <div>
                <h4 style={{ fontSize: 12, textTransform: "uppercase", letterSpacing: "0.08em", color: "var(--text-muted)", marginBottom: 8 }}>
                    Участники · {info.members.length}
                </h4>
                <div className="server-list">
                    {info.members.map((member) => (
                        <button
                            key={member.id}
                            className="server-item"
                            onClick={() => isAdmin && setMemberSheet(member.id)}
                        >
                            <Avatar user={member} size="sm" />
                            <span className="info">
                                <span className="name">{member.display_name || member.username}</span>
                                <span className="addr">
                                    @{member.username}
                                    {member.role === "admin" ? " · админ" : ""}
                                    {member.is_muted ? " · мут" : ""}
                                </span>
                            </span>
                            {isAdmin && member.id !== useStore.getState().user?.id && <Icon name="more" size={16} />}
                        </button>
                    ))}
                </div>
            </div>

            {memberSheet && (
                <Sheet title="Управление участником" onClose={() => setMemberSheet(null)}>
                    <button
                        className="sheet-item"
                        onClick={async () => {
                            await manageMember(chat.id, memberSheet, "mute", true).catch(() => undefined);
                            setMemberSheet(null);
                        }}
                    >
                        <span className="ico"><Icon name="volumeOff" size={18} /></span> Замутить
                    </button>
                    <button
                        className="sheet-item"
                        onClick={async () => {
                            await manageMember(chat.id, memberSheet, "mute", false).catch(() => undefined);
                            setMemberSheet(null);
                        }}
                    >
                        <span className="ico"><Icon name="mic" size={18} /></span> Размутить
                    </button>
                    <button
                        className="sheet-item"
                        onClick={async () => {
                            await manageMember(chat.id, memberSheet, "promote", true).catch(() => undefined);
                            setMemberSheet(null);
                        }}
                    >
                        <span className="ico"><Icon name="user" size={18} /></span> Дать админку
                    </button>
                    <button
                        className="sheet-item danger"
                        onClick={async () => {
                            if (!window.confirm("Удалить участника из чата?")) return;
                            await manageMember(chat.id, memberSheet, "kick").catch(() => undefined);
                            setMemberSheet(null);
                        }}
                    >
                        <span className="ico"><Icon name="trash" size={18} /></span> Удалить из чата
                    </button>
                </Sheet>
            )}
        </Modal>
    );
}

function ChatEditModal({ info, onClose }: { info: ChatInfo; onClose: () => void }) {
    const [name, setName] = useState(info.name);
    const [bio, setBio] = useState(info.bio || "");
    const [username, setUsername] = useState(info.username || "");
    const [busy, setBusy] = useState(false);
    return (
        <Modal
            title="Изменить чат"
            onClose={onClose}
            footer={
                <>
                    <button className="btn btn-ghost" onClick={onClose}>
                        Отмена
                    </button>
                    <button
                        className="btn btn-primary"
                        disabled={busy}
                        onClick={async () => {
                            setBusy(true);
                            try {
                                await updateChatInfo(info.id, { name, bio, username });
                                onClose();
                                useStore.getState().toast("Сохранено", "success");
                            } catch (e) {
                                useStore.getState().toast(translateError((e as Error).message), "error");
                            } finally {
                                setBusy(false);
                            }
                        }}
                    >
                        Сохранить
                    </button>
                </>
            }
        >
            <div className="field">
                <label>Название</label>
                <input className="input" value={name} onChange={(e) => setName(e.target.value)} />
            </div>
            <div className="field">
                <label>Описание</label>
                <textarea className="textarea" rows={2} value={bio} onChange={(e) => setBio(e.target.value)} />
            </div>
            <div className="field">
                <label>Публичный username</label>
                <input className="input" value={username} onChange={(e) => setUsername(e.target.value)} placeholder="например, flash_news" />
            </div>
        </Modal>
    );
}
