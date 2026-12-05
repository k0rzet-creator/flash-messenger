import 'package:flutter_riverpod/flutter_riverpod.dart';

enum RealtimeStatus { offline, connecting, online }

class PresenceController extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  void setOnline(String userId) {
    if (userId.isEmpty || state.contains(userId)) return;
    state = {...state, userId};
  }

  void setOffline(String userId) {
    if (!state.contains(userId)) return;
    state = {...state}..remove(userId);
  }

  void reset() {
    if (state.isEmpty) return;
    state = const <String>{};
  }
}

final presenceProvider = NotifierProvider<PresenceController, Set<String>>(
  PresenceController.new,
);

class RealtimeStatusController extends Notifier<RealtimeStatus> {
  @override
  RealtimeStatus build() => RealtimeStatus.offline;

  void set(RealtimeStatus status) {
    if (state == status) return;
    state = status;
  }
}

final realtimeStatusProvider =
    NotifierProvider<RealtimeStatusController, RealtimeStatus>(
      RealtimeStatusController.new,
    );
