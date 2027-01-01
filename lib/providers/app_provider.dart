import 'package:flutter/material.dart';
import '../models/video_item.dart';
import '../models/channel_item.dart';
import '../services/database_service.dart';
import '../services/sync_service.dart';
import '../services/youtube_service.dart';

class AppProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.instance;
  final YouTubeService _yt = YouTubeService();

  List<VideoItem> _allVideos = [];
  List<VideoItem> _regularVideos = [];
  List<VideoItem> _shorts = [];
  List<ChannelItem> _allowedChannels = [];
  List<ChannelItem> _blockedChannels = [];
  bool _isLoading = false;
  String? _importStatus;
  String? _lastImportSummary;
  bool _isParentMode = false;
  String? _lastError;
  String _parentPin = '1234';
  String _videoQuality = 'large'; // 480p cap; see player_quality.dart

  List<VideoItem> get allVideos => _allVideos;
  List<VideoItem> get regularVideos => _regularVideos;
  List<VideoItem> get shorts => _shorts;
  List<ChannelItem> get allowedChannels => _allowedChannels;
  List<ChannelItem> get blockedChannels => _blockedChannels;
  bool get isLoading => _isLoading;
  bool get isParentMode => _isParentMode;

  /// Plain-language reason the last add-video/add-channel attempt failed,
  /// or null when it succeeded. Shown in the parent dashboard snackbar.
  String? get lastError => _lastError;

  /// Live status while a channel's whole catalogue is being imported.
  String? get importStatus => _importStatus;

  /// Summary of the last channel import, for the dashboard snackbar.
  String? get lastImportSummary => _lastImportSummary;
  String get parentPin => _parentPin;

  /// Parent-chosen playback quality cap ('medium'/'large'/'hd720'/'default').
  String get videoQuality => _videoQuality;

  Future<void> setVideoQuality(String quality) async {
    _videoQuality = quality;
    await _db.setSetting('video_quality', quality);
    notifyListeners();
  }

  Future<void> init() async {
    final savedPin = await _db.getSetting('parent_pin');
    if (savedPin != null) _parentPin = savedPin;
    final savedQuality = await _db.getSetting('video_quality');
    if (savedQuality != null) _videoQuality = savedQuality;
    await loadAllData();
  }

  Future<void> loadAllData() async {
    _isLoading = true;
    notifyListeners();

    _allVideos = await _db.getApprovedVideos();
    _regularVideos = await _db.getApprovedRegularVideos();
    _shorts = await _db.getApprovedShorts();
    _allowedChannels = await _db.getAllowedChannels();
    _blockedChannels = await _db.getBlockedChannels();

    if (_allowedChannels.length > 4) {
      _allVideos.shuffle();
      _regularVideos.shuffle();
      _shorts.shuffle();
    }

    _isLoading = false;
    notifyListeners();
  }

  bool verifyPin(String pin) {
    return pin == _parentPin;
  }

  Future<void> setParentPin(String newPin) async {
    _parentPin = newPin;
    await _db.setSetting('parent_pin', newPin);
    notifyListeners();
  }

  void enterParentMode() {
    _isParentMode = true;
    notifyListeners();
  }

  void exitParentMode() {
    _isParentMode = false;
    notifyListeners();
  }

  // Video management
  Future<VideoItem?> addVideoByUrl(String url) async {
    _isLoading = true;
    _lastError = null;
    notifyListeners();

    final result = await _yt.getVideoInfoResult(url);
    final video = result.video;
    if (video != null) {
      final isBlocked = await _db.isChannelBlocked(video.channelId);
      if (!isBlocked) {
        await _db.clearDeletions([video.youtubeVideoId], 'video');
        await _db.insertVideo(video);
        await loadAllData();
        return video;
      }
      _lastError = 'This video was not added because its channel '
          '(${video.channelName}) is blocked.';
    } else {
      _lastError = result.errorMessage;
    }

    _isLoading = false;
    notifyListeners();
    return null;
  }

  Future<void> removeVideo(String id) async {
    final video = _allVideos.where((v) => v.id == id).firstOrNull;
    await _db.deleteVideo(id);
    if (video != null) {
      await _db.recordDeletion(video.youtubeVideoId, 'video');
    }
    await loadAllData();
  }

  // Channel management

  /// Adds a channel and imports ALL of its regular videos and Shorts.
  /// Re-adding a channel that is already in the library syncs it: only
  /// videos not already present are inserted, so nothing is duplicated
  /// and videos the parent removed stay removed only until the next
  /// re-add. Any imported video can be removed individually from
  /// Manage Videos.
  Future<ChannelItem?> addChannelByUrl(String url) async {
    _isLoading = true;
    _lastError = null;
    _lastImportSummary = null;
    _importStatus = 'Loading channel…';
    notifyListeners();

    final result = await _yt.getChannelInfoResult(url);
    final channel = result.channel;
    if (channel == null) {
      _lastError = result.errorMessage;
      _importStatus = null;
      _isLoading = false;
      notifyListeners();
      return null;
    }

    if (await _db.isChannelBlocked(channel.youtubeChannelId)) {
      _lastError =
          'This channel (${channel.name}) is blocked. Unblock it in '
          'Manage Channels first.';
      _importStatus = null;
      _isLoading = false;
      notifyListeners();
      return null;
    }

    await _db.clearDeletions([channel.youtubeChannelId], 'channel');
    await _db.insertChannel(channel);

    final content = await _yt.fetchAllChannelContent(
      channel.youtubeChannelId,
      onProgress: (status) {
        _importStatus = status;
        notifyListeners();
      },
    );

    final existing = await _db.getExistingVideoIds();
    final toAdd = <VideoItem>[];
    var skipped = 0;
    for (final video in [...content.videos, ...content.shorts]) {
      if (existing.contains(video.youtubeVideoId)) {
        skipped++;
      } else {
        toAdd.add(video);
      }
    }
    _importStatus = 'Saving ${toAdd.length} videos…';
    notifyListeners();
    await _db.clearDeletions(
        toAdd.map((v) => v.youtubeVideoId), 'video');
    await _db.insertVideosBatch(toAdd);

    final addedVideos = toAdd.where((v) => !v.isShort).length;
    final addedShorts = toAdd.where((v) => v.isShort).length;
    _lastImportSummary = 'Channel added: ${channel.name} — '
        '$addedVideos videos + $addedShorts Shorts'
        '${skipped > 0 ? ' ($skipped already in library)' : ''}';
    if (content.errorMessage != null) {
      _lastImportSummary =
          '$_lastImportSummary. Import stopped early: ${content.errorMessage}';
    }

    _importStatus = null;
    await loadAllData();
    return channel;
  }

  Future<void> blockChannel(ChannelItem channel) async {
    final blocked = ChannelItem(
      id: channel.id,
      youtubeChannelId: channel.youtubeChannelId,
      name: channel.name,
      avatarUrl: channel.avatarUrl,
      subscriberCount: channel.subscriberCount,
      isAllowed: false,
      isBlocked: true,
    );
    await _db.updateChannel(blocked);
    await loadAllData();
  }

  Future<void> unblockChannel(ChannelItem channel) async {
    final unblocked = ChannelItem(
      id: channel.id,
      youtubeChannelId: channel.youtubeChannelId,
      name: channel.name,
      avatarUrl: channel.avatarUrl,
      subscriberCount: channel.subscriberCount,
      isAllowed: true,
      isBlocked: false,
    );
    await _db.updateChannel(unblocked);
    await loadAllData();
  }

  Future<void> removeChannel(String id) async {
    final channel =
        [..._allowedChannels, ..._blockedChannels]
            .where((c) => c.id == id)
            .firstOrNull;
    await _db.deleteChannel(id);
    if (channel != null) {
      await _db.recordDeletion(channel.youtubeChannelId, 'channel');
    }
    await loadAllData();
  }

  // LAN sync with the parent's other devices (same Wi-Fi)

  Future<LibraryPayload> exportLibrary() async {
    final videos = await _db.getAllVideos();
    final channels = await _db.getAllChannels();
    return LibraryPayload(
      videos: videos.map((v) => v.toMap()).toList(),
      channels: channels.map((c) => c.toMap()).toList(),
      deletedVideoIds: (await _db.getDeletedIds('video')).toList(),
      deletedChannelIds: (await _db.getDeletedIds('channel')).toList(),
    );
  }

  /// Applies a merged library: inserts everything in it, deletes
  /// tombstoned items, and remembers the tombstones. Returns a summary.
  Future<String> importLibrary(LibraryPayload merged) async {
    final beforeVideos = (await _db.getExistingVideoIds()).length;
    final beforeChannels = (await _db.getAllChannels()).length;

    for (final id in merged.deletedVideoIds) {
      await _db.recordDeletion(id, 'video');
      await _db.deleteVideoByYoutubeId(id);
    }
    for (final id in merged.deletedChannelIds) {
      await _db.recordDeletion(id, 'channel');
      await _db.deleteChannelByYoutubeId(id);
    }
    await _db.insertVideosBatch(
        merged.videos.map(VideoItem.fromMap).toList());
    for (final channel in merged.channels.map(ChannelItem.fromMap)) {
      await _db.insertChannel(channel);
    }
    await loadAllData();

    final videos = merged.videos.length;
    final shorts =
        merged.videos.where((v) => v['isShort'] == 1).length;
    final addedVideos = videos - beforeVideos;
    final addedChannels = merged.channels.length - beforeChannels;
    final parts = <String>[
      '$videos videos/shorts total ($shorts Shorts)',
      '${merged.channels.length} channels',
      if (addedVideos > 0) '+$addedVideos new here',
      if (addedChannels > 0) '+$addedChannels channels new here',
    ];
    return parts.join(', ');
  }

  // Search (for parent mode - search YouTube to add content)
  Future<List<VideoItem>> searchYouTube(String query) async {
    return await _yt.searchVideos(query);
  }

  Future<void> approveVideo(VideoItem video) async {
    await _db.insertVideo(video);
    await loadAllData();
  }

  @override
  void dispose() {
    _yt.dispose();
    super.dispose();
  }
}
