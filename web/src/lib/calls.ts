import { api } from "./api";
import { useStore } from "../store";
import type { CallPeer, Chat } from "../types";
import { live } from "./live";

const DEFAULT_ICE: RTCIceServer[] = [
    { urls: ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"] },
];
const RING_TIMEOUT = 45_000;
const CONNECT_TIMEOUT = 30_000;
const NOTICE_TIME = 2200;
const ICE_TTL = 6 * 60 * 60 * 1000;

interface Runtime {
    pc: RTCPeerConnection | null;
    local: MediaStream | null;
    remote: MediaStream | null;
    pendingIce: RTCIceCandidateInit[];
    ice: RTCIceServer[] | null;
    iceAt: number;
    ringTimer: number | null;
    connectTimer: number | null;
    noticeTimer: number | null;
    keepalive: number | null;
    restartTimer: number | null;
}

const rt: Runtime = {
    pc: null,
    local: null,
    remote: null,
    pendingIce: [],
    ice: null,
    iceAt: 0,
    ringTimer: null,
    connectTimer: null,
    noticeTimer: null,
    keepalive: null,
    restartTimer: null,
};

let restartAttempts = 0;

type MediaListener = () => void;
const mediaListeners = new Set<MediaListener>();

export function subscribeCallMedia(fn: MediaListener) {
    mediaListeners.add(fn);
    return () => {
        mediaListeners.delete(fn);
    };
}

function emitMedia() {
    mediaListeners.forEach((fn) => fn());
}

export function getCallMedia() {
    return { local: rt.local, remote: rt.remote };
}

function peerName(peer: CallPeer | null) {
    return peer?.display_name || peer?.username || "Собеседник";
}

async function getIceServers(): Promise<RTCIceServer[]> {
    if (rt.ice && Date.now() - rt.iceAt < ICE_TTL) return rt.ice;
    try {
        const data = await api<{ ice_servers: RTCIceServer[] }>("/api/ice");
        if (Array.isArray(data.ice_servers) && data.ice_servers.length) {
            rt.ice = data.ice_servers;
            rt.iceAt = Date.now();
        }
    } catch {
        /* use default */
    }
    if (!rt.ice) rt.ice = DEFAULT_ICE;
    return rt.ice;
}

async function getLocalMedia(video: boolean): Promise<MediaStream> {
    if (!navigator.mediaDevices?.getUserMedia) {
        const err = new Error("media_unsupported");
        err.name = "NotSupportedError";
        throw err;
    }
    const audio = { echoCancellation: true, noiseSuppression: true, autoGainControl: true };
    try {
        return await navigator.mediaDevices.getUserMedia({
            audio,
            video: video ? { width: { ideal: 1280 }, height: { ideal: 720 }, facingMode: "user" } : false,
        });
    } catch (e) {
        if (
            video &&
            ["NotFoundError", "OverconstrainedError", "NotReadableError", "NotSupportedError"].includes(
                (e as Error).name
            )
        ) {
            return navigator.mediaDevices.getUserMedia({ audio, video: false });
        }
        throw e;
    }
}

/* ---------- ringtone ---------- */

let audioCtx: AudioContext | null = null;
let ringInterval: number | null = null;

function ringCtx(): AudioContext | null {
    if (!audioCtx) {
        const Ctx =
            window.AudioContext ||
            (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
        if (!Ctx) return null;
        audioCtx = new Ctx();
    }
    if (audioCtx.state === "suspended") void audioCtx.resume();
    return audioCtx;
}

function startRingtone() {
    stopRingtone();
    const ctx = ringCtx();
    if (!ctx) return;
    const play = () => {
        if (!ctx) return;
        const now = ctx.currentTime;
        const notes = [
            { f: 740, t: 0, d: 0.22, v: 0.12 },
            { f: 932, t: 0.22, d: 0.44, v: 0.12 },
            { f: 1108, t: 0.66, d: 0.6, v: 0.08 },
        ];
        for (const note of notes) {
            const osc = ctx.createOscillator();
            const gain = ctx.createGain();
            osc.type = "triangle";
            osc.frequency.value = note.f;
            const start = now + note.t;
            gain.gain.setValueAtTime(0, start);
            gain.gain.linearRampToValueAtTime(note.v, start + 0.02);
            gain.gain.exponentialRampToValueAtTime(0.001, start + note.d);
            osc.connect(gain).connect(ctx.destination);
            osc.start(start);
            osc.stop(start + note.d + 0.05);
        }
    };
    play();
    ringInterval = window.setInterval(play, 2600);
}

function stopRingtone() {
    if (ringInterval) {
        clearInterval(ringInterval);
        ringInterval = null;
    }
}

/* ---------- connection ---------- */

function send(payload: Record<string, unknown>) {
    live.send(payload);
}

function clearRestartTimer() {
    if (rt.restartTimer) {
        clearTimeout(rt.restartTimer);
        rt.restartTimer = null;
    }
}

function restartIce() {
    const pc = rt.pc;
    const call = useStore.getState().call;
    if (!pc || !call.isCaller || !call.callId || call.phase !== "active") return;
    if (!pc.remoteDescription) return;
    if (restartAttempts >= 4) {
        endWithNotice("Соединение потеряно");
        return;
    }
    restartAttempts += 1;
    void (async () => {
        try {
            const offer = await pc.createOffer({ iceRestart: true });
            await pc.setLocalDescription(offer);
            send({ type: "call_offer", call_id: call.callId, sdp: pc.localDescription });
        } catch {
            /* ignore: next attempt will retry */
        }
    })();
}

/**
 * WebRTC media does not depend on the signalling WebSocket. If the media
 * connection drops (Wi-Fi switch, NAT rebinding, TURN allocation renewal),
 * try an ICE restart instead of immediately ending the call. The caller
 * renegotiates; the callee answers.
 */
function scheduleRestart(delay: number) {
    if (rt.restartTimer) return;
    if (useStore.getState().call.phase !== "active") return;
    rt.restartTimer = window.setTimeout(() => {
        rt.restartTimer = null;
        const call = useStore.getState().call;
        if (call.phase !== "active" || !rt.pc) return;
        if (rt.pc.connectionState === "connected") return;
        if (call.isCaller) {
            restartIce();
            if (useStore.getState().call.phase === "active") scheduleRestart(6000);
        } else {
            // The caller drives the ICE restart. Give it a few rounds before
            // deciding that the call is really gone.
            if (restartAttempts >= 4) {
                endWithNotice("Соединение потеряно");
                return;
            }
            restartAttempts += 1;
            scheduleRestart(7000);
        }
    }, delay);
}

function createPeerConnection() {
    const pc = new RTCPeerConnection({
        iceServers: rt.ice || DEFAULT_ICE,
        bundlePolicy: "max-bundle",
    });
    pc.onicecandidate = (e) => {
        if (e.candidate) {
            send({
                type: "call_ice",
                call_id: useStore.getState().call.callId,
                candidate: e.candidate.toJSON(),
            });
        }
    };
    pc.ontrack = (e) => {
        if (e.streams?.[0]) rt.remote = e.streams[0];
        else {
            if (!rt.remote) rt.remote = new MediaStream();
            rt.remote.addTrack(e.track);
        }
        emitMedia();
    };
    pc.onconnectionstatechange = () => {
        if (rt.pc !== pc) return;
        const state = pc.connectionState;
        if (state === "connected") {
            clearRestartTimer();
            restartAttempts = 0;
            onConnected();
        } else if (state === "disconnected") {
            scheduleRestart(4000);
        } else if (state === "failed") {
            if (useStore.getState().call.phase === "active") {
                scheduleRestart(1000);
            } else {
                send({
                    type: "call_end",
                    call_id: useStore.getState().call.callId,
                    reason: "connection_failed",
                });
                endWithNotice("Не удалось соединиться");
            }
        }
    };
    if (rt.local) rt.local.getTracks().forEach((track) => pc.addTrack(track, rt.local!));
    return pc;
}

function flushIce() {
    if (!rt.pc || !rt.pc.remoteDescription) return;
    const list = rt.pendingIce.splice(0);
    list.forEach((c) => {
        rt.pc?.addIceCandidate(new RTCIceCandidate(c)).catch(() => undefined);
    });
}

function onConnected() {
    const call = useStore.getState().call;
    if (call.phase === "active") return;
    if (call.phase !== "connecting") return;
    stopRingtone();
    if (rt.ringTimer) clearTimeout(rt.ringTimer);
    if (rt.connectTimer) clearTimeout(rt.connectTimer);
    rt.ringTimer = null;
    rt.connectTimer = null;
    useStore.getState().setCall({ phase: "active", startedAt: Date.now() });
    if (rt.keepalive) clearInterval(rt.keepalive);
    rt.keepalive = window.setInterval(() => send({ type: "ping" }), 20_000);
}

function cleanup() {
    if (rt.ringTimer) clearTimeout(rt.ringTimer);
    if (rt.connectTimer) clearTimeout(rt.connectTimer);
    if (rt.noticeTimer) clearTimeout(rt.noticeTimer);
    if (rt.keepalive) clearInterval(rt.keepalive);
    clearRestartTimer();
    restartAttempts = 0;
    rt.ringTimer = null;
    rt.connectTimer = null;
    rt.noticeTimer = null;
    rt.keepalive = null;
    stopRingtone();
    if (rt.pc) {
        rt.pc.onicecandidate = null;
        rt.pc.ontrack = null;
        rt.pc.onconnectionstatechange = null;
        try {
            rt.pc.close();
        } catch {
            /* ignore */
        }
    }
    rt.pc = null;
    rt.local?.getTracks().forEach((t) => {
        try {
            t.stop();
        } catch {
            /* ignore */
        }
    });
    rt.local = null;
    rt.remote = null;
    rt.pendingIce = [];
    emitMedia();
}

function resetCall() {
    cleanup();
    useStore.getState().resetCall();
}

function showNotice(text: string, peer: CallPeer | null, isVideo = false) {
    cleanup();
    useStore.getState().setCall({
        phase: "ended",
        peer,
        isVideo,
        reason: text,
        callId: null,
        isCaller: false,
        minimized: false,
        startedAt: 0,
        muted: false,
        cameraOff: false,
    });
    rt.noticeTimer = window.setTimeout(() => {
        rt.noticeTimer = null;
        if (useStore.getState().call.phase === "ended") useStore.getState().resetCall();
    }, NOTICE_TIME);
}

function endWithNotice(text: string) {
    const peer = useStore.getState().call.peer;
    const isVideo = useStore.getState().call.isVideo;
    showNotice(text, peer, isVideo);
}

export async function startCall(video: boolean) {
    const store = useStore.getState();
    const call = store.call;
    if (call.phase !== "idle" && call.phase !== "ended") {
        store.toast("Ты уже в звонке");
        return;
    }
    const chat = store.chats.find((c) => c.id === store.activeChatId) as Chat | undefined;
    if (!chat?.other_user) {
        store.toast("Звонки доступны в личных чатах");
        return;
    }
    if (store.wsStatus !== "online") {
        store.toast("Нет соединения с сервером", "error");
        return;
    }

    const peer: CallPeer = {
        id: chat.other_user.id,
        username: chat.other_user.username,
        display_name: chat.other_user.display_name,
        avatar_url: chat.other_user.avatar_url || undefined,
    };

    store.setCall({
        phase: "ringing-out",
        callId: crypto.randomUUID(),
        peer,
        isVideo: video,
        isCaller: true,
        muted: false,
        cameraOff: false,
        minimized: false,
        startedAt: 0,
        reason: undefined,
    });

    try {
        rt.local = await getLocalMedia(video);
    } catch {
        endWithNotice("Нет доступа к камере или микрофону");
        return;
    }

    await getIceServers();
    rt.pc = createPeerConnection();
    emitMedia();

    const callId = useStore.getState().call.callId;
    send({ type: "call_invite", call_id: callId, to: peer.id, chat_id: chat.id, call_type: video ? "video" : "audio" });
    rt.ringTimer = window.setTimeout(() => {
        rt.ringTimer = null;
        send({ type: "call_end", call_id: callId, reason: "no_answer" });
        endWithNotice("Нет ответа");
    }, RING_TIMEOUT);
}

export async function acceptCall() {
    const store = useStore.getState();
    const call = store.call;
    if (call.phase !== "ringing-in") return;
    if (rt.ringTimer) clearTimeout(rt.ringTimer);
    rt.ringTimer = null;
    stopRingtone();
    store.setCall({ phase: "connecting" });

    try {
        rt.local = await getLocalMedia(call.isVideo);
    } catch {
        send({ type: "call_reject", call_id: call.callId, reason: "no_media" });
        endWithNotice("Нет доступа к камере или микрофону");
        return;
    }
    await getIceServers();
    rt.pc = createPeerConnection();
    emitMedia();
    send({ type: "call_accept", call_id: call.callId });
}

export function declineCall() {
    const call = useStore.getState().call;
    if (call.phase !== "ringing-in") return;
    send({ type: "call_reject", call_id: call.callId, reason: "rejected" });
    resetCall();
}

export function hangUp() {
    const call = useStore.getState().call;
    if (call.phase === "ringing-in") {
        declineCall();
        return;
    }
    if (call.callId && call.phase !== "ended") {
        send({ type: "call_end", call_id: call.callId, reason: "ended" });
    }
    resetCall();
}

export function toggleMute() {
    if (!rt.local) return;
    const call = useStore.getState().call;
    const muted = !call.muted;
    rt.local.getAudioTracks().forEach((t) => (t.enabled = !muted));
    useStore.getState().setCall({ muted });
}

export function toggleCamera() {
    if (!rt.local) return;
    const call = useStore.getState().call;
    const cameraOff = !call.cameraOff;
    rt.local.getVideoTracks().forEach((t) => (t.enabled = !cameraOff));
    useStore.getState().setCall({ cameraOff });
    emitMedia();
}

export function minimizeCall() {
    useStore.getState().setCall({ minimized: true });
}

export function maximizeCall() {
    useStore.getState().setCall({ minimized: false });
}

async function onAccepted() {
    const call = useStore.getState().call;
    if (!rt.pc || !call.isCaller || call.phase !== "ringing-out") return;
    if (rt.ringTimer) clearTimeout(rt.ringTimer);
    rt.ringTimer = null;
    useStore.getState().setCall({ phase: "connecting" });
    rt.connectTimer = window.setTimeout(() => {
        rt.connectTimer = null;
        if (useStore.getState().call.phase === "connecting") {
            send({ type: "call_end", call_id: call.callId, reason: "timeout" });
            endWithNotice("Не удалось соединиться");
        }
    }, CONNECT_TIMEOUT);
    try {
        const offer = await rt.pc.createOffer();
        await rt.pc.setLocalDescription(offer);
        send({ type: "call_offer", call_id: call.callId, sdp: rt.pc.localDescription });
    } catch {
        send({ type: "call_end", call_id: call.callId, reason: "error" });
        endWithNotice("Ошибка соединения");
    }
}

async function onOffer(sdp: RTCSessionDescriptionInit) {
    const call = useStore.getState().call;
    if (!rt.pc || call.isCaller) return;
    if (call.phase === "connecting") {
        rt.connectTimer = window.setTimeout(() => {
            rt.connectTimer = null;
            if (useStore.getState().call.phase === "connecting") {
                send({ type: "call_end", call_id: call.callId, reason: "timeout" });
                endWithNotice("Не удалось соединиться");
            }
        }, CONNECT_TIMEOUT);
    }
    try {
        await rt.pc.setRemoteDescription(new RTCSessionDescription(sdp));
        flushIce();
        const answer = await rt.pc.createAnswer();
        await rt.pc.setLocalDescription(answer);
        send({ type: "call_answer", call_id: call.callId, sdp: rt.pc.localDescription });
    } catch {
        send({ type: "call_end", call_id: call.callId, reason: "error" });
        endWithNotice("Ошибка соединения");
    }
}

async function onAnswer(sdp: RTCSessionDescriptionInit) {
    if (!rt.pc) return;
    try {
        await rt.pc.setRemoteDescription(new RTCSessionDescription(sdp));
        flushIce();
    } catch {
        /* ignore */
    }
}

async function onIce(candidate: RTCIceCandidateInit) {
    if (!rt.pc) return;
    if (!rt.pc.remoteDescription) {
        rt.pendingIce.push(candidate);
        return;
    }
    try {
        await rt.pc.addIceCandidate(new RTCIceCandidate(candidate));
    } catch {
        /* ignore */
    }
}

function handleInvite(data: Record<string, unknown>) {
    const from = data.from as CallPeer | undefined;
    const callId = data.call_id as string;
    if (!from || !callId) return;
    const call = useStore.getState().call;
    if (call.phase !== "idle" && call.phase !== "ended") {
        send({ type: "call_busy", call_id: callId });
        return;
    }
    rt.pendingIce = [];
    useStore.getState().setCall({
        phase: "ringing-in",
        callId,
        isCaller: false,
        isVideo: data.call_type === "video",
        peer: from,
        muted: false,
        cameraOff: false,
        minimized: false,
        startedAt: 0,
        reason: undefined,
    });
    startRingtone();
    if (rt.ringTimer) clearTimeout(rt.ringTimer);
    rt.ringTimer = window.setTimeout(() => {
        rt.ringTimer = null;
        send({ type: "call_reject", call_id: callId, reason: "no_answer" });
        endWithNotice("Пропущенный звонок");
    }, RING_TIMEOUT);
}

export function handleCallSignal(data: Record<string, unknown>) {
    const type = data.type as string;
    const call = useStore.getState().call;
    const sameCall = data.call_id === call.callId;

    switch (type) {
        case "call_invite":
            handleInvite(data);
            break;
        case "call_accept":
            if (sameCall && call.isCaller) void onAccepted();
            break;
        case "call_offer":
            if (sameCall && !call.isCaller) void onOffer(data.sdp as RTCSessionDescriptionInit);
            break;
        case "call_answer":
            if (sameCall && call.isCaller) void onAnswer(data.sdp as RTCSessionDescriptionInit);
            break;
        case "call_ice":
            if (sameCall) void onIce(data.candidate as RTCIceCandidateInit);
            break;
        case "call_reject":
            if (!sameCall) return;
            if (data.reason === "busy") endWithNotice("Абонент занят");
            else if (data.reason === "no_media") endWithNotice("У собеседника нет доступа");
            else endWithNotice("Звонок отклонён");
            break;
        case "call_busy":
            if (!sameCall) return;
            endWithNotice("Абонент занят");
            break;
        case "call_end":
            if (!sameCall) return;
            if (call.phase === "ended") return;
            if (data.reason === "no_answer") endWithNotice("Нет ответа");
            else if (data.reason === "busy") endWithNotice("Абонент занят");
            else if (data.reason === "disconnected") endWithNotice("Собеседник отключился");
            else if (data.reason === "connection_failed") endWithNotice("Не удалось соединиться");
            else if (call.phase === "ringing-in") endWithNotice("Звонок отменён");
            else endWithNotice("Звонок завершён");
            break;
        case "call_unavailable":
            if (!sameCall) return;
            if (data.reason === "offline") endWithNotice("Пользователь не в сети");
            else endWithNotice("Невозможно позвонить");
            break;
        default:
            break;
    }
}

let socketLostTimer: number | null = null;

export function onSocketClosed() {
    const call = useStore.getState().call;
    if (call.phase === "idle" || call.phase === "ended") return;
    // Media goes peer-to-peer: a dropped signalling socket does not interrupt
    // an already established call. Only ringing/connecting states depend on it.
    if (call.phase === "active") return;
    if (socketLostTimer) clearTimeout(socketLostTimer);
    socketLostTimer = window.setTimeout(() => {
        socketLostTimer = null;
        const current = useStore.getState().call;
        if (current.phase === "idle" || current.phase === "ended") return;
        const peer = current.peer;
        const isVideo = current.isVideo;
        showNotice("Соединение потеряно", peer, isVideo);
    }, 12_000);
}

export function onSocketOpen() {
    if (socketLostTimer) {
        clearTimeout(socketLostTimer);
        socketLostTimer = null;
    }
}

export function callLabel(call: { phase: string; isVideo: boolean; peer: CallPeer | null }) {
    if (call.phase === "ringing-in") return call.isVideo ? "Входящий видеозвонок" : "Входящий звонок";
    if (call.phase === "ringing-out") return call.isVideo ? "Видеозвонок…" : "Звоним…";
    if (call.phase === "connecting") return "Соединяем…";
    if (call.phase === "active") return "Звонок идёт";
    return "";
}

export function peerDisplayName(call: { peer: CallPeer | null }) {
    return peerName(call.peer);
}
