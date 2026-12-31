import { useEffect } from "react";
import { useStore, applyPersonalization } from "./store";
import { bootstrap, expireSession, refreshMe } from "./lib/session";
import { openChat, loadChats } from "./lib/chats";
import { live } from "./lib/live";
import { syncPush } from "./lib/push";
import { AuthScreen } from "./screens/AuthScreen";
import { Sidebar } from "./screens/Sidebar";
import { ChatPane } from "./screens/ChatPane";
import { Settings } from "./screens/Settings";
import { SnowOverlay } from "./components/SnowOverlay";
import { CallOverlay } from "./components/CallOverlay";
import { MediaViewer } from "./components/MediaViewer";
import { ProfileModal } from "./components/ProfileModal";
import { CreateChatModal } from "./components/CreateChatModal";
import { Toasts } from "./components/ui";
import { BrandLogo } from "./components/Icons";

function readChatFromUrl(): string | null {
    const params = new URLSearchParams(window.location.search);
    const id = params.get("chat");
    return id || null;
}

export function App() {
    const ready = useStore((s) => s.ready);
    const authorized = useStore((s) => s.authorized);
    const activeChatId = useStore((s) => s.activeChatId);
    const personalization = useStore((s) => s.personalization);

    useEffect(() => {
        applyPersonalization(personalization);
        // eslint-disable-next-line react-hooks/exhaustive-deps
    }, []);

    useEffect(() => {
        void bootstrap();
    }, []);

    // Any request or socket can discover that the saved token is dead.
    useEffect(() => {
        const onExpired = () => expireSession();
        window.addEventListener("flash:session-expired", onExpired);
        return () => window.removeEventListener("flash:session-expired", onExpired);
    }, []);

    // Reconnect the socket whenever the session becomes authorized.
    useEffect(() => {
        if (authorized) live.connect();
        if (authorized) void syncPush();
    }, [authorized]);

    // Restore the chat from the URL once chats are available.
    useEffect(() => {
        if (!authorized) return;
        const id = readChatFromUrl();
        if (!id) return;
        let cancelled = false;
        void (async () => {
            try {
                const chats = await loadChats();
                if (cancelled) return;
                const chat = chats.find((c) => c.id === id);
                if (chat) await openChat(chat);
            } catch {
                /* ignore */
            }
        })();
        return () => {
            cancelled = true;
        };
    }, [authorized]);

    useEffect(() => {
        function onOpen(event: Event) {
            const detail = (event as CustomEvent<string>).detail;
            if (!detail) return;
            void loadChats()
                .then((chats) => {
                    const chat = chats.find((c) => c.id === detail);
                    if (chat) return openChat(chat);
                    return openChat(detail).catch(() => undefined);
                })
                .catch(() => undefined);
        }
        function onRefresh() {
            void refreshMe().catch(() => undefined);
        }
        window.addEventListener("flash:open-chat", onOpen);
        window.addEventListener("flash:refresh-me", onRefresh);
        return () => {
            window.removeEventListener("flash:open-chat", onOpen);
            window.removeEventListener("flash:refresh-me", onRefresh);
        };
    }, []);

    // Service worker push notifications ask the app to open a specific chat.
    useEffect(() => {
        if (!("serviceWorker" in navigator)) return;
        const onMessage = (event: MessageEvent) => {
            const data = event.data as { type?: string; chat_id?: string } | null;
            if (data?.type === "FLASH_OPEN_CHAT" && data.chat_id) {
                window.dispatchEvent(new CustomEvent("flash:open-chat", { detail: data.chat_id }));
            }
        };
        navigator.serviceWorker.addEventListener("message", onMessage);
        return () => navigator.serviceWorker.removeEventListener("message", onMessage);
    }, []);

    // Mobile hardware/browser back should close the open chat instead of leaving the app.
    useEffect(() => {
        function onPop() {
            const store = useStore.getState();
            if (store.activeChatId) {
                store.setActiveChatId(null);
                store.setMessages([]);
                store.setChatInfo(null);
            }
        }
        window.addEventListener("popstate", onPop);
        return () => window.removeEventListener("popstate", onPop);
    }, []);

    if (!ready) {
        return (
            <div className="splash">
                <div className="brand">
                    <BrandLogo size={42} />
                    Flash
                </div>
                <div className="spinner-ring" />
            </div>
        );
    }

    if (!authorized) {
        return (
            <>
                <AuthScreen />
                <SnowOverlay />
                <Toasts />
            </>
        );
    }

    return (
        <>
            <div className={`app${activeChatId ? " chat-open" : ""}`}>
                <Sidebar />
                <ChatPane />
            </div>
            <Settings />
            <ProfileModal />
            <CreateChatModal />
            <MediaViewer />
            <CallOverlay />
            <SnowOverlay />
            <Toasts />
        </>
    );
}
