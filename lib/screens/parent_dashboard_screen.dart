import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../utils/app_version.dart';
import '../utils/constants.dart';
import '../utils/player_quality.dart';
import '../widgets/update_dialog.dart';
import 'manage_videos_screen.dart';
import 'manage_channels_screen.dart';
import 'search_add_screen.dart';
import 'sync_screen.dart';

class ParentDashboardScreen extends StatelessWidget {
  const ParentDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ytDarkBg,
      appBar: AppBar(
        backgroundColor: AppColors.ytDarkBg,
        title: const Text('Parent Dashboard',
            style: TextStyle(color: AppColors.white)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.white),
          onPressed: () {
            Provider.of<AppProvider>(context, listen: false).exitParentMode();
            Navigator.pop(context);
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: AppColors.white),
            onPressed: () => _showSettingsDialog(context),
          ),
        ],
      ),
      body: Consumer<AppProvider>(
        builder: (context, provider, child) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Stats
                Row(
                  children: [
                    _buildStatCard(
                      'Videos',
                      '${provider.allVideos.length}',
                      Icons.play_circle_outline,
                      AppColors.ytRed,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const ManageVideosScreen()),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _buildStatCard(
                      'Shorts',
                      '${provider.shorts.length}',
                      Icons.flash_on,
                      Colors.orange,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const ManageVideosScreen()),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _buildStatCard(
                      'Channels',
                      '${provider.allowedChannels.length}',
                      Icons.people_outline,
                      Colors.blue,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const ManageChannelsScreen()),
                      ),
                    ),
                  ],
                ),
                if (provider.importStatus != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.ytDarkSurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppColors.ytRed),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            provider.importStatus!,
                            style: const TextStyle(
                                color: AppColors.white, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),

                // Quick actions
                const Text(
                  'Quick Actions',
                  style: TextStyle(
                    color: AppColors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),

                _buildActionTile(
                  context,
                  Icons.add_circle_outline,
                  'Add Video by URL',
                  'Paste a YouTube video URL to add it',
                  () => _showAddVideoDialog(context),
                ),
                _buildActionTile(
                  context,
                  Icons.search,
                  'Search & Add Videos',
                  'Search YouTube and approve videos',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const SearchAddScreen()),
                  ),
                ),
                _buildActionTile(
                  context,
                  Icons.playlist_add,
                  'Add Channel',
                  'Add ALL videos and Shorts from a YouTube channel',
                  () => _showAddChannelDialog(context),
                ),
                _buildActionTile(
                  context,
                  Icons.video_library,
                  'Manage Videos',
                  'View and remove approved videos',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const ManageVideosScreen()),
                  ),
                ),
                _buildActionTile(
                  context,
                  Icons.people,
                  'Manage Channels',
                  'Allow or block channels',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const ManageChannelsScreen()),
                  ),
                ),
                _buildActionTile(
                  context,
                  Icons.high_quality_outlined,
                  'Video quality',
                  'Max quality: ${qualityOptions[provider.videoQuality] ?? provider.videoQuality} — lower is smoother on slow connections',
                  () => _showQualityDialog(context),
                ),
                _buildActionTile(
                  context,
                  Icons.sync,
                  'Sync with my devices',
                  'Same Wi-Fi: merge library with your other devices',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const SyncScreen()),
                  ),
                ),
                _buildActionTile(
                  context,
                  Icons.system_update_alt,
                  'Check for updates',
                  'Current version $appVersion',
                  () => checkForUpdatesManually(context),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color,
      {VoidCallback? onTap}) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.ytDarkSurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 8),
              Text(
                value,
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(color: AppColors.ytGrey, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionTile(BuildContext context, IconData icon, String title,
      String subtitle, VoidCallback onTap) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.ytDarkSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: AppColors.ytRed, size: 24),
      ),
      title: Text(title,
          style: const TextStyle(color: AppColors.white, fontSize: 15)),
      subtitle: Text(subtitle,
          style: const TextStyle(color: AppColors.ytGrey, fontSize: 12)),
      trailing:
          const Icon(Icons.chevron_right, color: AppColors.ytGrey, size: 20),
      onTap: onTap,
    );
  }

  void _showAddVideoDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ytDarkSurface,
        title:
            const Text('Add Video', style: TextStyle(color: AppColors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Paste a YouTube video URL:',
              style: TextStyle(color: AppColors.ytGrey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              style: const TextStyle(color: AppColors.white),
              decoration: InputDecoration(
                hintText: 'https://youtube.com/watch?v=...',
                hintStyle: const TextStyle(color: AppColors.ytGrey),
                filled: true,
                fillColor: AppColors.ytDarkBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('Cancel', style: TextStyle(color: AppColors.ytGrey)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final provider = Provider.of<AppProvider>(context, listen: false);
              final video =
                  await provider.addVideoByUrl(controller.text.trim());
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(video != null
                        ? 'Video added: ${video.title}'
                        : provider.lastError ??
                            'Failed to add video. Check URL.'),
                    backgroundColor:
                        video != null ? Colors.green : AppColors.ytRed,
                    duration: Duration(seconds: video != null ? 4 : 8),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.ytRed),
            child: const Text('Add', style: TextStyle(color: AppColors.white)),
          ),
        ],
      ),
    );
  }

  void _showAddChannelDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ytDarkSurface,
        title:
            const Text('Add Channel', style: TextStyle(color: AppColors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Paste a YouTube channel URL. All of its videos and '
              'Shorts will be added; you can remove any of them later '
              'from Manage Videos. Big channels can take a few minutes:', 
              style: TextStyle(color: AppColors.ytGrey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              style: const TextStyle(color: AppColors.white),
              decoration: InputDecoration(
                hintText: 'https://youtube.com/@channel',
                hintStyle: const TextStyle(color: AppColors.ytGrey),
                filled: true,
                fillColor: AppColors.ytDarkBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('Cancel', style: TextStyle(color: AppColors.ytGrey)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final provider = Provider.of<AppProvider>(context, listen: false);
              final channel =
                  await provider.addChannelByUrl(controller.text.trim());
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(channel != null
                        ? provider.lastImportSummary ??
                            'Channel added: ${channel.name}'
                        : provider.lastError ??
                            'Failed to add channel. Check URL.'),
                    backgroundColor:
                        channel != null ? Colors.green : AppColors.ytRed,
                    duration: Duration(seconds: channel != null ? 6 : 8),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.ytRed),
            child: const Text('Add', style: TextStyle(color: AppColors.white)),
          ),
        ],
      ),
    );
  }

  void _showQualityDialog(BuildContext context) {
    final provider = Provider.of<AppProvider>(context, listen: false);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ytDarkSurface,
        title: const Text('Video quality',
            style: TextStyle(color: AppColors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'If videos crawl or stutter while audio is fine, choose a '
              'lower max quality. Applies to videos and Shorts.',
              style: TextStyle(color: AppColors.ytGrey, fontSize: 13),
            ),
            const SizedBox(height: 8),
            for (final entry in qualityOptions.entries)
              RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.value,
                    style: const TextStyle(color: AppColors.white)),
                value: entry.key,
                groupValue: provider.videoQuality,
                activeColor: AppColors.ytRed,
                onChanged: (value) {
                  if (value != null) provider.setVideoQuality(value);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showSettingsDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.ytDarkSurface,
        title:
            const Text('Change PIN', style: TextStyle(color: AppColors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Enter a new 4-6 digit PIN:',
              style: TextStyle(color: AppColors.ytGrey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: AppColors.white, fontSize: 24, letterSpacing: 8),
              decoration: InputDecoration(
                counterText: '',
                filled: true,
                fillColor: AppColors.ytDarkBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('Cancel', style: TextStyle(color: AppColors.ytGrey)),
          ),
          ElevatedButton(
            onPressed: () {
              final newPin = controller.text.trim();
              if (newPin.length >= 4) {
                Provider.of<AppProvider>(context, listen: false)
                    .setParentPin(newPin);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('PIN updated successfully'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.ytRed),
            child:
                const Text('Update', style: TextStyle(color: AppColors.white)),
          ),
        ],
      ),
    );
  }
}
