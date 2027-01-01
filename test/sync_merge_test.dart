import 'package:flutter_test/flutter_test.dart';
import 'package:safe_tube/services/sync_service.dart';

Map<String, dynamic> video(String id, {int isShort = 0}) => {
      'id': 'uuid-$id',
      'youtubeVideoId': id,
      'title': 'Video $id',
      'isShort': isShort,
    };

Map<String, dynamic> channel(String id, {int blocked = 0}) => {
      'id': 'uuid-$id',
      'youtubeChannelId': id,
      'name': 'Channel $id',
      'isAllowed': blocked == 1 ? 0 : 1,
      'isBlocked': blocked,
    };

void main() {
  test('merge unions videos and channels from both devices', () {
    final a = LibraryPayload(
      videos: [video('v1'), video('v2', isShort: 1)],
      channels: [channel('c1')],
      deletedVideoIds: const [],
      deletedChannelIds: const [],
    );
    final b = LibraryPayload(
      videos: [video('v2', isShort: 1), video('v3')],
      channels: [channel('c2')],
      deletedVideoIds: const [],
      deletedChannelIds: const [],
    );
    final merged = mergeLibraries(a, b);
    expect(merged.videos.map((v) => v['youtubeVideoId']),
        containsAll(['v1', 'v2', 'v3']));
    expect(merged.videos.length, 3);
    expect(merged.channels.length, 2);
  });

  test('deletions on either device win over presence on the other', () {
    final a = LibraryPayload(
      videos: [video('v1')],
      channels: [channel('c1')],
      deletedVideoIds: const [],
      deletedChannelIds: const [],
    );
    final b = const LibraryPayload(
      videos: [],
      channels: [],
      deletedVideoIds: ['v1'],
      deletedChannelIds: ['c1'],
    );
    final merged = mergeLibraries(a, b);
    expect(merged.videos, isEmpty);
    expect(merged.channels, isEmpty);
    expect(merged.deletedVideoIds, contains('v1'));
  });

  test('a channel blocked on either device stays blocked', () {
    final a = LibraryPayload(
      videos: const [],
      channels: [channel('c1')],
      deletedVideoIds: const [],
      deletedChannelIds: const [],
    );
    final b = LibraryPayload(
      videos: const [],
      channels: [channel('c1', blocked: 1)],
      deletedVideoIds: const [],
      deletedChannelIds: const [],
    );
    final merged = mergeLibraries(a, b);
    expect(merged.channels.single['isBlocked'], 1);
    expect(merged.channels.single['isAllowed'], 0);
  });

  test('payload survives JSON round-trip', () {
    final payload = LibraryPayload(
      videos: [video('v1')],
      channels: [channel('c1')],
      deletedVideoIds: const ['v9'],
      deletedChannelIds: const [],
    );
    final restored = LibraryPayload.fromJson(payload.toJson());
    expect(restored.videos.single['youtubeVideoId'], 'v1');
    expect(restored.deletedVideoIds, ['v9']);
  });
}
