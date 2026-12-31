import 'dart:io';

import 'package:dio/dio.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Version of this build. Keep in sync with pubspec.yaml (version: X.Y.Z+build).
const kAppVersionName = '1.1.0';
const kAppVersionBuild = 14;

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.build,
    required this.url,
    required this.notesRu,
    required this.notesEn,
    this.minBuild = 0,
  });

  final String version;
  final int build;
  final String url;
  final String notesRu;
  final String notesEn;
  final int minBuild;

  bool get isNewerThanCurrent => build > kAppVersionBuild;

  String notes(bool english) {
    final ru = notesRu.trim();
    final en = notesEn.trim();
    if (english && en.isNotEmpty) return en;
    if (!english && ru.isNotEmpty) return ru;
    return en.isNotEmpty ? en : ru;
  }
}

String _trimUrl(String baseUrl) => baseUrl.replaceAll(RegExp(r'/+$'), '');

/// Ask the active server for the latest Android build. Never throws: on any
/// network/parse error returns null so the app simply continues without nagging.
Future<AppUpdateInfo?> fetchAppUpdate(String baseUrl) async {
  try {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
      ),
    );
    final response = await dio.get<dynamic>('${_trimUrl(baseUrl)}/api/app-version');
    final data = response.data;
    if (data is! Map) return null;
    final android = data['android'];
    if (android is! Map) return null;
    final build = int.tryParse('${android['build']}') ?? 0;
    final url = '${android['url'] ?? ''}'.trim();
    if (build <= 0 || url.isEmpty) return null;
    final notes = android['notes'];
    return AppUpdateInfo(
      version: '${android['version'] ?? ''}'.trim().isEmpty
          ? '$build'
          : '${android['version']}'.trim(),
      build: build,
      url: url,
      notesRu: notes is Map ? '${notes['ru'] ?? ''}' : '',
      notesEn: notes is Map ? '${notes['en'] ?? ''}' : '',
      minBuild: int.tryParse('${android['min_build']}') ?? 0,
    );
  } catch (_) {
    return null;
  }
}

const _postponedBuildKey = 'flash.update.postponed_build';
const _postponedAtKey = 'flash.update.postponed_at';

/// Updates are optional: "Later" hides this build for a day, after which the
/// app may gently remind again.
Future<bool> isUpdatePostponed(int build) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final postponedBuild = prefs.getInt(_postponedBuildKey);
    final postponedAt = prefs.getInt(_postponedAtKey) ?? 0;
    if (postponedBuild == null || postponedBuild < build) return false;
    final elapsed = DateTime.now().millisecondsSinceEpoch - postponedAt;
    return elapsed >= 0 && elapsed < const Duration(hours: 24).inMilliseconds;
  } catch (_) {
    return false;
  }
}

Future<void> postponeUpdate(int build) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_postponedBuildKey, build);
    await prefs.setInt(
      _postponedAtKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  } catch (_) {}
}

class UpdateInstallResult {
  const UpdateInstallResult(this.ok, this.message);

  final bool ok;
  final String message;
}

/// Download the APK from our own server into the temp directory and hand it
/// to the system package installer. The user still confirms installation.
Future<UpdateInstallResult> downloadAndInstallUpdate(
  AppUpdateInfo info, {
  void Function(int received, int total)? onProgress,
  CancelToken? cancelToken,
}) async {
  try {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/flash-update-${info.build}.apk');
    final existing = await file.exists() ? await file.length() : 0;
    final looksComplete = existing > 1024 * 1024;
    if (!looksComplete) {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      await dio.download(
        info.url,
        file.path,
        cancelToken: cancelToken,
        onReceiveProgress: onProgress,
        deleteOnError: true,
      );
    }
    final opened = await OpenFilex.open(file.path);
    if (opened.type != ResultType.done) {
      return UpdateInstallResult(false, opened.message);
    }
    return const UpdateInstallResult(true, '');
  } catch (error) {
    return UpdateInstallResult(false, '$error');
  }
}
