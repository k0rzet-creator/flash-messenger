import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../state/appearance_controller.dart';
import 'chat_list_screen.dart';
import 'settings_screen.dart';

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.index});

  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appearanceProvider.select((value) => value.value?.language ?? 'ru'));
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBody: true,
      body: Stack(
        children: [
          IndexedStack(
            index: index,
            children: const [
              ChatListScreen(embedded: true),
              SettingsScreen(embedded: true),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Center(child: _BottomPill(index: index)),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomPill extends StatelessWidget {
  const _BottomPill({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final materialYou = FlashTheme.isMaterialYou(context);
    final selectedFill = FlashTheme.selectedFill(context);
    final onSelectedFill = FlashTheme.onSelectedFill(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(materialYou ? 28 : 999),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PillItem(
            icon: Icons.chat_bubble_rounded,
            label: tr('Чаты', 'Chats'),
            selected: index == 0,
            accent: selectedFill,
            foreground: onSelectedFill,
            unselected: scheme.onSurfaceVariant,
            onTap: () => context.go('/chats'),
          ),
          const SizedBox(width: 4),
          _PillItem(
            icon: Icons.settings_rounded,
            label: tr('Настройки', 'Settings'),
            selected: index == 1,
            accent: selectedFill,
            foreground: onSelectedFill,
            unselected: scheme.onSurfaceVariant,
            onTap: () => context.go('/settings'),
          ),
        ],
      ),
    );
  }
}

class _PillItem extends StatelessWidget {
  const _PillItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.foreground,
    required this.unselected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final Color foreground;
  final Color unselected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: selected ? foreground : unselected,
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: selected ? foreground : unselected,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
