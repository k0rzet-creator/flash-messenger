import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:uuid/uuid.dart';

import '../models/chat.dart';
import '../services/socket_service.dart';
import 'app_controller.dart';
import 'realtime_events.dart';
import 'realtime_sender.dart';

enum CallPhase { idle, outgoing, incoming, connecting, active, notice }

const _ringTimeout = Duration(seconds: 45);
const _connectTimeout = Duration(seconds: 30);
const _noticeTime = Duration(milliseconds: 2000);

class CallState {
  const CallState({
    this.phase = CallPhase.idle,
    this.callId,
    this.peer,
    this.isVideo = false,
    this.isCaller = false,
    this.muted = false,
    this.cameraOff = false,
    this.status = '',
    this.startedAt = 0,
    this.localStream,
    this.remoteStream,
    this.localRenderer,
    this.remoteRenderer,
  });

  final CallPhase phase;
  final String? callId;
  final ChatUser? peer;
  final bool isVideo;
  final bool isCaller;
  final bool muted;
  final bool cameraOff;
  final String status;
  final int startedAt;
  final MediaStream? localStream;
  final MediaStream? remoteStream;
  final RTCVideoRenderer? localRenderer;
  final RTCVideoRenderer? remoteRenderer;

  bool get isBusy => phase != CallPhase.idle;

  bool get hasLocalVideo =>
      localStream?.getVideoTracks().any((track) => track.enabled) ?? false;

  bool get hasRemoteVideo => remoteStream?.getVideoTracks().isNotEmpty ?? false;

  CallState copyWith({
    CallPhase? phase,
    String? callId,
    ChatUser? peer,
    bool? isVideo,
    bool? isCaller,
    bool? muted,
    bool? cameraOff,
    String? status,
    int? startedAt,
    MediaStream? localStream,
    MediaStream? remoteStream,
    RTCVideoRenderer? localRenderer,
    RTCVideoRenderer? remoteRenderer,
  }) {
    return CallState(
      phase: phase ?? this.phase,
      callId: callId ?? this.callId,
      peer: peer ?? this.peer,
      isVideo: isVideo ?? this.isVideo,
      isCaller: isCaller ?? this.isCaller,
      muted: muted ?? this.muted,
      cameraOff: cameraOff ?? this.cameraOff,
      status: status ?? this.status,
      startedAt: startedAt ?? this.startedAt,
      localStream: localStream ?? this.localStream,
      remoteStream: remoteStream ?? this.remoteStream,
      localRenderer: localRenderer ?? this.localRenderer,
      remoteRenderer: remoteRenderer ?? this.remoteRenderer,
    );
  }
}

final callControllerProvider = NotifierProvider<CallController, CallState>(
  CallController.new,
);

/// WebRTC-звонки: сигналинг идёт через общий WebSocket, медиа — напрямую
/// между устройствами. Логика повторяет веб-клиент Flash.
class CallController extends Notifier<CallState> {
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  RTCVideoRenderer? _localRenderer;
  RTCVideoRenderer? _remoteRenderer;
  final List<RTCIceCandidate> _pendingIce = [];
  List<Map<String, dynamic>>? _iceServers;
  int _iceAt = 0;

  Timer? _ringTimer;
  Timer? _connectTimer;
  Timer? _noticeTimer;
  Timer? _ringtoneTimer;
  Timer? _restartTimer;
  int _restartAttempts = 0;
  StreamSubscription<SocketEvent>? _events;

  @override
  CallState build() {
    _events = ref.read(realtimeEventBusProvider).stream.listen(_handleSignal);
    ref.onDispose(() {
      _events?.cancel();
      _teardown();
    });
    return const CallState();
  }

  bool get _isCaller => state.isCaller;

  // ---------------------------------------------------------------- actions

  Future<void> startCall(Chat chat, {required bool video}) async {
    if (state.phase != CallPhase.idle) return;
    final peer = chat.otherUser;
    if (peer == null) return;

    final callId = const Uuid().v4();
    state = CallState(
      phase: CallPhase.outgoing,
      callId: callId,
      peer: peer,
      isVideo: video,
      isCaller: true,
      status: video ? 'Видеозвонок…' : 'Звоним…',
    );

    if (!await _prepareMedia(video)) {
      _endWithNotice('Нет доступа к камере/микрофону');
      return;
    }
    if (state.callId != callId) return;

    await _openPeerConnection();
    if (state.callId != callId) return;

    final sent = _send({
      'type': 'call_invite',
      'call_id': callId,
      'to': peer.id,
      'chat_id': chat.id,
      'call_type': state.isVideo ? 'video' : 'audio',
    });
    if (!sent) {
      _endWithNotice('Нет соединения с сервером');
      return;
    }

    _ringTimer?.cancel();
    _ringTimer = Timer(_ringTimeout, () {
      _send({'type': 'call_end', 'call_id': callId, 'reason': 'no_answer'});
      _endWithNotice('Нет ответа');
    });
  }

  Future<void> accept() async {
    if (state.phase != CallPhase.incoming) return;
    final callId = state.callId;
    final video = state.isVideo;
    _ringTimer?.cancel();
    _stopRingtone();
    state = state.copyWith(phase: CallPhase.connecting, status: 'Соединяем…');

    if (!await _prepareMedia(video)) {
      _send({'type': 'call_reject', 'call_id': callId, 'reason': 'no_media'});
      _endWithNotice('Нет доступа к камере/микрофону');
      return;
    }
    if (state.callId != callId) return;

    await _openPeerConnection();
    if (state.callId != callId) return;
    _send({'type': 'call_accept', 'call_id': callId});
  }

  void decline() {
    if (state.phase != CallPhase.incoming) return;
    _send({
      'type': 'call_reject',
      'call_id': state.callId,
      'reason': 'rejected',
    });
    _teardown();
    state = const CallState();
  }

  void hangUp() {
    if (state.phase == CallPhase.incoming) {
      decline();
      return;
    }
    if (state.callId != null && state.phase != CallPhase.notice) {
      _send({
        'type': 'call_end',
        'call_id': state.callId,
        'reason': 'ended',
      });
    }
    final peer = state.peer;
    _teardown();
    state = CallState(peer: peer);
  }

  void toggleMute() {
    final stream = _localStream;
    if (stream == null) return;
    final muted = !state.muted;
    for (final track in stream.getAudioTracks()) {
      track.enabled = !muted;
    }
    state = state.copyWith(muted: muted);
  }

  void toggleCamera() {
    final stream = _localStream;
    if (stream == null) return;
    final tracks = stream.getVideoTracks();
    if (tracks.isEmpty) return;
    final off = !state.cameraOff;
    for (final track in tracks) {
      track.enabled = !off;
    }
    state = state.copyWith(cameraOff: off);
  }

  /// Переинициализирует медиа-рендереры после пересоздания виджета.
  Future<void> refreshRenderers() async {
    final local = _localRenderer;
    final remote = _remoteRenderer;
    if (local != null) await _safeInitialize(local);
    if (remote != null) await _safeInitialize(remote);
  }

  // ---------------------------------------------------------------- signaling

  void _handleSignal(SocketEvent event) {
    if (!event.type.startsWith('call_')) return;
    final data = event.data;
    final callId = _string(data['call_id']);
    switch (event.type) {
      case 'call_invite':
        _onInvite(data, callId);
      case 'call_accept':
        if (callId == state.callId && _isCaller) _onAccepted();
      case 'call_offer':
        if (callId == state.callId && !_isCaller) {
          _onOffer(data['sdp']);
        }
      case 'call_answer':
        if (callId == state.callId && _isCaller) {
          _onAnswer(data['sdp']);
        }
      case 'call_ice':
        if (callId == state.callId) _onIce(data['candidate']);
      case 'call_reject':
        if (callId != state.callId) return;
        final reason = _string(data['reason']);
        _endWithNotice(switch (reason) {
          'busy' => 'Абонент занят',
          'no_media' => 'У собеседника нет доступа',
          _ => 'Звонок отклонён',
        });
      case 'call_busy':
        if (callId != state.callId) return;
        _endWithNotice('Абонент занят');
      case 'call_end':
        if (callId != state.callId || state.phase == CallPhase.notice) return;
        final reason = _string(data['reason']);
        _endWithNotice(switch (reason) {
          'no_answer' => 'Нет ответа',
          'busy' => 'Абонент занят',
          'disconnected' => 'Собеседник отключился',
          'connection_failed' => 'Не удалось соединиться',
          'timeout' => 'Не удалось соединиться',
          _ => state.phase == CallPhase.incoming
              ? 'Звонок отменён'
              : 'Звонок завершён',
        });
      case 'call_unavailable':
        if (callId != state.callId) return;
        _endWithNotice(
          _string(data['reason']) == 'offline'
              ? 'Пользователь не в сети'
              : 'Невозможно позвонить',
        );
    }
  }

  void _onInvite(Map<String, dynamic> data, String callId) {
    final raw = data['from'];
    if (callId.isEmpty || raw is! Map) return;
    final from = raw.cast<String, dynamic>();
    final peer = ChatUser.fromJson(from);
    if (peer.id.isEmpty) return;

    if (state.phase == CallPhase.notice) {
      _clearNotice();
    }
    if (state.phase != CallPhase.idle) {
      _send({'type': 'call_busy', 'call_id': callId});
      return;
    }

    final video = _string(data['call_type']) == 'video';
    state = CallState(
      phase: CallPhase.incoming,
      callId: callId,
      peer: peer,
      isVideo: video,
      status: video ? 'Входящий видеозвонок' : 'Входящий звонок',
    );
    _startRingtone();
    _ringTimer?.cancel();
    _ringTimer = Timer(_ringTimeout, () {
      _send({'type': 'call_reject', 'call_id': callId, 'reason': 'no_answer'});
      _endWithNotice('Пропущенный звонок');
    });
  }

  Future<void> _onAccepted() async {
    final pc = _pc;
    if (!_isCaller || pc == null || state.phase != CallPhase.outgoing) return;
    _ringTimer?.cancel();
    _ringTimer = null;
    state = state.copyWith(phase: CallPhase.connecting, status: 'Соединяем…');
    _armConnectTimeout();
    try {
      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      final description = await pc.getLocalDescription();
      _send({
        'type': 'call_offer',
        'call_id': state.callId,
        'sdp': {
          'sdp': description?.sdp,
          'type': description?.type,
        },
      });
    } catch (_) {
      _send({'type': 'call_end', 'call_id': state.callId, 'reason': 'error'});
      _endWithNotice('Ошибка соединения');
    }
  }

  Future<void> _onOffer(Object? raw) async {
    final pc = _pc;
    if (_isCaller || pc == null || raw is! Map) return;
    _connectTimer?.cancel();
    _armConnectTimeout();
    try {
      await pc.setRemoteDescription(
        RTCSessionDescription(
          _string(raw['sdp']),
          _string(raw['type'], 'offer'),
        ),
      );
      await _flushIce();
      final answer = await pc.createAnswer();
      await pc.setLocalDescription(answer);
      final description = await pc.getLocalDescription();
      _send({
        'type': 'call_answer',
        'call_id': state.callId,
        'sdp': {
          'sdp': description?.sdp,
          'type': description?.type,
        },
      });
    } catch (_) {
      _send({'type': 'call_end', 'call_id': state.callId, 'reason': 'error'});
      _endWithNotice('Ошибка соединения');
    }
  }

  Future<void> _onAnswer(Object? raw) async {
    final pc = _pc;
    if (!_isCaller || pc == null || raw is! Map) return;
    try {
      await pc.setRemoteDescription(
        RTCSessionDescription(
          _string(raw['sdp']),
          _string(raw['type'], 'answer'),
        ),
      );
      await _flushIce();
    } catch (_) {}
  }

  Future<void> _onIce(Object? raw) async {
    final pc = _pc;
    if (pc == null || raw is! Map) return;
    final candidate = RTCIceCandidate(
      raw['candidate'] is String ? raw['candidate'] as String : null,
      raw['sdpMid'] is String ? raw['sdpMid'] as String : null,
      raw['sdpMLineIndex'] is int ? raw['sdpMLineIndex'] as int : null,
    );
    final remote = await pc.getRemoteDescription();
    if (remote == null) {
      _pendingIce.add(candidate);
      return;
    }
    try {
      await pc.addCandidate(candidate);
    } catch (_) {}
  }

  Future<void> _flushIce() async {
    final pc = _pc;
    if (pc == null) return;
    final pending = List<RTCIceCandidate>.from(_pendingIce);
    _pendingIce.clear();
    for (final candidate in pending) {
      try {
        await pc.addCandidate(candidate);
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------- media

  Future<bool> _prepareMedia(bool wantVideo) async {
    try {
      var stream = await navigator.mediaDevices.getUserMedia({
        'audio': {
          'echoCancellation': true,
          'noiseSuppression': true,
          'autoGainControl': true,
        },
        'video': wantVideo
            ? {
                'facingMode': 'user',
                'width': {'ideal': 1280},
                'height': {'ideal': 720},
              }
            : false,
      });
      if (stream.getAudioTracks().isEmpty) {
        // На некоторых устройствах аудио без видео не открывается.
        stream = await navigator.mediaDevices.getUserMedia({
          'audio': true,
          'video': wantVideo ? true : false,
        });
      }
      _localStream = stream;
      if (wantVideo && stream.getVideoTracks().isEmpty) {
        state = state.copyWith(isVideo: false, status: 'Звоним…');
      }

      final renderer = RTCVideoRenderer();
      await _safeInitialize(renderer);
      renderer.srcObject = stream;
      _localRenderer = renderer;

      state = state.copyWith(
        localStream: stream,
        localRenderer: renderer,
        isVideo: state.isVideo && stream.getVideoTracks().isNotEmpty,
      );
      return true;
    } catch (_) {
      if (wantVideo) {
        // Камера недоступна — пробуем только звук.
        try {
          final stream = await navigator.mediaDevices.getUserMedia({
            'audio': true,
            'video': false,
          });
          _localStream = stream;
          final renderer = RTCVideoRenderer();
          await _safeInitialize(renderer);
          renderer.srcObject = stream;
          _localRenderer = renderer;
          state = state.copyWith(
            isVideo: false,
            localStream: stream,
            localRenderer: renderer,
            status: state.phase == CallPhase.incoming
                ? 'Входящий звонок'
                : 'Звоним…',
          );
          return true;
        } catch (_) {}
      }
      return false;
    }
  }

  Future<void> _openPeerConnection() async {
    final servers = await _ice();
    final pc = await createPeerConnection({
      'iceServers': servers,
      'bundlePolicy': 'max-bundle',
      'sdpSemantics': 'unified-plan',
    });
    _pc = pc;

    pc.onIceCandidate = (candidate) {
      if (candidate.candidate == null) return;
      _send({
        'type': 'call_ice',
        'call_id': state.callId,
        'candidate': {
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        },
      });
    };

    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        _attachRemote(event.streams.first);
      } else {
        _handleOrphanTrack(event.track);
      }
    };

    pc.onConnectionState = (connectionState) {
      if (!identical(_pc, pc)) return;
      if (connectionState ==
          RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _restartTimer?.cancel();
        _restartTimer = null;
        _restartAttempts = 0;
        _onConnected();
      } else if (connectionState ==
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        _scheduleIceRestart(4000);
      } else if (connectionState ==
          RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        if (state.phase == CallPhase.active) {
          _scheduleIceRestart(1000);
        } else {
          _send({
            'type': 'call_end',
            'call_id': state.callId,
            'reason': 'connection_failed',
          });
          _endWithNotice('Не удалось соединиться');
        }
      }
    };

    final stream = _localStream;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        await pc.addTrack(track, stream);
      }
    }

    if (state.isVideo) {
      final remoteRenderer = RTCVideoRenderer();
      await _safeInitialize(remoteRenderer);
      _remoteRenderer = remoteRenderer;
      state = state.copyWith(remoteRenderer: remoteRenderer);
    }

    // Для видеозвонка включаем громкую связь, для аудио — разговорный динамик.
    try {
      await Helper.setSpeakerphoneOn(state.isVideo);
    } catch (_) {}
  }

  MediaStream? _remoteStream;

  Future<void> _handleOrphanTrack(MediaStreamTrack track) async {
    final existing = _remoteStream;
    if (existing != null) {
      existing.addTrack(track);
      return;
    }
    try {
      final stream = await createLocalMediaStream('remote-${state.callId}');
      stream.addTrack(track);
      _attachRemote(stream);
    } catch (_) {}
  }

  void _attachRemote(MediaStream? stream) {
    if (stream == null) return;
    _remoteStream = stream;
    final renderer = _remoteRenderer;
    if (renderer != null) renderer.srcObject = stream;
    state = state.copyWith(remoteStream: stream);
  }

  void _onConnected() {
    if (state.phase == CallPhase.active) return;
    if (state.phase != CallPhase.connecting &&
        state.phase != CallPhase.outgoing) {
      return;
    }
    _ringTimer?.cancel();
    _connectTimer?.cancel();
    _ringTimer = null;
    _connectTimer = null;
    _stopRingtone();
    state = state.copyWith(
      phase: CallPhase.active,
      startedAt: DateTime.now().millisecondsSinceEpoch,
      status: 'Звонок идёт',
    );
  }

  void _armConnectTimeout() {
    _connectTimer?.cancel();
    _connectTimer = Timer(_connectTimeout, () {
      if (state.phase != CallPhase.connecting) return;
      _send({'type': 'call_end', 'call_id': state.callId, 'reason': 'timeout'});
      _endWithNotice('Не удалось соединиться');
    });
  }

  /// Медиа идёт напрямую между устройствами, поэтому обрыв WebSocket не
  /// завершает звонок. Если медиасоединение просело (смена Wi-Fi/LTE, NAT),
  /// перезапускаем ICE вместо мгновенного завершения звонка.
  void _scheduleIceRestart(int delayMs) {
    if (state.phase != CallPhase.active || _restartTimer != null) return;
    _restartTimer = Timer(Duration(milliseconds: delayMs), () {
      _restartTimer = null;
      final pc = _pc;
      if (state.phase != CallPhase.active || pc == null) return;
      if (state.isCaller) {
        _restartIce();
        if (state.phase == CallPhase.active) _scheduleIceRestart(6000);
      } else {
        // Пересогласование запускает звонящий; ждём несколько раундов.
        if (_restartAttempts >= 4) {
          _endWithNotice('Соединение потеряно');
          return;
        }
        _restartAttempts++;
        _scheduleIceRestart(7000);
      }
    });
  }

  Future<void> _restartIce() async {
    final pc = _pc;
    if (pc == null || state.phase != CallPhase.active) return;
    if (_restartAttempts >= 4) {
      _endWithNotice('Соединение потеряно');
      return;
    }
    _restartAttempts++;
    try {
      final offer = await pc.createOffer({'iceRestart': true});
      await pc.setLocalDescription(offer);
      final description = await pc.getLocalDescription();
      _send({
        'type': 'call_offer',
        'call_id': state.callId,
        'sdp': {
          'sdp': description?.sdp,
          'type': description?.type,
        },
      });
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _ice() async {
    final cached = _iceServers;
    if (cached != null &&
        DateTime.now().millisecondsSinceEpoch - _iceAt <
            const Duration(hours: 6).inMilliseconds) {
      return cached;
    }
    var servers = <Map<String, dynamic>>[];
    final api = ref.read(apiClientProvider);
    if (api != null) {
      try {
        servers = await api.fetchIceServers();
      } catch (_) {}
    }
    if (servers.isEmpty) {
      servers = [
        {
          'urls': ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302'],
        },
      ];
    }
    _iceServers = servers;
    _iceAt = DateTime.now().millisecondsSinceEpoch;
    return servers;
  }

  Future<void> _safeInitialize(RTCVideoRenderer renderer) async {
    try {
      await renderer.initialize();
    } catch (_) {}
  }

  // ---------------------------------------------------------------- helpers

  bool _send(Map<String, dynamic> payload) =>
      ref.read(realtimeSenderProvider.notifier).send(payload);

  void _endWithNotice(String text) {
    final peer = state.peer;
    _teardown();
    state = CallState(
      phase: CallPhase.notice,
      peer: peer,
      status: text,
      isVideo: state.isVideo,
    );
    _noticeTimer?.cancel();
    _noticeTimer = Timer(_noticeTime, _clearNotice);
  }

  void _clearNotice() {
    _noticeTimer?.cancel();
    _noticeTimer = null;
    if (state.phase == CallPhase.notice) state = const CallState();
  }

  void _startRingtone() {
    _stopRingtone();
    _ringtoneTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    });
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
  }

  void _stopRingtone() {
    _ringtoneTimer?.cancel();
    _ringtoneTimer = null;
  }

  void _teardown() {
    _ringTimer?.cancel();
    _connectTimer?.cancel();
    _noticeTimer?.cancel();
    _restartTimer?.cancel();
    _ringTimer = null;
    _connectTimer = null;
    _noticeTimer = null;
    _restartTimer = null;
    _restartAttempts = 0;
    _stopRingtone();
    try {
      Helper.setSpeakerphoneOn(false);
    } catch (_) {}
    final pc = _pc;
    _pc = null;
    if (pc != null) {
      pc.onIceCandidate = null;
      pc.onTrack = null;
      pc.onConnectionState = null;
      pc.close();
    }
    final local = _localStream;
    _localStream = null;
    if (local != null) {
      for (final track in local.getTracks()) {
        track.stop();
      }
      local.dispose();
    }
    final remote = _remoteStream;
    _remoteStream = null;
    if (remote != null) remote.dispose();
    _localRenderer?.srcObject = null;
    _remoteRenderer?.srcObject = null;
    _disposeRenderer(_localRenderer);
    _disposeRenderer(_remoteRenderer);
    _localRenderer = null;
    _remoteRenderer = null;
    _pendingIce.clear();
  }

  void _disposeRenderer(RTCVideoRenderer? renderer) {
    if (renderer == null) return;
    renderer.dispose();
  }

  static String _string(Object? value, [String fallback = '']) =>
      value is String ? value : fallback;
}
