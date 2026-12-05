//// ============================================
// FLASH CALLS — аудио и видеозвонки (WebRTC)
// ============================================
(function () {
    "use strict";

    const DEFAULT_ICE = [{ urls: ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"] }];
    const RING_TIMEOUT = 45 * 1000;
    const CONNECT_TIMEOUT = 30 * 1000;
    const NOTICE_TIME = 1800;
    const KEEPALIVE_INTERVAL = 20 * 1000;
    const RECONNECT_GRACE = 12000;

    const state = {
        phase: "idle", callId: null, peer: null, isVideo: false, isCaller: false,
        pc: null, localStream: null, remoteStream: null, pendingIce: [], startedAt: 0,
        timerId: null, ringTimer: null, connectTimer: null, noticeTimer: null,
        reconnectTimer: null, keepaliveId: null, muted: false, cameraOff: false, iceServers: null,
    };

    const ring = { osc: null, gain: null, interval: null, ctx: null };
    function $(id) { return document.getElementById(id); }
    function peerName(peer) { if (!peer) return ""; return peer.display_name || peer.username || "Собеседник"; }
    function setStatus(text) { const el = $("call-status"); if (el) el.textContent = text; }
    function hasLiveVideo(stream, onlyEnabled) { if (!stream) return false; return stream.getVideoTracks().some(t => t.readyState === "live" && (!onlyEnabled || t.enabled)); }

    async function getIceServers() {
        if (state.iceServers) return state.iceServers;
        try { const data = await apiRequest("/api/ice"); if (data && Array.isArray(data.ice_servers) && data.ice_servers.length) { state.iceServers = data.ice_servers; } } catch (e) {}
        if (!state.iceServers) state.iceServers = DEFAULT_ICE; return state.iceServers;
    }

    async function getLocalMedia(wantVideo) {
        if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) { const err = new Error("media_unsupported"); err.name = "NotSupportedError"; throw err; }
        const audio = { echoCancellation: true, noiseSuppression: true, autoGainControl: true };
        try { return await navigator.mediaDevices.getUserMedia({ audio, video: wantVideo ? { width: { ideal: 1280 }, height: { ideal: 720 }, facingMode: "user" } : false }); }
        catch (e) { if (wantVideo && ["NotFoundError", "OverconstrainedError", "NotReadableError", "NotSupportedError"].includes(e.name)) { return navigator.mediaDevices.getUserMedia({ audio, video: false }); } throw e; }
    }

    function audioCtx() { if (!ring.ctx) { const Ctx = window.AudioContext || window.webkitAudioContext; if (!Ctx) return null; ring.ctx = new Ctx(); } if (ring.ctx.state === "suspended") ring.ctx.resume().catch(() => {}); return ring.ctx; }
    
    function startRingtone() {
        stopRingtone();
        try {
            const ctx = audioCtx(); if (!ctx) return;
            const masterGain = ctx.createGain(); masterGain.gain.value = 0; masterGain.connect(ctx.destination);
            const playNote = (freq, startTime, duration, type = "sine", vol = 0.15) => {
                const osc = ctx.createOscillator(); const gain = ctx.createGain();
                osc.type = type; osc.frequency.value = freq;
                gain.gain.setValueAtTime(0, startTime); gain.gain.linearRampToValueAtTime(vol, startTime + 0.02); gain.gain.exponentialRampToValueAtTime(0.001, startTime + duration);
                osc.connect(gain); gain.connect(masterGain); osc.start(startTime); osc.stop(startTime + duration + 0.05);
            };
            const melody = [{ f: 739.99, t: 0.0, d: 0.2, v: 0.15 }, { f: 932.33, t: 0.2, d: 0.4, v: 0.15 }, { f: 1108.73, t: 0.6, d: 0.6, v: 0.1 }];
            let loopTime = 0;
            const triggerLoop = () => {
                if (!ctx || ctx.state === "closed") return;
                const now = ctx.currentTime;
                melody.forEach(note => { playNote(note.f, now + note.t, note.d, "triangle", note.v); playNote(note.f * 2, now + note.t, note.d * 0.8, "sine", note.v * 0.2); });
                if (loopTime === 0) { masterGain.gain.setValueAtTime(0, now); masterGain.gain.linearRampToValueAtTime(1, now + 0.5); loopTime++; }
            };
            ring.interval = setInterval(triggerLoop, 2500);
            ring.osc = { stop: () => {} }; ring.gain = masterGain; triggerLoop();
        } catch (e) { console.error("Ringtone error", e); }
    }

    function stopRingtone() {
        if (ring.interval) { clearInterval(ring.interval); ring.interval = null; }
        if (ring.gain && ring.ctx) {
            try { const now = ring.ctx.currentTime; ring.gain.gain.setValueAtTime(ring.gain.gain.value, now); ring.gain.gain.exponentialRampToValueAtTime(0.001, now + 0.3); setTimeout(() => { try { ring.gain.disconnect(); } catch(e){} }, 350); } catch (e) { try { ring.gain.disconnect(); } catch(err){} }
        }
        ring.osc = null; ring.gain = null;
    }

    function send(payload) { try { if (typeof currentChannel !== "undefined" && currentChannel && currentChannel.readyState === 1) { currentChannel.send(JSON.stringify(payload)); return true; } } catch (e) {} return false; }
    function startKeepalive() { stopKeepalive(); state.keepaliveId = setInterval(() => { send({ type: "ping" }); }, KEEPALIVE_INTERVAL); }
    function stopKeepalive() { if (state.keepaliveId) { clearInterval(state.keepaliveId); state.keepaliveId = null; } }

    function renderPeer() {
        const avatar = $("call-avatar"); if (avatar) avatar.innerHTML = state.peer ? getAvatarHtml(state.peer, "avatar-xl") : "";
        const name = $("call-peer-name"); if (name) name.textContent = peerName(state.peer);
    }

    function updateControls() {
        const phase = state.phase; const incoming = phase === "incoming"; const notice = phase === "notice";
        const videoTrack = !!(state.localStream && state.localStream.getVideoTracks().length > 0);
        $("call-mute-btn")?.classList.toggle("hidden", incoming || notice);
        $("call-camera-btn")?.classList.toggle("hidden", incoming || notice || !videoTrack);
        $("call-end-btn")?.classList.toggle("hidden", incoming || notice);
        $("call-accept-btn")?.classList.toggle("hidden", !incoming);
        $("call-decline-btn")?.classList.toggle("hidden", !incoming);
        $("call-mute-btn")?.classList.toggle("off", state.muted);
        $("call-camera-btn")?.classList.toggle("off", state.cameraOff);
    }

    function updateMediaUi() {
        const overlay = $("call-overlay"), remoteVideo = $("call-remote-video"), localVideo = $("call-local-video");
        if (!overlay || !remoteVideo || !localVideo) return;
        const live = state.phase === "connecting" || state.phase === "active";
        const showRemote = live && hasLiveVideo(state.remoteStream, false);
        const showLocal = live && hasLiveVideo(state.localStream, true) && !state.cameraOff;
        overlay.classList.toggle("has-remote-video", showRemote); remoteVideo.classList.toggle("hidden", !showRemote); localVideo.classList.toggle("hidden", !showLocal); $("call-info")?.classList.toggle("hidden", showRemote);
    }

    function startTimer() {
        stopTimer();
        const tick = () => {
            const total = Math.max(0, Math.floor((Date.now() - state.startedAt) / 1000));
            const mm = String(Math.floor(total / 60)).padStart(2, "0"); const ss = String(total % 60).padStart(2, "0");
            const el = $("call-timer"); if (el) { el.textContent = mm + ":" + ss; el.classList.remove("hidden"); }
        };
        tick(); state.timerId = setInterval(tick, 1000);
    }
    function stopTimer() { if (state.timerId) { clearInterval(state.timerId); state.timerId = null; } }

    function showOverlay() { 
        $("call-overlay")?.classList.remove("hidden"); 
        $("minimized-call-bar")?.classList.add("hidden");
        document.body.classList.add("call-active"); 
    }

    function minimizeCall() {
        $("call-overlay")?.classList.add("hidden");
        $("minimized-call-bar")?.classList.remove("hidden");
        const av = $("min-call-avatar"); const name = $("min-call-name"); const status = $("min-call-status");
        if (state.peer) { name.textContent = peerName(state.peer); av.innerHTML = getAvatarHtml(state.peer, ""); }
        status.textContent = state.phase === "active" ? $("call-timer").textContent : "Звоним...";
        if (state.minTimer) clearInterval(state.minTimer);
        state.minTimer = setInterval(() => { if (state.phase === "active") status.textContent = $("call-timer").textContent; }, 1000);
    }

    function maximizeCall() {
        $("minimized-call-bar")?.classList.add("hidden");
        $("call-overlay")?.classList.remove("hidden");
        if (state.minTimer) { clearInterval(state.minTimer); state.minTimer = null; }
    }

    function showNotice(text, peer, name) {
        state.phase = "notice"; state.peer = peer || null; renderPeer();
        if (name) { const el = $("call-peer-name"); if (el) el.textContent = name; }
        setStatus(text); $("call-timer")?.classList.add("hidden"); $("call-remote-video")?.classList.add("hidden"); $("call-local-video")?.classList.add("hidden"); $("call-info")?.classList.remove("hidden"); $("call-overlay")?.classList.remove("has-remote-video");
        updateControls(); showOverlay();
        clearTimeout(state.noticeTimer);
        state.noticeTimer = setTimeout(() => { state.noticeTimer = null; if (state.phase === "notice") cleanup(); }, NOTICE_TIME);
    }

    function endWithNotice(text) { const peer = state.peer; const name = peerName(peer); cleanup(); showNotice(text, peer, name); }

    function createPeerConnection() {
        const pc = new RTCPeerConnection({ iceServers: state.iceServers || DEFAULT_ICE, bundlePolicy: "max-bundle" });
        pc.onicecandidate = (e) => { if (e.candidate) send({ type: "call_ice", call_id: state.callId, candidate: e.candidate.toJSON ? e.candidate.toJSON() : e.candidate }); };
        pc.ontrack = (e) => {
            if (e.streams && e.streams[0]) state.remoteStream = e.streams[0]; else if (!state.remoteStream) state.remoteStream = new MediaStream();
            if (!e.streams || !e.streams[0]) state.remoteStream.addTrack(e.track);
            const rv = $("call-remote-video"); if (rv && rv.srcObject !== state.remoteStream) { rv.srcObject = state.remoteStream; rv.play().catch(() => {}); } updateMediaUi();
        };
        pc.onconnectionstatechange = () => {
            if (state.pc !== pc) return; const cs = pc.connectionState;
            if (cs === "connected") onConnected();
            else if (cs === "failed") { send({ type: "call_end", call_id: state.callId, reason: "connection_failed" }); endWithNotice("Не удалось соединиться"); }
        };
        if (state.localStream) { state.localStream.getTracks().forEach(track => pc.addTrack(track, state.localStream)); }
        const lv = $("call-local-video"); if (lv) { lv.srcObject = state.localStream; lv.play().catch(() => {}); } return pc;
    }

    function flushIce() { if (!state.pc || !state.pc.remoteDescription) return; const list = state.pendingIce; state.pendingIce = []; list.forEach(c => { try { state.pc.addIceCandidate(new RTCIceCandidate(c)).catch(() => {}); } catch (e) {} }); }

    function onConnected() {
        if (state.phase === "active") return; if (state.phase !== "connecting" && state.phase !== "outgoing") return;
        stopRingtone(); clearTimeout(state.ringTimer); state.ringTimer = null; clearTimeout(state.connectTimer); state.connectTimer = null;
        state.phase = "active"; state.startedAt = Date.now(); setStatus("Звонок идёт"); startTimer(); startKeepalive(); updateControls(); updateMediaUi();
    }

    async function startCall(video) {
        if (state.phase === "notice") cleanup(); if (state.phase !== "idle") return alert("Вы уже в звонке");
        if (!currentChat || !currentChat.other_user) return alert("Не выбран чат");
        if (typeof currentChannel === "undefined" || !currentChannel || currentChannel.readyState !== 1) { showNotice("Нет соединения", null, ""); return; }
        state.callId = crypto.randomUUID(); state.phase = "outgoing"; state.isCaller = true; state.isVideo = !!video; state.muted = false; state.cameraOff = false;
        state.peer = { id: currentChat.other_user.id, username: currentChat.other_user.username, display_name: currentChat.other_user.display_name, avatar_url: currentChat.other_user.avatar_url };
        renderPeer(); showOverlay(); setStatus(state.isVideo ? "Видеозвонок…" : "Звоним…"); updateControls(); updateMediaUi();
        try { state.localStream = await getLocalMedia(state.isVideo); } catch (e) { endWithNotice("Нет доступа к камере/микрофону"); return; }
        await getIceServers(); state.pc = createPeerConnection(); updateControls(); updateMediaUi();
        const sent = send({ type: "call_invite", call_id: state.callId, to: state.peer.id, chat_id: currentChat?.id || "", call_type: state.isVideo ? "video" : "audio" });
        if (!sent) { endWithNotice("Нет соединения с сервером"); return; }
        clearTimeout(state.ringTimer); state.ringTimer = setTimeout(() => { state.ringTimer = null; send({ type: "call_end", call_id: state.callId, reason: "no_answer" }); endWithNotice("Нет ответа"); }, RING_TIMEOUT);
    }

    async function acceptCall() {
        if (state.phase !== "incoming") return;
        clearTimeout(state.ringTimer); state.ringTimer = null; stopRingtone(); state.phase = "connecting"; setStatus("Соединяем…"); updateControls(); updateMediaUi();
        try { state.localStream = await getLocalMedia(state.isVideo); } catch (e) { send({ type: "call_reject", call_id: state.callId, reason: "no_media" }); endWithNotice("Нет доступа к камере/микрофону"); return; }
        await getIceServers(); state.pc = createPeerConnection(); updateControls(); updateMediaUi(); send({ type: "call_accept", call_id: state.callId });
    }

    function declineCall() { if (state.phase !== "incoming") return; send({ type: "call_reject", call_id: state.callId, reason: "rejected" }); cleanup(); }
    function hangUp() { if (state.phase === "incoming") { declineCall(); return; } if (state.callId && state.phase !== "notice") { send({ type: "call_end", call_id: state.callId, reason: "ended" }); } cleanup(); }

    async function onAccepted() {
        if (!state.isCaller || !state.pc) return; if (state.phase !== "outgoing") return;
        clearTimeout(state.ringTimer); state.ringTimer = null; state.phase = "connecting"; setStatus("Соединяем…"); updateControls();
        clearTimeout(state.connectTimer); state.connectTimer = setTimeout(() => { state.connectTimer = null; if (state.phase === "connecting") { send({ type: "call_end", call_id: state.callId, reason: "timeout" }); endWithNotice("Не удалось соединиться"); } }, CONNECT_TIMEOUT);
        try { const offer = await state.pc.createOffer(); await state.pc.setLocalDescription(offer); send({ type: "call_offer", call_id: state.callId, sdp: state.pc.localDescription }); } catch (e) { send({ type: "call_end", call_id: state.callId, reason: "error" }); endWithNotice("Ошибка соединения"); }
    }

    async function onOffer(sdp) {
        if (state.isCaller || !state.pc) return; clearTimeout(state.connectTimer);
        state.connectTimer = setTimeout(() => { state.connectTimer = null; if (state.phase === "connecting") { send({ type: "call_end", call_id: state.callId, reason: "timeout" }); endWithNotice("Не удалось соединиться"); } }, CONNECT_TIMEOUT);
        try { await state.pc.setRemoteDescription(new RTCSessionDescription(sdp)); flushIce(); const answer = await state.pc.createAnswer(); await state.pc.setLocalDescription(answer); send({ type: "call_answer", call_id: state.callId, sdp: state.pc.localDescription }); } catch (e) { send({ type: "call_end", call_id: state.callId, reason: "error" }); endWithNotice("Ошибка соединения"); }
    }

    async function onAnswer(sdp) { if (!state.isCaller || !state.pc) return; try { await state.pc.setRemoteDescription(new RTCSessionDescription(sdp)); flushIce(); } catch (e) {} }
    async function onIce(candidate) { if (!state.pc) return; if (!state.pc.remoteDescription) { state.pendingIce.push(candidate); return; } try { await state.pc.addIceCandidate(new RTCIceCandidate(candidate)); } catch (e) {} }

    function handleInvite(data) {
        if (!data || !data.from || !data.call_id) return; if (state.phase === "notice") cleanup();
        if (state.phase !== "idle") { send({ type: "call_busy", call_id: data.call_id }); return; }
        state.callId = data.call_id; state.phase = "incoming"; state.isCaller = false; state.isVideo = data.call_type === "video"; state.peer = data.from; state.muted = false; state.cameraOff = false; state.pendingIce = [];
        renderPeer(); showOverlay(); setStatus(state.isVideo ? "Входящий видеозвонок" : "Входящий звонок"); updateControls(); updateMediaUi(); startRingtone();
        clearTimeout(state.ringTimer); state.ringTimer = setTimeout(() => { state.ringTimer = null; send({ type: "call_reject", call_id: state.callId, reason: "no_answer" }); endWithNotice("Пропущенный звонок"); }, RING_TIMEOUT);
    }

    function cleanup() {
        clearTimeout(state.ringTimer); clearTimeout(state.connectTimer); clearTimeout(state.noticeTimer); clearTimeout(state.reconnectTimer);
        state.ringTimer = null; state.connectTimer = null; state.noticeTimer = null; state.reconnectTimer = null; if (state.minTimer) { clearInterval(state.minTimer); state.minTimer = null; }
        stopRingtone(); stopTimer(); stopKeepalive();
        if (state.pc) { try { state.pc.onicecandidate = null; state.pc.ontrack = null; state.pc.onconnectionstatechange = null; state.pc.close(); } catch (e) {} }
        if (state.localStream) { state.localStream.getTracks().forEach(t => { try { t.stop(); } catch (e) {} }); }
        const rv = $("call-remote-video"), lv = $("call-local-video"); if (rv) rv.srcObject = null; if (lv) lv.srcObject = null;
        state.phase = "idle"; state.callId = null; state.peer = null; state.isVideo = false; state.isCaller = false; state.pc = null; state.localStream = null; state.remoteStream = null; state.pendingIce = []; state.startedAt = 0; state.muted = false; state.cameraOff = false;
        $("call-overlay")?.classList.add("hidden"); $("call-overlay")?.classList.remove("has-remote-video"); $("call-timer")?.classList.add("hidden"); $("call-remote-video")?.classList.add("hidden"); $("call-local-video")?.classList.add("hidden"); document.body.classList.remove("call-active");
        $("minimized-call-bar")?.classList.add("hidden"); updateControls();
    }

    function handleSignal(data) {
        if (!data || typeof data.type !== "string") return;
        switch (data.type) {
            case "call_invite": handleInvite(data); break;
            case "call_accept": if (data.call_id === state.callId && state.isCaller) onAccepted(); break;
            case "call_offer": if (data.call_id === state.callId && !state.isCaller) onOffer(data.sdp); break;
            case "call_answer": if (data.call_id === state.callId && state.isCaller) onAnswer(data.sdp); break;
            case "call_ice": if (data.call_id === state.callId) onIce(data.candidate); break;
            case "call_reject": if (data.call_id !== state.callId) return; if (data.reason === "busy") endWithNotice("Абонент занят"); else if (data.reason === "no_media") endWithNotice("У собеседника нет доступа"); else endWithNotice("Звонок отклонён"); break;
            case "call_end": if (data.call_id !== state.callId) return; if (state.phase === "notice") return; if (data.reason === "no_answer") endWithNotice("Нет ответа"); else if (data.reason === "busy") endWithNotice("Абонент занят"); else if (data.reason === "disconnected") endWithNotice("Собеседник отключился"); else if (data.reason === "connection_failed") endWithNotice("Не удалось соединиться"); else if (state.phase === "incoming") endWithNotice("Звонок отменён"); else endWithNotice("Звонок завершён"); break;
            case "call_unavailable": if (data.call_id !== state.callId) return; if (data.reason === "offline") endWithNotice("Пользователь не в сети"); else endWithNotice("Невозможно позвонить"); break;
            default: break;
        }
    }

    function toggleMute() { if (!state.localStream) return; state.muted = !state.muted; state.localStream.getAudioTracks().forEach(t => { t.enabled = !state.muted; }); updateControls(); }
    function toggleCamera() { if (!state.localStream) return; const tracks = state.localStream.getVideoTracks(); if (!tracks.length) return; state.cameraOff = !state.cameraOff; tracks.forEach(t => { t.enabled = !state.cameraOff; }); updateControls(); updateMediaUi(); }
    function updateButtons() { const actions = $("chat-call-actions"); if (!actions) return; actions.classList.toggle("hidden", !currentChat || !currentChat.other_user); }

    function onSocketOpened() { onSocketOpen(); }
    function onSocketClosed() { if (state.phase === "idle" || state.phase === "notice") return; clearTimeout(state.reconnectTimer); state.reconnectTimer = setTimeout(() => { state.reconnectTimer = null; if (state.phase === "idle" || state.phase === "notice") return; const peer = state.peer, name = peerName(peer); cleanup(); showNotice("Соединение потеряно", peer, name); }, RECONNECT_GRACE); }
    function onSocketOpen() { if (state.reconnectTimer) { clearTimeout(state.reconnectTimer); state.reconnectTimer = null; } }

    function bind() {
        $("call-minimize-btn")?.addEventListener("click", minimizeCall);
        $("minimized-call-bar")?.addEventListener("click", (e) => { if (e.target.closest("button")) return; maximizeCall(); });
        $("min-call-end-btn")?.addEventListener("click", hangUp);
        $("min-call-mute-btn")?.addEventListener("click", (e) => { e.stopPropagation(); toggleMute(); const btn = $("min-call-mute-btn"); if (btn) btn.style.color = state.muted ? "var(--red)" : "currentColor"; });
        $("call-accept-btn")?.addEventListener("click", acceptCall);
        $("call-decline-btn")?.addEventListener("click", declineCall);
        $("call-end-btn")?.addEventListener("click", hangUp);
        $("call-mute-btn")?.addEventListener("click", toggleMute);
        $("call-camera-btn")?.addEventListener("click", toggleCamera);
        window.addEventListener("beforeunload", () => { if (state.callId && state.phase !== "notice") send({ type: "call_end", call_id: state.callId, reason: "ended" }); });
    }

    window.flashCalls = {
        handleSignal, onSocketClosed, onSocketOpen, onSocketOpened, startCall, acceptCall, declineCall, hangUp, toggleMute, toggleCamera, updateButtons,
        getState: () => ({ phase: state.phase, callId: state.callId, isVideo: state.isVideo, isCaller: state.isCaller, peer: state.peer, muted: state.muted, cameraOff: state.cameraOff, connectionState: state.pc ? state.pc.connectionState : null, iceState: state.pc ? state.pc.iceConnectionState : null, hasLocalVideo: !!(state.localStream && state.localStream.getVideoTracks().length), hasRemoteVideo: !!(state.remoteStream && state.remoteStream.getVideoTracks().length), startedAt: state.startedAt, keepalive: !!state.keepaliveId, reconnectPending: !!state.reconnectTimer }),
    };

    if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", bind); else bind();
})();
