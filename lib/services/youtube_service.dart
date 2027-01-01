import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:uuid/uuid.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../models/channel_item.dart';
import '../models/video_item.dart';
import '../utils/youtube_url_parser.dart';

export '../utils/youtube_url_parser.dart'
    show ParsedYouTubeVideo, parseYouTubeVideoId;

/// Result of fetching a single video: either [video] or a plain-language
/// [errorMessage] the parent can act on. Never both null.
class VideoFetchResult {
  final VideoItem? video;
  final String? errorMessage;

  const VideoFetchResult.success(this.video) : errorMessage = null;
  const VideoFetchResult.failure(this.errorMessage) : video = null;

  bool get isSuccess => video != null;
}

/// Result of fetching a channel: either [channel] or [errorMessage].
class ChannelFetchResult {
  final ChannelItem? channel;
  final String? errorMessage;

  const ChannelFetchResult.success(this.channel) : errorMessage = null;
  const ChannelFetchResult.failure(this.errorMessage) : channel = null;

  bool get isSuccess => channel != null;
}

/// Result of fetching a channel's whole catalogue: every regular video
/// and every Short, split by kind, plus a plain-language [errorMessage]
/// when fetching stopped early (the lists then hold what was collected).
class ChannelContentResult {
  final List<VideoItem> videos;
  final List<VideoItem> shorts;
  final String? errorMessage;

  const ChannelContentResult({
    required this.videos,
    required this.shorts,
    this.errorMessage,
  });

  int get total => videos.length + shorts.length;
}

const String _networkErrorMessage =
    'Could not reach YouTube. Check your internet connection — '
    'in mainland China YouTube only works with a VPN turned on.';

class _OEmbedOutcome {
  final Map<String, dynamic>? data;
  final String? errorMessage;

  const _OEmbedOutcome.success(this.data) : errorMessage = null;
  const _OEmbedOutcome.failure(this.errorMessage) : data = null;
}

class YouTubeService {
  YoutubeExplode? _yt;
  final Uuid _uuid = const Uuid();

  YoutubeExplode get yt {
    _yt ??= YoutubeExplode();
    return _yt!;
  }

  /// Extract @handle from a URL like https://www.youtube.com/@CyberBugz
  String? _extractHandle(String input) {
    final cleaned = input.trim();

    // Direct handle: @CyberBugz
    if (cleaned.startsWith('@')) {
      return cleaned;
    }

    // URL format: https://www.youtube.com/@CyberBugz
    final uri = Uri.tryParse(cleaned);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      for (final segment in uri.pathSegments) {
        if (segment.startsWith('@')) {
          return segment;
        }
      }
    }

    // Check if URL contains /@
    final handleMatch = RegExp(r'/@([\w.-]+)').firstMatch(cleaned);
    if (handleMatch != null) {
      return '@${handleMatch.group(1)}';
    }

    return null;
  }

  /// Resolve a channel URL/handle/ID to a Channel object
  Future<Channel?> _resolveChannel(String input) async {
    final cleaned = input.trim();
    developer.log('Resolving channel from: $cleaned');

    // 1. Try @handle format
    final handle = _extractHandle(cleaned);
    if (handle != null) {
      developer.log('Detected handle: $handle');
      try {
        final channel = await yt.channels.getByHandle(handle).timeout(
              const Duration(seconds: 20),
            );
        developer.log(
            'Resolved handle to channel: ${channel.title} (${channel.id})');
        return channel;
      } catch (e) {
        developer.log('getByHandle failed for $handle: $e');
      }
    }

    // 2. Try standard channel ID (UC...)
    try {
      final channelId = ChannelId.parseChannelId(cleaned);
      if (channelId != null) {
        developer.log('Parsed channel ID: $channelId');
        final channel = await yt.channels.get(channelId).timeout(
              const Duration(seconds: 20),
            );
        return channel;
      }
    } catch (e) {
      developer.log('parseChannelId failed: $e');
    }

    // 3. Try as username
    try {
      final username = cleaned
          .replaceAll(RegExp(r'https?://(www\.)?youtube\.com/'), '')
          .replaceAll('user/', '')
          .replaceAll('c/', '')
          .replaceAll('/', '')
          .trim();
      if (username.isNotEmpty) {
        developer.log('Trying as username: $username');
        final channel = await yt.channels.getByUsername(username).timeout(
              const Duration(seconds: 20),
            );
        return channel;
      }
    } catch (e) {
      developer.log('getByUsername failed: $e');
    }

    return null;
  }

  /// Fetches basic metadata from YouTube's public oEmbed endpoint, which
  /// needs no API key and keeps working even when youtube_explode_dart's
  /// scraping breaks after a YouTube change.
  Future<_OEmbedOutcome> _fetchOEmbed(String videoId) async {
    final uri = Uri.https('www.youtube.com', '/oembed', {
      'url': 'https://www.youtube.com/watch?v=$videoId',
      'format': 'json',
    });
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = 'KidTube/1.4.0 (Android)';
    try {
      final request = await client.getUrl(uri).timeout(
            const Duration(seconds: 15),
          );
      final response = await request.close().timeout(
            const Duration(seconds: 15),
          );
      final body = await response.transform(utf8.decoder).join().timeout(
            const Duration(seconds: 15),
          );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          return _OEmbedOutcome.success(decoded);
        }
        return const _OEmbedOutcome.failure(
            'YouTube returned unexpected data for this video. Try again.');
      }
      if (response.statusCode == 401 ||
          response.statusCode == 403 ||
          response.statusCode == 404) {
        return const _OEmbedOutcome.failure(
            'This video is private, deleted, or not available. '
            'Check that the link opens in the YouTube app.');
      }
      return _OEmbedOutcome.failure(
          'YouTube could not load this video (error ${response.statusCode}). '
          'Try again in a moment.');
    } on SocketException {
      return const _OEmbedOutcome.failure(_networkErrorMessage);
    } on TimeoutException {
      return const _OEmbedOutcome.failure(_networkErrorMessage);
    } on HandshakeException {
      return const _OEmbedOutcome.failure(_networkErrorMessage);
    } on HttpException {
      return const _OEmbedOutcome.failure(_networkErrorMessage);
    } catch (e) {
      developer.log('oEmbed fetch failed for $videoId: $e');
      return const _OEmbedOutcome.failure(_networkErrorMessage);
    } finally {
      client.close(force: true);
    }
  }

  /// Best-effort enrichment (duration, real channel ID, views, upload date)
  /// via youtube_explode_dart. Returns null on any failure — the oEmbed
  /// data alone is enough to add the video.
  Future<Video?> _tryEnrich(String videoId) async {
    try {
      return await yt.videos.get(VideoId(videoId)).timeout(
            const Duration(seconds: 10),
          );
    } catch (e) {
      developer.log('Enrichment failed for $videoId (continuing): $e');
      return null;
    }
  }

  /// Fetches one video by URL/ID with a specific, user-facing error.
  Future<VideoFetchResult> getVideoInfoResult(String videoUrl) async {
    final parsed = parseYouTubeVideoId(videoUrl);
    if (parsed == null) {
      developer.log('Failed to parse video ID from URL: $videoUrl');
      return const VideoFetchResult.failure(
          'That does not look like a YouTube video or Shorts link. '
          'Paste a link like youtube.com/watch?v=…, youtu.be/… '
          'or youtube.com/shorts/…');
    }
    developer
        .log('Parsed video ID: ${parsed.id} (short: ${parsed.isShortUrl})');

    // Run oEmbed (primary) and explode enrichment (best effort) together.
    final oEmbedFuture = _fetchOEmbed(parsed.id);
    final enrichFuture = _tryEnrich(parsed.id);
    final oEmbed = await oEmbedFuture;
    final enriched = await enrichFuture;

    if (oEmbed.data == null && enriched == null) {
      return VideoFetchResult.failure(
          oEmbed.errorMessage ?? _networkErrorMessage);
    }

    final data = oEmbed.data;
    final duration = enriched?.duration;
    final isShort =
        parsed.isShortUrl || (duration != null && duration.inSeconds <= 60);

    final title = (data?['title'] as String?)?.trim().isNotEmpty == true
        ? data!['title'] as String
        : (enriched?.title ?? 'Untitled video');
    final channelName =
        (data?['author_name'] as String?)?.trim().isNotEmpty == true
            ? data!['author_name'] as String
            : (enriched?.author ?? '');
    // Real channel ID when enrichment worked; otherwise the author URL,
    // which is still a stable string for the blocked-channel check.
    final channelId =
        enriched?.channelId.value ?? (data?['author_url'] as String? ?? '');
    final thumbnailUrl =
        (data?['thumbnail_url'] as String?)?.trim().isNotEmpty == true
            ? data!['thumbnail_url'] as String
            : 'https://i.ytimg.com/vi/${parsed.id}/hqdefault.jpg';

    return VideoFetchResult.success(VideoItem(
      id: _uuid.v4(),
      youtubeVideoId: parsed.id,
      title: title,
      channelName: channelName,
      channelId: channelId,
      thumbnailUrl: thumbnailUrl,
      channelAvatarUrl: '',
      duration: _formatDuration(duration),
      viewCount: enriched != null
          ? _formatViewCount(enriched.engagement.viewCount)
          : '0',
      publishedAt: enriched?.uploadDate ?? DateTime.now(),
      isShort: isShort,
    ));
  }

  Future<VideoItem?> getVideoInfo(String videoUrl) async {
    final result = await getVideoInfoResult(videoUrl);
    return result.video;
  }

  Future<List<VideoItem>> getChannelVideos(String channelUrl,
      {int limit = 50}) async {
    final videos = <VideoItem>[];
    try {
      developer.log('Fetching channel videos for: $channelUrl');

      final channel = await _resolveChannel(channelUrl);
      if (channel == null) {
        developer.log('Could not resolve channel: $channelUrl');
        return [];
      }

      developer.log(
          'Fetching uploads for channel: ${channel.title} (${channel.id})');
      final uploads = yt.channels.getUploads(channel.id);

      await for (final video in uploads) {
        if (videos.length >= limit) break;
        final duration = video.duration;
        final isShort = duration != null && duration.inSeconds <= 60;

        videos.add(VideoItem(
          id: _uuid.v4(),
          youtubeVideoId: video.id.value,
          title: video.title,
          channelName: video.author,
          channelId: video.channelId.value,
          thumbnailUrl: video.thumbnails.highResUrl,
          duration: _formatDuration(duration),
          viewCount: _formatViewCount(video.engagement.viewCount),
          publishedAt: video.uploadDate ?? DateTime.now(),
          isShort: isShort,
        ));
      }

      developer.log('Fetched ${videos.length} channel videos');
      return videos;
    } catch (e, stackTrace) {
      developer.log('Error fetching channel videos: $e',
          error: e, stackTrace: stackTrace);
      // Return whatever was collected before the failure.
      return videos;
    }
  }


  VideoItem _toVideoItem(Video video, {required bool isShort}) {
    return VideoItem(
      id: _uuid.v4(),
      youtubeVideoId: video.id.value,
      title: video.title,
      channelName: video.author,
      channelId: video.channelId.value,
      thumbnailUrl: video.thumbnails.highResUrl,
      duration: _formatDuration(video.duration),
      viewCount: _formatViewCount(video.engagement.viewCount),
      publishedAt: video.uploadDate ?? DateTime.now(),
      isShort: isShort,
    );
  }

  /// Fetches EVERY regular video and EVERY Short of a channel, paging
  /// through the channel's Videos and Shorts tabs separately so Shorts
  /// are classified by YouTube itself (not by duration). [onProgress]
  /// reports a human-readable status as pages arrive. On failure the
  /// result holds whatever was collected plus an [errorMessage].
  Future<ChannelContentResult> fetchAllChannelContent(
    String youtubeChannelId, {
    void Function(String status)? onProgress,
  }) async {
    final videos = <VideoItem>[];
    final shorts = <VideoItem>[];
    final seen = <String>{};
    String? error;

    Future<void> fetchTab(VideoType type, List<VideoItem> into) async {
      final label = type == VideoType.shorts ? 'Shorts' : 'videos';
      var page = await yt.channels
          .getUploadsFromPage(youtubeChannelId, videoType: type)
          .timeout(const Duration(seconds: 30));
      while (true) {
        for (final video in page) {
          if (seen.add(video.id.value)) {
            into.add(_toVideoItem(video, isShort: type == VideoType.shorts));
          }
        }
        onProgress?.call(
            'Fetched ${videos.length} videos and ${shorts.length} Shorts…');
        developer.log(
            'Channel $label so far: ${into.length} (total ${videos.length + shorts.length})');
        final next =
            await page.nextPage().timeout(const Duration(seconds: 30));
        if (next == null || next.isEmpty) break;
        page = next;
      }
    }

    try {
      onProgress?.call('Fetching all videos…');
      await fetchTab(VideoType.normal, videos);
    } catch (e, stackTrace) {
      developer.log('Fetching channel videos tab failed: $e',
          error: e, stackTrace: stackTrace);
      // Fallback: the uploads playlist (videos + Shorts mixed).
      try {
        onProgress?.call('Fetching uploads…');
        await for (final video in yt.channels.getUploads(youtubeChannelId)) {
          if (!seen.add(video.id.value)) continue;
          final isShort =
              video.duration != null && video.duration!.inSeconds <= 60;
          (isShort ? shorts : videos).add(_toVideoItem(video, isShort: isShort));
          if ((videos.length + shorts.length) % 50 == 0) {
            onProgress?.call(
                'Fetched ${videos.length} videos and ${shorts.length} Shorts…');
          }
        }
      } catch (e2) {
        developer.log('Uploads fallback also failed: $e2');
        error = _networkErrorMessage;
      }
    }

    if (error == null) {
      try {
        onProgress?.call('Fetching all Shorts…');
        await fetchTab(VideoType.shorts, shorts);
      } catch (e, stackTrace) {
        developer.log('Fetching channel Shorts tab failed: $e',
            error: e, stackTrace: stackTrace);
        // A channel with no Shorts tab errors here; only report it when
        // nothing at all was collected.
        if (videos.isEmpty && shorts.isEmpty) {
          error = _networkErrorMessage;
        }
      }
    }

    developer.log(
        'Channel content: ${videos.length} videos, ${shorts.length} Shorts, error: $error');
    return ChannelContentResult(
        videos: videos, shorts: shorts, errorMessage: error);
  }

  Future<ChannelFetchResult> getChannelInfoResult(String channelUrl) async {
    final cleaned = channelUrl.trim();
    final looksLikeChannel = cleaned.startsWith('@') ||
        cleaned.contains('youtube.com/@') ||
        cleaned.contains('youtube.com/channel/') ||
        cleaned.contains('youtube.com/c/') ||
        cleaned.contains('youtube.com/user/') ||
        ChannelId.parseChannelId(cleaned) != null;
    if (!looksLikeChannel) {
      return const ChannelFetchResult.failure(
          'That does not look like a YouTube channel link. '
          'Paste a link like youtube.com/@channel.');
    }

    try {
      developer.log('Fetching channel info for: $channelUrl');
      final channel = await _resolveChannel(channelUrl);
      if (channel == null) {
        developer.log('Could not resolve channel: $channelUrl');
        return const ChannelFetchResult.failure(
            'Could not load that channel. Check the link and your '
            'connection — in mainland China YouTube only works with a '
            'VPN turned on.');
      }

      developer.log('Got channel: ${channel.title}');
      return ChannelFetchResult.success(ChannelItem(
        id: _uuid.v4(),
        youtubeChannelId: channel.id.value,
        name: channel.title,
        avatarUrl: channel.logoUrl,
        subscriberCount: channel.subscribersCount?.toString() ?? '',
      ));
    } catch (e, stackTrace) {
      developer.log('Error fetching channel: $e',
          error: e, stackTrace: stackTrace);
      return const ChannelFetchResult.failure(_networkErrorMessage);
    }
  }

  Future<ChannelItem?> getChannelInfo(String channelUrl) async {
    final result = await getChannelInfoResult(channelUrl);
    return result.channel;
  }

  Future<List<VideoItem>> searchVideos(String query, {int limit = 20}) async {
    try {
      developer.log('Searching YouTube for: "$query"');

      // youtube_explode_dart 3.x: search() returns a VideoSearchList of
      // Video objects directly (older versions returned SearchVideo).
      final searchList = await yt.search.search(query).timeout(
            const Duration(seconds: 20),
          );
      developer.log('Search returned ${searchList.length} results');

      final videos = <VideoItem>[];
      for (final result in searchList) {
        if (videos.length >= limit) break;
        final duration = result.duration;
        final isShort = duration != null && duration.inSeconds <= 60;

        videos.add(VideoItem(
          id: _uuid.v4(),
          youtubeVideoId: result.id.value,
          title: result.title,
          channelName: result.author,
          channelId: result.channelId.value,
          thumbnailUrl: result.thumbnails.highResUrl,
          duration: _formatDuration(duration),
          viewCount: _formatViewCount(result.engagement.viewCount),
          publishedAt: result.uploadDate ?? DateTime.now(),
          isShort: isShort,
        ));
      }

      developer.log('Parsed ${videos.length} video results');

      // If no video results, try to find a channel and get its uploads
      if (videos.isEmpty) {
        developer.log('No video results, trying to find channel...');
        try {
          final channel = await _resolveChannel(query);
          if (channel != null) {
            developer.log('Found channel: ${channel.title}');
            final uploads = yt.channels.getUploads(channel.id);
            await for (final video in uploads) {
              if (videos.length >= limit) break;
              final dur = video.duration;
              final isShort = dur != null && dur.inSeconds <= 60;
              videos.add(VideoItem(
                id: _uuid.v4(),
                youtubeVideoId: video.id.value,
                title: video.title,
                channelName: video.author,
                channelId: video.channelId.value,
                thumbnailUrl: video.thumbnails.highResUrl,
                duration: _formatDuration(dur),
                viewCount: _formatViewCount(video.engagement.viewCount),
                publishedAt: video.uploadDate ?? DateTime.now(),
                isShort: isShort,
              ));
            }
            developer.log('Got ${videos.length} videos from channel');
          }
        } catch (e2) {
          developer.log('Channel lookup also failed: $e2');
        }
      }

      return videos;
    } catch (e, stackTrace) {
      developer.log('Error searching: $e', error: e, stackTrace: stackTrace);

      // Fallback: try to get video directly if query looks like a URL
      if (parseYouTubeVideoId(query) != null) {
        final video = await getVideoInfo(query);
        if (video != null) return [video];
      }

      return [];
    }
  }

  String _formatDuration(Duration? duration) {
    if (duration == null) return '';
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  String _formatViewCount(int count) {
    if (count >= 1000000000) {
      return '${(count / 1000000000).toStringAsFixed(1)}B';
    } else if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    } else if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return count.toString();
  }

  void dispose() {
    _yt?.close();
    _yt = null;
  }
}
