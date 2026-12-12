import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'router.dart';
import 'screens/call_overlay.dart';
import 'screens/first_run_splash.dart';
import 'state/appearance_controller.dart';

class FlashApp extends ConsumerWidget {
  const FlashApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final appearance = ref.watch(appearanceProvider).value;
    final theme = FlashTheme.dark(
      accent: appearance?.accent ?? FlashColors.accent,
    );
    final textScale = appearance?.textScale ?? 1;
    return MaterialApp.router(
      title: 'Flash',
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: theme,
      themeMode: ThemeMode.dark,
      routerConfig: router,
      builder: (context, child) {
        final content = CallOverlayHost(
          child: child ?? const SizedBox.shrink(),
        );
        final splash = FirstRunSplash(child: content);
        if ((textScale - 1).abs() < 0.01) return splash;
        return MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: splash,
        );
      },
    );
  }
}
