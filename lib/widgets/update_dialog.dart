import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/update_service.dart';
import '../utils/app_version.dart';
import '../utils/constants.dart';

final UpdateService _updateService = UpdateService();

/// Automatic check on app launch, throttled to once per 12 hours.
/// Silent when up to date or when the check fails.
Future<void> maybeCheckForUpdateOnLaunch(BuildContext context) async {
  try {
    if (!await _updateService.shouldAutoCheck()) return;
    final result = await _updateService.checkForUpdate();
    if (result.isError) return; // Try again next launch.
    await _updateService.markAutoCheckDone();
    if (result.isUpdateAvailable && context.mounted) {
      await showUpdateDialog(context, result.update!);
    }
  } catch (e) {
    developer.log('Auto update check failed: $e');
  }
}

/// Manual "Check for updates" from the parent dashboard, with feedback
/// for every outcome.
Future<void> checkForUpdatesManually(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    const SnackBar(
      content: Text('Checking for updates…'),
      duration: Duration(seconds: 2),
    ),
  );

  final result = await _updateService.checkForUpdate();
  if (!context.mounted) return;

  if (result.isUpdateAvailable) {
    await showUpdateDialog(context, result.update!);
  } else if (result.isError) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(result.errorMessage!),
        backgroundColor: AppColors.ytRed,
        duration: const Duration(seconds: 5),
      ),
    );
  } else {
    messenger.showSnackBar(
      SnackBar(
        content: Text('KidTube is up to date (version $appVersion).'),
        backgroundColor: Colors.green,
      ),
    );
  }
}

Future<void> showUpdateDialog(BuildContext context, UpdateInfo update) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _UpdateDialog(update: update),
  );
}

enum _UpdateStage { prompt, downloading, needsPermission, error }

class _UpdateDialog extends StatefulWidget {
  final UpdateInfo update;

  const _UpdateDialog({required this.update});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  _UpdateStage _stage = _UpdateStage.prompt;
  double? _progress;
  String? _errorMessage;
  File? _downloadedApk;

  Future<void> _downloadAndInstall() async {
    setState(() {
      _stage = _UpdateStage.downloading;
      _progress = null;
      _errorMessage = null;
    });
    try {
      final apk = await _updateService.downloadApk(
        widget.update,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      _downloadedApk = apk;
      await _install();
    } on SocketException {
      _showError('Download failed. Check your internet connection.');
    } catch (e) {
      developer.log('Update download failed: $e');
      _showError('Download failed. Check your internet connection '
          'and try again.');
    }
  }

  Future<void> _install() async {
    final apk = _downloadedApk;
    if (apk == null) return;
    try {
      if (!await _updateService.canInstallPackages()) {
        if (mounted) setState(() => _stage = _UpdateStage.needsPermission);
        return;
      }
      await _updateService.installApk(apk);
      if (mounted) Navigator.of(context).pop();
    } on PlatformException catch (e) {
      developer.log('Update install failed: $e');
      _showError('Could not start the installer. '
          'Allow "Install unknown apps" for KidTube and try again.');
    } catch (e) {
      developer.log('Update install failed: $e');
      _showError('Could not start the installer. Try again.');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _stage = _UpdateStage.error;
      _errorMessage = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    return AlertDialog(
      backgroundColor: AppColors.ytDarkSurface,
      title: Text(
        'Update available: ${update.version}',
        style: const TextStyle(color: AppColors.white),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'You have version $appVersion.',
            style: const TextStyle(color: AppColors.ytGrey),
          ),
          if (update.releaseNotes.isNotEmpty &&
              _stage == _UpdateStage.prompt) ...[
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: SingleChildScrollView(
                child: Text(
                  update.releaseNotes,
                  style: const TextStyle(color: AppColors.white, fontSize: 13),
                ),
              ),
            ),
          ],
          if (_stage == _UpdateStage.downloading) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: _progress,
              color: AppColors.ytRed,
              backgroundColor: AppColors.ytDarkBg,
            ),
            const SizedBox(height: 8),
            Text(
              _progress != null
                  ? 'Downloading… ${(_progress! * 100).round()}%'
                  : 'Downloading…',
              style: const TextStyle(color: AppColors.ytGrey),
            ),
          ],
          if (_stage == _UpdateStage.needsPermission) ...[
            const SizedBox(height: 12),
            const Text(
              'Android needs your permission to install updates from '
              'KidTube. Tap "Open settings", allow "Install unknown '
              'apps", then come back and tap Install.',
              style: TextStyle(color: AppColors.white, fontSize: 13),
            ),
          ],
          if (_stage == _UpdateStage.error && _errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: const TextStyle(color: AppColors.ytRed, fontSize: 13),
            ),
          ],
        ],
      ),
      actions: _buildActions(),
    );
  }

  List<Widget> _buildActions() {
    switch (_stage) {
      case _UpdateStage.prompt:
        return [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child:
                const Text('Later', style: TextStyle(color: AppColors.ytGrey)),
          ),
          ElevatedButton(
            onPressed: _downloadAndInstall,
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.ytRed),
            child: const Text('Download & install',
                style: TextStyle(color: AppColors.white)),
          ),
        ];
      case _UpdateStage.downloading:
        return [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child:
                const Text('Hide', style: TextStyle(color: AppColors.ytGrey)),
          ),
        ];
      case _UpdateStage.needsPermission:
        return [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child:
                const Text('Later', style: TextStyle(color: AppColors.ytGrey)),
          ),
          TextButton(
            onPressed: () => _updateService.openUnknownSourcesSettings(),
            child: const Text('Open settings',
                style: TextStyle(color: AppColors.white)),
          ),
          ElevatedButton(
            onPressed: _install,
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.ytRed),
            child:
                const Text('Install', style: TextStyle(color: AppColors.white)),
          ),
        ];
      case _UpdateStage.error:
        return [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child:
                const Text('Later', style: TextStyle(color: AppColors.ytGrey)),
          ),
          ElevatedButton(
            onPressed: _downloadAndInstall,
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.ytRed),
            child: const Text('Try again',
                style: TextStyle(color: AppColors.white)),
          ),
        ];
    }
  }
}
