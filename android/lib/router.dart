import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'models/chat.dart';
import 'screens/appearance_screen.dart';
import 'screens/chat_info_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/create_chat_screen.dart';
import 'screens/home_shell.dart';
import 'screens/language_screen.dart';
import 'screens/login_screen.dart';
import 'screens/profile_edit_screen.dart';
import 'screens/register_screen.dart';
import 'screens/search_screen.dart';
import 'screens/servers_screen.dart';
import 'screens/sessions_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/stickers_screen.dart';
import 'screens/user_profile_screen.dart';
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
        builder: (_, _) => const HomeShell(index: 0),
        routes: [
          GoRoute(
            path: 'create',
            builder: (_, _) => const CreateChatScreen(),
          ),
          GoRoute(
            path: ':id',
            builder: (context, state) => ChatScreen(
              chatId: state.pathParameters['id'] ?? '',
              chat: state.extra is Chat ? state.extra as Chat : null,
            ),
            routes: [
              GoRoute(
                path: 'info',
                builder: (context, state) => ChatInfoScreen(
                  chatId: state.pathParameters['id'] ?? '',
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
      GoRoute(
        path: '/settings',
        builder: (_, _) => const HomeShell(index: 1),
        routes: [
          GoRoute(
            path: 'profile',
            builder: (_, _) => const ProfileEditScreen(),
          ),
          GoRoute(
            path: 'appearance',
            builder: (_, _) => const AppearanceScreen(),
          ),
          GoRoute(
            path: 'language',
            builder: (_, _) => const LanguageScreen(),
          ),
          GoRoute(
            path: 'sessions',
            builder: (_, _) => const SessionsScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/users/:username',
        builder: (context, state) =>
            UserProfileScreen(username: state.pathParameters['username'] ?? ''),
      ),
      GoRoute(path: '/stickers', builder: (_, _) => const StickersScreen()),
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
