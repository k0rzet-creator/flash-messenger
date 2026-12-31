import { useEffect, useMemo, useRef, useState } from "react";
import { useStore } from "../store";
import { useUi } from "../uiStore";
import type { Chat, User } from "../types";
import { BrandLogo, Icon } from "../components/Icons";
import { UserName } from "../components/UserName";
import { useCustomStatus } from "../lib/customStatus";
import {
    Avatar,
    ChatSkeleton,
    ConnectionBadge,
    ContextMenu,
    EmptyState,
    useContextMenu,
} from "../components/ui";
import {
    loadChats,
    openChat,
    openDirect,
    joinByUsername,
    searchAll,
    setChatBlocked,
    setChatPinned,
    deleteChat,
    markRead,
    reportChat,
} from "../lib/chats";
import { formatChatDate } from "../lib/format";
import { translateError } from "../lib/errors";
import { useT } from "../lib/i18n";

const SEARCH_TABS = [
    { id: "chats", label: "Чаты" },
    { id: "users", label: "Люди" },
    { id: "groups", label: "Группы" },
    { id: "channels", label: "Каналы" },
] as const;

type SearchType = (typeof SEARCH_TABS)[number]["id"];

const TAB_EN: Record<SearchType, string> = {
    chats: "Chats",
    users: "People",
    groups: "Groups",
    channels: "Channels",
};

function chatTitle(chat: Chat): string {
    if (chat.type === "direct") return chat.other_user?.display_name || chat.other_user?.username || "Чат";
    return chat.name || (chat.type === "group" ? "Группа" : "Канал");
}

export function Sidebar() {
    const chats = useStore((s) => s.chats);
    const customStatus = useCustomStatus();
    const chatsLoading = useStore((s) => s.chatsLoading);
    const activeChatId = useStore((s) => s.activeChatId);
    const online = useStore((s) => s.online);
    const user = useStore((s) => s.user);
    const openSettings = useUi((s) => s.openSettings);
    const openCreateChat = useUi((s) => s.openCreateChat);
    const personalization = useStore((s) => s.personalization);
    const t = useT();

    const [query, setQuery] = useState("");
    const [searchType, setSearchType] = useState<SearchType>("chats");
    const [results, setResults] = useState<Chat[]>([]);
    const [searching, setSearching] = useState(false);
    const [searchError, setSearchError] = useState("");
    const menu = useContextMenu();
    const searchTimer = useRef<number | null>(null);

    useEffect(() => {
        void loadChats().catch(() => undefined);
        const interval = window.setInterval(() => {
            if (document.visibilityState === "visible") void loadChats().catch(() => undefined);
        }, 20_000);
        return () => clearInterval(interval);
    }, []);

    useEffect(() => {
        if (searchTimer.current) clearTimeout(searchTimer.current);
        const q = query.trim();
        if (!q) {
            setResults([]);
            setSearchError("");
            return;
        }
        searchTimer.current = window.setTimeout(async () => {
            setSearching(true);
            try {
                setSearchError("");
                if (searchType === "chats") {
                    const lower = q.toLowerCase();
                    const local = chats.filter((c) => {
                        const title = chatTitle(c).toLowerCase();
                        const uname = (c.username || c.other_user?.username || "").toLowerCase();
                        return title.includes(lower) || uname.includes(lower);
                    });
                    setResults(local);
                } else {
                    const data = await searchAll(q, searchType);
                    setResults(data);
                }
            } catch (e) {
                setSearchError(translateError((e as Error).message));
                setResults([]);
            } finally {
                setSearching(false);
            }
        }, 260);
        return () => {
            if (searchTimer.current) clearTimeout(searchTimer.current);
        };
    }, [query, searchType, chats]);

    const ordered = useMemo(
        () => [...chats].sort((a, b) => b.is_pinned - a.is_pinned || b.created_at - a.created_at),
        [chats]
    );

    const showingSearch = query.trim().length > 0;

    async function onSearchResult(item: Chat) {
        try {
            if (searchType === "users") {
                const chatId = await openDirect(item as unknown as User);
                setQuery("");
                await openChat(chatId);
                return;
            }
            if (searchType === "groups" || searchType === "channels") {
                const local = chats.find((c) => c.id === item.id);
                if (local) {
                    await openChat(local);
                } else if (item.username) {
                    const chatId = await joinByUsername(item.username);
                    await openChat(chatId);
                }
                setQuery("");
                return;
            }
            const local = chats.find((c) => c.id === item.id) || item;
            await openChat(local);
            setQuery("");
        } catch (e) {
            useStore.getState().toast(translateError((e as Error).message), "error");
        }
    }

    function openChatMenu(e: React.MouseEvent, chat: Chat) {
        menu.open(e, [
            {
                label: chat.is_pinned ? "Открепить" : "Закрепить",
                icon: "pin",
                onClick: () => void setChatPinned(chat.id, !chat.is_pinned).catch(() => undefined),
            },
            {
                label: "Отметить прочитанным",
                icon: "checkDouble",
                onClick: () => void markRead(chat.id),
            },
            {
                label: chat.is_blocked ? "Разблокировать" : "Заблокировать",
                icon: "block",
                danger: !chat.is_blocked,
                onClick: () => void setChatBlocked(chat.id, !chat.is_blocked).catch(() => undefined),
            },
            {
                label: "Пожаловаться",
                icon: "info",
                onClick: () => {
                    const reason = window.prompt("Причина жалобы:");
                    if (reason) void reportChat(chat.id, reason).then(() => useStore.getState().toast("Жалоба отправлена"));
                },
            },
            {
                label: "Удалить чат",
                icon: "trash",
                danger: true,
                onClick: () => {
                    if (window.confirm(`Удалить чат «${chatTitle(chat)}»? Это нельзя отменить.`)) {
                        void deleteChat(chat.id);
                    }
                },
            },
        ]);
    }

    return (
        <aside className="sidebar">
            <div className="sidebar-header">
                <div className="brand">
                    <BrandLogo size={36} />
                    Flash
                </div>
                <span className="spacer" />
                <ConnectionBadge />
            </div>

            <div className="sidebar-search">
                <div className="search-wrap">
                    <Icon name="search" size={17} />
                    <input
                        placeholder={t("Поиск чатов и людей", "Search chats and people")}
                        value={query}
                        onChange={(e) => setQuery(e.target.value)}
                        aria-label={t("Поиск", "Search")}
                    />
                    {query && (
                        <button className="search-clear" onClick={() => setQuery("")} aria-label="Очистить">
                            <Icon name="x" size={14} />
                        </button>
                    )}
                </div>
            </div>

            {showingSearch && (
                <div className="search-tabs">
                    {SEARCH_TABS.map((tab) => (
                        <button
                            key={tab.id}
                            className={`chip${searchType === tab.id ? " active" : ""}`}
                            onClick={() => setSearchType(tab.id)}
                        >
                            {t(tab.label, TAB_EN[tab.id])}
                        </button>
                    ))}
                </div>
            )}

            {chatsLoading && chats.length === 0 ? (
                <ChatSkeleton />
            ) : showingSearch ? (
                <div className="chat-list">
                    {searching && <div className="list-loading">Ищем…</div>}
                    {!searching && searchError && <EmptyState icon="info" title="Ошибка поиска" text={searchError} />}
                    {!searching && !searchError && results.length === 0 && (
                        <EmptyState icon="search" title="Ничего не найдено" text="Попробуй другой запрос" />
                    )}
                    {!searching &&
                        results.map((item) => {
                            const isUser = searchType === "users";
                            const chat = item as Chat;
                            const name = isUser
                                ? (item as unknown as User).display_name || (item as unknown as User).username
                                : chatTitle(chat);
                            const sub = isUser
                                ? "@" + (item as unknown as User).username
                                : chat.type === "direct"
                                  ? "@" + (chat.other_user?.username || "")
                                  : chat.type === "group"
                                    ? "Группа"
                                    : "Канал";
                            return (
                                <button key={item.id} className="chat-tile" onClick={() => void onSearchResult(item)}>
                                    <Avatar
                                        user={
                                            isUser
                                                ? (item as unknown as User)
                                                : chat.type === "direct"
                                                  ? chat.other_user
                                                  : { display_name: name, avatar_url: chat.avatar_url }
                                        }
                                        size="md"
                                    />
                                    <span className="chat-tile-main">
                                        <span className="chat-tile-top">
                                            <span className="chat-tile-name">{name}</span>
                                        </span>
                                        <span className="chat-tile-sub">{sub}</span>
                                    </span>
                                    <Icon name={isUser ? "arrowRight" : "arrowRight"} size={15} />
                                </button>
                            );
                        })}
                </div>
            ) : (
                <div className="chat-list">
                    {ordered.length === 0 && (
                        <EmptyState
                            icon="send"
                            title="Пока пусто"
                            text="Начни диалог или создай группу - всё начнётся здесь."
                            action={
                                <button className="btn btn-outline btn-sm" onClick={() => openCreateChat("group")}>
                                    <Icon name="plus" size={15} /> Создать чат
                                </button>
                            }
                        />
                    )}
                    {ordered.map((chat) => {
                        const isDirect = chat.type === "direct";
                        const isSaved = chat.type === "saved";
                        const isOnline = isDirect && !!chat.other_user && !!online[chat.other_user.id];
                        const title = chatTitle(chat);
                        return (
                            <button
                                key={chat.id}
                                className={`chat-tile${activeChatId === chat.id ? " active" : ""}${chat.unread > 0 ? " unread" : ""}`}
                                onClick={() => void openChat(chat)}
                                onContextMenu={(e) => {
                                    e.preventDefault();
                                    openChatMenu(e, chat);
                                }}
                            >
                                <Avatar
                                    user={isDirect ? chat.other_user : { display_name: title, avatar_url: chat.avatar_url }}
                                    size="md"
                                    online={isOnline}
                                />
                                <span className="chat-tile-main">
                                    <span className="chat-tile-top">
                                        <span className="chat-tile-name">
                                            <UserName
                                                name={title}
                                                styleId={isDirect ? chat.other_user?.name_style : null}
                                            />
                                        </span>
                                        {chat.other_user?.badge && <span className="badge">{chat.other_user.badge}</span>}
                                        {chat.is_pinned ? (
                                            <span className="chat-tile-flag">
                                                <Icon name="pin" size={12} />
                                            </span>
                                        ) : null}
                                        {chat.is_muted ? (
                                            <span className="chat-tile-flag">
                                                <Icon name="volumeOff" size={12} />
                                            </span>
                                        ) : null}
                                        {chat.is_blocked ? (
                                            <span className="chat-tile-flag red">
                                                <Icon name="block" size={12} />
                                            </span>
                                        ) : null}
                                        <span style={{ flex: 1 }} />
                                        {chat.unread > 0 && (
                                            <span className="badge">{chat.unread > 99 ? "99+" : chat.unread}</span>
                                        )}
                                    </span>
                                    <span className={`chat-tile-sub${isOnline ? " online" : ""}`}>
                                        {isDirect
                                            ? isOnline
                                                ? personalization.onlineLabel.trim() || t("в сети", "online")
                                                : personalization.awayLabel.trim() || t("не в сети", "offline")
                                            : isSaved
                                              ? t("Сохранённые сообщения", "Saved messages")
                                              : chat.type === "channel"
                                                ? t("Канал", "Channel")
                                                : t("Группа", "Group")}
                                        {!isSaved && chat.role === "admin" && chat.type !== "direct"
                                            ? t(" · админ", " · admin")
                                            : ""}
                                    </span>
                                </span>
                                {!isDirect && (
                                    <span style={{ fontSize: 10, color: "var(--text-muted)", alignSelf: "flex-start" }}>
                                        {formatChatDate(chat.created_at)}
                                    </span>
                                )}
                            </button>
                        );
                    })}
                </div>
            )}

            <div className="sidebar-foot">
                <button className="user-mini" onClick={openSettings}>
                    <Avatar user={user} size="sm" />
                    <span className="user-mini-text">
                        <span className="user-mini-name">
                            <UserName name={user?.display_name || user?.username} styleId={user?.name_style} />
                        </span>
                        <span className="user-mini-username">{customStatus || `@${user?.username}`}</span>
                    </span>
                </button>
                <span className="spacer" />
                <button className="icon-btn" onClick={() => openCreateChat("group")} title="Новый чат" aria-label="Новый чат">
                    <Icon name="plus" size={20} />
                </button>
                <button className="icon-btn" onClick={openSettings} title="Настройки" aria-label="Настройки">
                    <Icon name="settings" size={19} />
                </button>
            </div>

            {menu.menu && <ContextMenu x={menu.menu.x} y={menu.menu.y} items={menu.menu.items} onClose={menu.close} />}
        </aside>
    );
}
