import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../state/call_controller.dart';
import '../widgets/user_avatar.dart';

/// Глобальный слой звонка: рисуется поверх любого экрана, пока идёт вызов.
class CallOverlayHost extends ConsumerWidget {
  const CallOverlayHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final call = ref.watch(callControllerProvider);
    return Stack(
      children: [
        child,
        if (call.isBusy)
          Positioned.fill(child: CallOverlay(call: call)),
      ],
    );
  }
}

class CallOverlay extends ConsumerWidget {
  const CallOverlay({super.key, required this.call});

  final CallState call;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(callControllerProvider.notifier);
    final notice = call.phase == CallPhase.notice;
    final incoming = call.phase == CallPhase.incoming;
    final live =
        call.phase == CallPhase.connecting || call.phase == CallPhase.active;
    final showRemote =
        live && call.hasRemoteVideo && call.remoteRenderer != null;
    final showLocal =
        live &&
        call.isVideo &&
        !call.cameraOff &&
        call.hasLocalVideo &&
        call.localRenderer != null;

    return Material(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showRemote)
            RTCVideoView(
              call.remoteRenderer!,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            )
          else
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF16161F), FlashColors.bg],
                ),
              ),
            ),
          if (showRemote)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Colors.transparent, Color(0xCC000000)],
                  stops: [0, 0.35, 1],
                ),
              ),
            ),
          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 8),
                if (showRemote) _PeerHeader(call: call),
                Expanded(
                  child: Center(
                    child: showRemote
                        ? const SizedBox.shrink()
                        : _CallInfo(call: call, notice: notice),
                  ),
                ),
                if (showLocal)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16, bottom: 8),
                      child: _LocalPreview(renderer: call.localRenderer!),
                    ),
                  ),
                if (!notice)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                    child: incoming
                        ? Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _CallButton(
                                icon: Icons.call_end_rounded,
                                label: 'Отклонить',
                                color: FlashColors.red,
                                onTap: controller.decline,
                              ),
                              _CallButton(
                                icon: Icons.call_rounded,
                                label: 'Принять',
                                color: FlashColors.green,
                                onTap: controller.accept,
                              ),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _CallButton(
                                icon: call.muted
                                    ? Icons.mic_off_rounded
                                    : Icons.mic_rounded,
                                label: call.muted ? 'Вкл. звук' : 'Без звука',
                                active: call.muted,
                                onTap: controller.toggleMute,
                              ),
                              if (call.isVideo)
                                _CallButton(
                                  icon: call.cameraOff
                                      ? Icons.videocam_off_rounded
                                      : Icons.videocam_rounded,
                                  label: call.cameraOff
                                      ? 'Вкл. камеру'
                                      : 'Камера',
                                  active: call.cameraOff,
                                  onTap: controller.toggleCamera,
                                ),
                              _CallButton(
                                icon: Icons.call_end_rounded,
                                label: 'Завершить',
                                color: FlashColors.red,
                                onTap: controller.hangUp,
                              ),
                            ],
                          ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PeerHeader extends StatelessWidget {
  const _PeerHeader({required this.call});

  final CallState call;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          UserAvatar(
            name: call.peer?.label ?? 'Flash',
            imageUrl: call.peer?.avatarUrl,
            size: 38,
            borderColor: Colors.transparent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  call.peer?.label ?? 'Flash',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                _StatusLine(call: call),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CallInfo extends StatelessWidget {
  const _CallInfo({required this.call, required this.notice});

  final CallState call;
  final bool notice;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!notice)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.92, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutBack,
            builder: (context, value, child) =>
                Transform.scale(scale: value, child: child),
            child: UserAvatar(
              name: call.peer?.label ?? 'Flash',
              imageUrl: call.peer?.avatarUrl,
              size: 128,
              borderColor: Colors.transparent,
            ),
          ),
        if (!notice) const SizedBox(height: 28),
        Text(
          call.peer?.label ?? 'Flash',
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        if (call.phase == CallPhase.active)
          _CallTimer(startedAt: call.startedAt)
        else
          Text(
            call.status,
            style: TextStyle(
              color: notice ? Colors.white : FlashColors.textSecondary,
              fontSize: 15,
            ),
            textAlign: TextAlign.center,
          ),
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.call});

  final CallState call;

  @override
  Widget build(BuildContext context) {
    if (call.phase == CallPhase.active) {
      return const Text(
        'Звонок идёт',
        style: TextStyle(color: FlashColors.green, fontSize: 12),
      );
    }
    return Text(
      call.status,
      style: const TextStyle(color: FlashColors.textSecondary, fontSize: 12),
    );
  }
}

class _CallTimer extends StatefulWidget {
  const _CallTimer({required this.startedAt});

  final int startedAt;

  @override
  State<_CallTimer> createState() => _CallTimerState();
}

class _CallTimerState extends State<_CallTimer> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.startedAt <= 0
        ? 0
        : (DateTime.now().millisecondsSinceEpoch - widget.startedAt) ~/ 1000;
    final mm = (total ~/ 60).toString().padLeft(2, '0');
    final ss = (total % 60).toString().padLeft(2, '0');
    return Text(
      '$mm:$ss',
      style: const TextStyle(
        color: FlashColors.green,
        fontSize: 16,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _LocalPreview extends StatelessWidget {
  const _LocalPreview({required this.renderer});

  final RTCVideoRenderer renderer;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 104,
        height: 148,
        color: FlashColors.surface,
        child: RTCVideoView(
          renderer,
          mirror: true,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
        ),
      ),
    );
  }
}

class _CallButton extends StatelessWidget {
  const _CallButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final background = color ??
        (active ? Colors.white : Colors.white.withValues(alpha: 0.14));
    final foreground = color != null
        ? Colors.white
        : active
        ? Colors.black
        : Colors.white;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: background,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 64,
              height: 64,
              child: Icon(icon, color: foreground, size: 28),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(
            color: FlashColors.textSecondary,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
