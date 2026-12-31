export type ChatType = "direct" | "group" | "channel" | "saved";

export interface User {
    id: string;
    username: string;
    display_name: string;
    avatar_url?: string | null;
    bio?: string | null;
    badge?: string | null;
    name_style?: string | null;
    created_at?: number;
    last_seen?: number;
    is_admin?: number;
    is_banned?: number;
}

export interface Account {
    token: string;
    user: User;
}

export interface ServerConfig {
    id: string;
    address: string;
    password: string;
    autoLogin: boolean;
    account: Account | null;
}

export interface ServerInfo {
    name: string;
    password_required: boolean;
    registration_open?: boolean;
    captcha_enabled?: boolean;
    captcha_site_key?: string | null;
}

export interface Reaction {
    emoji: string;
    count: number;
    users: string[];
}

export interface Message {
    id: string;
    chat_id: string;
    sender_id: string;
    sender_username: string;
    sender_name_style?: string | null;
    content_encrypted: string;
    iv: string;
    reply_to?: string | null;
    created_at: number;
    file_id?: string | null;
    is_sticker?: number;
    is_pinned?: number;
    kind?: string | null;
    duration?: number | null;
    reactions?: Reaction[];
    edited?: number;
}

export interface DecryptedMessage extends Message {
    text: string;
    pending?: boolean;
    failed?: boolean;
}

export interface Chat {
    id: string;
    name: string | null;
    type: ChatType;
    avatar_url?: string | null;
    bio?: string | null;
    username?: string | null;
    is_public?: number;
    created_at: number;
    last_read_at: number;
    is_pinned: number;
    is_blocked: number;
    role: "admin" | "member";
    is_muted?: number;
    unread: number;
    other_user?: User | null;
    members?: ChatMember[];
}

export interface ChatMember {
    id: string;
    username: string;
    display_name: string;
    avatar_url?: string | null;
    role: "admin" | "member";
    is_muted?: number;
    badge?: string | null;
    name_style?: string | null;
}

export interface ChatInfo {
    id: string;
    name: string;
    type: ChatType;
    username?: string | null;
    bio?: string | null;
    avatar_url?: string | null;
    my_role: "admin" | "member";
    members: ChatMember[];
    is_pinned?: number;
    is_blocked?: number;
    invite_code?: string;
}

export interface Sticker {
    id: string;
    file_id: string;
}

export interface StickerPack {
    id: string;
    name: string;
    creator_id: string;
    is_mine: boolean;
    is_subscribed?: boolean;
    sticker_count?: number;
    stickers: Sticker[];
}

export interface Personalization {
    accent: string;
    wallpaper: string;
    customWallpaper: string;
    theme: "dark" | "light" | "material_you";
    radius: number;
    onlineLabel: string;
    awayLabel: string;
    language: "ru" | "en";
    snow: boolean;
}

export interface InviteInfo {
    code: string;
    name?: string | null;
    username?: string | null;
    bio?: string | null;
    avatar_url?: string | null;
}

export interface ReadMark {
    user_id: string;
    last_read_at: number;
}

export type WsStatus = "idle" | "connecting" | "online" | "offline";

export interface CallPeer {
    id: string;
    username: string;
    display_name: string;
    avatar_url?: string;
}

export type CallPhase = "idle" | "ringing-out" | "ringing-in" | "connecting" | "active" | "ended";

export interface CallState {
    phase: CallPhase;
    callId: string | null;
    peer: CallPeer | null;
    isVideo: boolean;
    isCaller: boolean;
    muted: boolean;
    cameraOff: boolean;
    minimized: boolean;
    startedAt: number;
    reason?: string;
}

export interface Toast {
    id: number;
    text: string;
    kind: "info" | "error" | "success";
}
