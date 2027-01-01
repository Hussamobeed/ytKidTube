import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/video_item.dart';
import '../providers/app_provider.dart';
import '../utils/constants.dart';

/// Every approved video and Short, with search and a Videos/Shorts
/// filter so a parent can find and remove any single item even after
/// importing a whole channel. Swipe left or tap the trash icon.
class ManageVideosScreen extends StatefulWidget {
  const ManageVideosScreen({super.key});

  @override
  State<ManageVideosScreen> createState() => _ManageVideosScreenState();
}

class _ManageVideosScreenState extends State<ManageVideosScreen> {
  String _query = '';
  int _filter = 0; // 0 = all, 1 = videos, 2 = shorts

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ytDarkBg,
      appBar: AppBar(
        backgroundColor: AppColors.ytDarkBg,
        title: const Text('Manage Videos',
            style: TextStyle(color: AppColors.white)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Consumer<AppProvider>(
        builder: (context, provider, child) {
          final query = _query.trim().toLowerCase();
          final videos = provider.allVideos.where((video) {
            if (_filter == 1 && video.isShort) return false;
            if (_filter == 2 && !video.isShort) return false;
            if (query.isEmpty) return true;
            return video.title.toLowerCase().contains(query) ||
                video.channelName.toLowerCase().contains(query);
          }).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: TextField(
                  onChanged: (value) => setState(() => _query = value),
                  style: const TextStyle(color: AppColors.white),
                  decoration: InputDecoration(
                    hintText: 'Search title or channel…',
                    hintStyle: const TextStyle(color: AppColors.ytGrey),
                    prefixIcon:
                        const Icon(Icons.search, color: AppColors.ytGrey),
                    filled: true,
                    fillColor: AppColors.ytDarkSurface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    _filterChip('All (${provider.allVideos.length})', 0),
                    const SizedBox(width: 8),
                    _filterChip('Videos (${provider.regularVideos.length})', 1),
                    const SizedBox(width: 8),
                    _filterChip('Shorts (${provider.shorts.length})', 2),
                  ],
                ),
              ),
              Expanded(
                child: videos.isEmpty
                    ? const Center(
                        child: Text(
                          'No videos match',
                          style:
                              TextStyle(color: AppColors.ytGrey, fontSize: 16),
                        ),
                      )
                    : _buildList(provider, videos),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _filterChip(String label, int value) {
    final selected = _filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _filter = value),
      backgroundColor: AppColors.ytDarkSurface,
      selectedColor: AppColors.ytRed,
      labelStyle: TextStyle(
          color: selected ? Colors.white : AppColors.ytGrey, fontSize: 12),
      side: BorderSide.none,
      showCheckmark: false,
    );
  }

  Widget _buildList(AppProvider provider, List<VideoItem> videos) {
          return ListView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: videos.length,
            itemBuilder: (context, index) {
              final video = videos[index];
              return Dismissible(
                key: Key(video.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  color: AppColors.ytRed,
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                onDismissed: (_) => provider.removeVideo(video.id),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: SizedBox(
                      width: 120,
                      height: 68,
                      child: CachedNetworkImage(
                        imageUrl: video.thumbnailUrl,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                            color: AppColors.ytDarkSurface),
                        errorWidget: (_, __, ___) => Container(
                          color: AppColors.ytDarkSurface,
                          child: const Icon(Icons.error,
                              color: AppColors.ytGrey),
                        ),
                      ),
                    ),
                  ),
                  title: Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.white, fontSize: 13),
                  ),
                  subtitle: Row(
                    children: [
                      Text(
                        video.channelName,
                        style: const TextStyle(
                            color: AppColors.ytGrey, fontSize: 11),
                      ),
                      if (video.isShort) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppColors.ytRed,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'SHORT',
                            style: TextStyle(
                                color: Colors.white, fontSize: 9,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ],
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline,
                        color: AppColors.ytRed, size: 22),
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          backgroundColor: AppColors.ytDarkSurface,
                          title: const Text('Remove Video',
                              style: TextStyle(color: AppColors.white)),
                          content: Text(
                            'Remove "${video.title}" from the approved list?',
                            style: const TextStyle(color: AppColors.ytGrey),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Cancel',
                                  style:
                                      TextStyle(color: AppColors.ytGrey)),
                            ),
                            ElevatedButton(
                              onPressed: () {
                                provider.removeVideo(video.id);
                                Navigator.pop(ctx);
                              },
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.ytRed),
                              child: const Text('Remove',
                                  style:
                                      TextStyle(color: AppColors.white)),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          );
  }
}
