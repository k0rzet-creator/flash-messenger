import { create } from "zustand";
import type { Chat, StickerPack, User } from "./types";

export interface MediaItem {
    url: string;
    kind: "image" | "video";
    name?: string;
    messageId?: string;
}

interface UiStore {
    settingsOpen: boolean;
    profileUser: User | null;
    media: MediaItem | null;
    createChatType: "group" | "channel" | null;
    addServerOpen: boolean;
    packViewer: StickerPack | null;
    sidebarSearchFocused: boolean;

    openSettings: () => void;
    closeSettings: () => void;
    openProfile: (user: User | null) => void;
    closeProfile: () => void;
    openMedia: (item: MediaItem) => void;
    closeMedia: () => void;
    openCreateChat: (type: "group" | "channel") => void;
    closeCreateChat: () => void;
    setAddServerOpen: (v: boolean) => void;
    openPackViewer: (pack: StickerPack) => void;
    closePackViewer: () => void;
}

export const useUi = create<UiStore>()((set) => ({
    settingsOpen: false,
    profileUser: null,
    media: null,
    createChatType: null,
    addServerOpen: false,
    packViewer: null,
    sidebarSearchFocused: false,

    openSettings: () => set({ settingsOpen: true }),
    closeSettings: () => set({ settingsOpen: false }),
    openProfile: (profileUser) => set({ profileUser }),
    closeProfile: () => set({ profileUser: null }),
    openMedia: (media) => set({ media }),
    closeMedia: () => set({ media: null }),
    openCreateChat: (createChatType) => set({ createChatType }),
    closeCreateChat: () => set({ createChatType: null }),
    setAddServerOpen: (addServerOpen) => set({ addServerOpen }),
    openPackViewer: (packViewer) => set({ packViewer }),
    closePackViewer: () => set({ packViewer: null }),
}));

export type UiChat = Chat;
