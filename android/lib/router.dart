import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'models/chat.dart';
import 'screens/appearance_screen.dart';
import 'screens/chat_list_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/login_screen.dart';
import 'screens/profile_edit_screen.dart';
import 'screens/register_screen.dart';
import 'screens/servers_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'state/app_controller.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    routes: [
      GoRoute(path: '/', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/servers', builder: (_, _) => const ServersScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: '/chats',
        builder: (_, _) => const ChatListScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) => ChatScreen(
              chatId: state.pathParameters['id'] ?? '',
              chat: state.extra is Chat ? state.extra as Chat : null,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        builder: (_, _) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'profile',
            builder: (_, _) => const ProfileEditScreen(),
          ),
          GoRoute(
            path: 'appearance',
            builder: (_, _) => const AppearanceScreen(),
          ),
        ],
      ),
    ],
    redirect: (context, state) {
      final app = ref.read(appControllerProvider);
      final location = state.matchedLocation;

      if (app.isLoading) {
        return location == '/' ? null : '/';
      }

      final data = app.value;
      if (data == null) return '/servers';

      if (data.activeProfile == null) {
        return location == '/servers' ? null : '/servers';
      }

      if (data.token == null) {
        if (location == '/servers' ||
            location == '/login' ||
            location == '/register') {
          return null;
        }
        return '/login';
      }

      if (location == '/' || location == '/login' || location == '/register') {
        return '/chats';
      }
      return null;
    },
  );

  ref.onDispose(router.dispose);
  return router;
});

class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(appControllerProvider, (_, _) => notifyListeners());
  }
}
