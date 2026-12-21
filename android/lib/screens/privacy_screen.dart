import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/privacy_policy.dart';
import '../models/server_profile.dart';
import '../services/api_client.dart';
import '../widgets/error_box.dart';

/// Показывает политику конфиденциальности активного сервера.
/// Текст загружается с этого же сервера, поэтому подмены на чужую политику нет.
class PrivacyScreen extends ConsumerStatefulWidget {
  const PrivacyScreen({super.key, required this.profile});

  final ServerProfile profile;

  @override
  ConsumerState<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends ConsumerState<PrivacyScreen> {
  late Future<PrivacyPolicy> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<PrivacyPolicy> _load() {
    return ApiClient(profile: widget.profile).privacy();
  }

  void _retry() {
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Конфиденциальность'),
        centerTitle: false,
      ),
      body: FutureBuilder<PrivacyPolicy>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                ErrorBox(message: snapshot.error.toString()),
                const SizedBox(height: 12),
                FilledButton.tonal(
                  onPressed: _retry,
                  child: const Text('Повторить'),
                ),
              ],
            );
          }
          final policy = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Text(
                policy.title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (policy.updated.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Обновлено: ${policy.updated}',
                  style: const TextStyle(
                    color: FlashColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
              if (policy.operator.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Сервер: ${policy.operator}',
                  style: const TextStyle(
                    color: FlashColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
              if (policy.intro.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  policy.intro,
                  style: const TextStyle(
                    color: FlashColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
              for (final section in policy.sections)
                _PolicySection(section: section),
              if (policy.contact.isNotEmpty) ...[
                const SizedBox(height: 20),
                const Text(
                  'Контакты',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  policy.contact,
                  style: const TextStyle(
                    color: FlashColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Text(
                widget.profile.baseUrl,
                style: const TextStyle(
                  color: FlashColors.textMuted,
                  fontSize: 11.5,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PolicySection extends StatelessWidget {
  const _PolicySection({required this.section});

  final PrivacySection section;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (section.title.isNotEmpty)
            Text(
              section.title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          for (final paragraph in section.paragraphs)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                paragraph,
                style: const TextStyle(
                  color: FlashColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ),
          for (final bullet in section.bullets)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 7, right: 8),
                    child: Icon(
                      Icons.circle,
                      size: 5,
                      color: FlashColors.textSecondary,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      bullet,
                      style: const TextStyle(
                        color: FlashColors.textSecondary,
                        height: 1.5,
                      ),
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
