import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_version.dart';

/// A newer release found on GitHub, with a downloadable APK asset.
class UpdateInfo {
  final String version;
  final String tagName;
  final String releaseName;
  final String releaseNotes;
  final String apkUrl;
  final int apkSizeBytes;

  const UpdateInfo({
    required this.version,
    required this.tagName,
    required this.releaseName,
    required this.releaseNotes,
    required this.apkUrl,
    required this.apkSizeBytes,
  });
}

/// Outcome of an update check: an available [update], up-to-date (both
/// null), or a plain-language [errorMessage].
class UpdateCheckResult {
  final UpdateInfo? update;
  final String? errorMessage;

  const UpdateCheckResult.available(this.update) : errorMessage = null;
  const UpdateCheckResult.upToDate()
      : update = null,
        errorMessage = null;
  const UpdateCheckResult.failure(this.errorMessage) : update = null;

  bool get isUpdateAvailable => update != null;
  bool get isError => errorMessage != null;
}

/// In-app updates from GitHub Releases, modelled on the Heranjib app:
/// check the releases API, download the APK with progress, then hand it
/// to the Android package installer via a MethodChannel.
class UpdateService {
  static const String _releasesApiUrl =
      'https://api.github.com/repos/Hussamobeed/ytKidTube/releases';
  static const MethodChannel _installerChannel =
      MethodChannel('kidtube/installer');
  static const String _lastAutoCheckKey = 'last_update_auto_check_ms';
  static const Duration _autoCheckInterval = Duration(hours: 12);

  /// True when the automatic (on-launch) check is due.
  Future<bool> shouldAutoCheck() async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt(_lastAutoCheckKey) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    return now - last >= _autoCheckInterval.inMilliseconds;
  }

  Future<void> markAutoCheckDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
        _lastAutoCheckKey, DateTime.now().millisecondsSinceEpoch);
  }

  /// Checks GitHub for the newest non-draft, non-prerelease release that
  /// has an .apk asset, and compares it with the running app version.
  Future<UpdateCheckResult> checkForUpdate() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = 'KidTube/$appVersion (Android)';
    try {
      final request = await client
          .getUrl(Uri.parse(_releasesApiUrl))
          .timeout(const Duration(seconds: 15));
      request.headers
          .set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      final response =
          await request.close().timeout(const Duration(seconds: 15));
      final body = await response.transform(utf8.decoder).join().timeout(
            const Duration(seconds: 15),
          );

      if (response.statusCode == 404) {
        return const UpdateCheckResult.failure(
            'No updates have been published yet.');
      }
      if (response.statusCode != 200) {
        return UpdateCheckResult.failure(
            'GitHub could not be checked (error ${response.statusCode}). '
            'Try again later.');
      }

      final decoded = jsonDecode(body);
      if (decoded is! List) {
        return const UpdateCheckResult.failure(
            'GitHub returned unexpected data. Try again later.');
      }

      UpdateInfo? best;
      for (final entry in decoded) {
        if (entry is! Map<String, dynamic>) continue;
        if (entry['draft'] == true || entry['prerelease'] == true) continue;

        final tagName = (entry['tag_name'] as String?)?.trim() ?? '';
        if (tagName.isEmpty) continue;

        String? apkUrl;
        var apkSize = 0;
        final assets = entry['assets'];
        if (assets is List) {
          for (final asset in assets) {
            if (asset is! Map<String, dynamic>) continue;
            final name = (asset['name'] as String?) ?? '';
            if (name.toLowerCase().endsWith('.apk')) {
              apkUrl = asset['browser_download_url'] as String?;
              apkSize = (asset['size'] as num?)?.toInt() ?? 0;
              break;
            }
          }
        }
        if (apkUrl == null || apkUrl.isEmpty) continue;

        final candidate = UpdateInfo(
          version: normalizeVersion(tagName),
          tagName: tagName,
          releaseName: ((entry['name'] as String?)?.trim().isNotEmpty == true)
              ? entry['name'] as String
              : tagName,
          releaseNotes: (entry['body'] as String?)?.trim() ?? '',
          apkUrl: apkUrl,
          apkSizeBytes: apkSize,
        );
        if (best == null ||
            compareVersions(candidate.version, best.version) > 0) {
          best = candidate;
        }
      }

      if (best != null && isNewerVersion(best.version, appVersion)) {
        return UpdateCheckResult.available(best);
      }
      return const UpdateCheckResult.upToDate();
    } on SocketException {
      return const UpdateCheckResult.failure(
          'Could not reach GitHub. Check your internet connection.');
    } on TimeoutException {
      return const UpdateCheckResult.failure(
          'Could not reach GitHub. Check your internet connection.');
    } catch (e) {
      developer.log('Update check failed: $e');
      return const UpdateCheckResult.failure(
          'Could not check for updates. Check your internet connection.');
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads the APK to `<temp>/updates/kidtube-update.apk`, following
  /// redirects. [onProgress] receives 0.0–1.0, or null when the total
  /// size is unknown.
  Future<File> downloadApk(
    UpdateInfo update, {
    void Function(double? progress)? onProgress,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final updatesDir = Directory('${tempDir.path}/updates');
    await updatesDir.create(recursive: true);
    final targetFile = File('${updatesDir.path}/kidtube-update.apk');
    if (await targetFile.exists()) {
      await targetFile.delete();
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = 'KidTube/$appVersion (Android)';
    try {
      // HttpClient follows redirects by default (GitHub asset downloads
      // redirect to a signed storage URL).
      final request = await client
          .getUrl(Uri.parse(update.apkUrl))
          .timeout(const Duration(seconds: 20));
      final response =
          await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('Download failed (error ${response.statusCode}).');
      }

      final totalBytes = response.contentLength > 0
          ? response.contentLength
          : update.apkSizeBytes;
      var downloaded = 0;
      final sink = targetFile.openWrite();
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          downloaded += chunk.length;
          if (onProgress != null) {
            onProgress(totalBytes > 0
                ? (downloaded / totalBytes).clamp(0.0, 1.0)
                : null);
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      return targetFile;
    } finally {
      client.close(force: true);
    }
  }

  /// Whether Android currently allows this app to install packages
  /// ("Install unknown apps" permission, Android 8+).
  Future<bool> canInstallPackages() async {
    try {
      final result =
          await _installerChannel.invokeMethod<bool>('canInstallPackages');
      return result ?? true;
    } on PlatformException catch (e) {
      developer.log('canInstallPackages failed: $e');
      return true;
    }
  }

  /// Opens the system "Install unknown apps" settings page for this app.
  Future<void> openUnknownSourcesSettings() async {
    await _installerChannel.invokeMethod<void>('openUnknownSourcesSettings');
  }

  /// Hands the downloaded APK to the Android package installer.
  Future<void> installApk(File apkFile) async {
    await _installerChannel.invokeMethod<void>('installApk', {
      'path': apkFile.path,
    });
  }
}
