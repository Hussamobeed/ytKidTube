import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math';

/// LAN sync between the parent's own devices on the same Wi-Fi.
///
/// One device shares: it opens a small HTTP server (port [syncPort]) and
/// answers UDP discovery broadcasts, showing a 6-digit code. Another
/// device discovers it (or the parent types its IP), enters the code,
/// downloads the library, merges it with its own, and uploads the merged
/// library back — so both devices end up identical, including removals
/// (tombstones). Nothing leaves the local network and no account is
/// needed. Sharing only runs while the sync screen keeps it on.
const int syncPort = 8765;
const int discoveryPort = 8766;
const String _discoveryHello = 'KIDTUBE_SYNC_HELLO_V1';

class SyncDevice {
  final String name;
  final String ip;
  final int port;

  const SyncDevice({required this.name, required this.ip, required this.port});

  @override
  bool operator ==(Object other) =>
      other is SyncDevice && other.ip == ip && other.port == port;

  @override
  int get hashCode => Object.hash(ip, port);
}

/// The library payload exchanged between devices.
class LibraryPayload {
  final List<Map<String, dynamic>> videos;
  final List<Map<String, dynamic>> channels;
  final List<String> deletedVideoIds;
  final List<String> deletedChannelIds;

  const LibraryPayload({
    required this.videos,
    required this.channels,
    required this.deletedVideoIds,
    required this.deletedChannelIds,
  });

  Map<String, dynamic> toJson() => {
        'app': 'kidtube',
        'version': 1,
        'videos': videos,
        'channels': channels,
        'deletedVideoIds': deletedVideoIds,
        'deletedChannelIds': deletedChannelIds,
      };

  factory LibraryPayload.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> maps(String key) =>
        (json[key] as List? ?? const [])
            .whereType<Map>()
            .map((m) => m.cast<String, dynamic>())
            .toList();
    List<String> strings(String key) =>
        (json[key] as List? ?? const []).whereType<String>().toList();
    return LibraryPayload(
      videos: maps('videos'),
      channels: maps('channels'),
      deletedVideoIds: strings('deletedVideoIds'),
      deletedChannelIds: strings('deletedChannelIds'),
    );
  }
}

/// Merges two libraries into one: union of videos/channels by YouTube
/// ID, minus anything either device deleted. A channel blocked on
/// either device stays blocked (safer for kids). Pure and testable.
LibraryPayload mergeLibraries(LibraryPayload a, LibraryPayload b) {
  final deletedVideos = {...a.deletedVideoIds, ...b.deletedVideoIds};
  final deletedChannels = {...a.deletedChannelIds, ...b.deletedChannelIds};

  final videosById = <String, Map<String, dynamic>>{};
  for (final video in [...a.videos, ...b.videos]) {
    final id = video['youtubeVideoId'] as String?;
    if (id == null || deletedVideos.contains(id)) continue;
    videosById[id] = video;
  }

  final channelsById = <String, Map<String, dynamic>>{};
  for (final channel in [...a.channels, ...b.channels]) {
    final id = channel['youtubeChannelId'] as String?;
    if (id == null || deletedChannels.contains(id)) continue;
    final existing = channelsById[id];
    if (existing == null) {
      channelsById[id] = Map.of(channel);
    } else if (channel['isBlocked'] == 1) {
      existing['isBlocked'] = 1;
      existing['isAllowed'] = 0;
    }
  }

  return LibraryPayload(
    videos: videosById.values.toList(),
    channels: channelsById.values.toList(),
    deletedVideoIds: deletedVideos.toList(),
    deletedChannelIds: deletedChannels.toList(),
  );
}

String generateSyncCode() =>
    (100000 + Random.secure().nextInt(900000)).toString();

/// This device's Wi-Fi IPv4 address, for display/manual entry.
Future<String?> localIpAddress() async {
  try {
    final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4, includeLoopback: false);
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!address.isLoopback) return address.address;
      }
    }
  } catch (e) {
    developer.log('localIpAddress failed: $e');
  }
  return null;
}

/// Sharing side: HTTP server + discovery responder.
class SyncServer {
  HttpServer? _server;
  RawDatagramSocket? _discovery;
  final String code;
  final String deviceName;

  /// Supplies this device's current library.
  final Future<LibraryPayload> Function() exportLibrary;

  /// Applies a merged library received back from the other device.
  /// Returns a short summary for display.
  final Future<String> Function(LibraryPayload merged) importLibrary;

  /// Called with a human-readable status after each sync.
  final void Function(String status)? onStatus;

  SyncServer({
    required this.code,
    required this.deviceName,
    required this.exportLibrary,
    required this.importLibrary,
    this.onStatus,
  });

  bool get isRunning => _server != null;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.anyIPv4, syncPort);
    _server!.listen(_handleRequest);
    try {
      _discovery =
          await RawDatagramSocket.bind(InternetAddress.anyIPv4, discoveryPort);
      _discovery!.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = _discovery!.receive();
        if (datagram == null) return;
        final message = utf8.decode(datagram.data, allowMalformed: true);
        if (message.trim() == _discoveryHello) {
          final reply = utf8.encode(jsonEncode(
              {'app': 'kidtube', 'name': deviceName, 'port': syncPort}));
          _discovery!.send(reply, datagram.address, datagram.port);
        }
      });
    } catch (e) {
      // Discovery is a convenience; manual IP entry still works.
      developer.log('Discovery responder failed: $e');
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _discovery?.close();
    _discovery = null;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (request.uri.queryParameters['code'] != code) {
        request.response.statusCode = HttpStatus.forbidden;
        request.response.write('Wrong code');
        await request.response.close();
        return;
      }
      if (request.method == 'GET' && request.uri.path == '/library') {
        final payload = await exportLibrary();
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(payload.toJson()));
        await request.response.close();
        onStatus?.call('Another device downloaded this library…');
      } else if (request.method == 'POST' && request.uri.path == '/library') {
        final body = await utf8.decoder.bind(request).join();
        final merged = LibraryPayload.fromJson(
            jsonDecode(body) as Map<String, dynamic>);
        final summary = await importLibrary(merged);
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'ok': true, 'summary': summary}));
        await request.response.close();
        onStatus?.call('Synced ✓ $summary');
      } else {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      }
    } catch (e, stackTrace) {
      developer.log('Sync server request failed: $e',
          error: e, stackTrace: stackTrace);
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }
}

/// Finds sharing devices on this Wi-Fi via UDP broadcast.
Future<List<SyncDevice>> discoverDevices(
    {Duration timeout = const Duration(seconds: 3)}) async {
  final found = <SyncDevice>{};
  RawDatagramSocket? socket;
  try {
    socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    final sub = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket!.receive();
      if (datagram == null) return;
      try {
        final json = jsonDecode(utf8.decode(datagram.data))
            as Map<String, dynamic>;
        if (json['app'] == 'kidtube') {
          found.add(SyncDevice(
            name: json['name'] as String? ?? 'KidTube device',
            ip: datagram.address.address,
            port: json['port'] as int? ?? syncPort,
          ));
        }
      } catch (_) {}
    });
    final hello = utf8.encode(_discoveryHello);
    // Broadcast a few times; UDP is lossy.
    for (var i = 0; i < 3; i++) {
      socket.send(hello, InternetAddress('255.255.255.255'), discoveryPort);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    await Future<void>.delayed(timeout);
    await sub.cancel();
  } catch (e) {
    developer.log('Discovery failed: $e');
  } finally {
    socket?.close();
  }
  return found.toList();
}

class SyncException implements Exception {
  final String message;
  const SyncException(this.message);
  @override
  String toString() => message;
}

/// Client side: download → merge locally → upload merged back.
/// [importLibrary] applies the merged payload on this device and
/// returns a display summary.
Future<String> syncWithDevice({
  required String ip,
  required int port,
  required String code,
  required Future<LibraryPayload> Function() exportLibrary,
  required Future<String> Function(LibraryPayload merged) importLibrary,
}) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);
  try {
    final base = 'http://$ip:$port/library?code=$code';

    final getRequest = await client.getUrl(Uri.parse(base));
    final getResponse = await getRequest.close();
    final getBody = await utf8.decoder.bind(getResponse).join();
    if (getResponse.statusCode == HttpStatus.forbidden) {
      throw const SyncException('Wrong code. Check the 6-digit code on '
          'the other device and try again.');
    }
    if (getResponse.statusCode != HttpStatus.ok) {
      throw SyncException(
          'The other device answered with an error (${getResponse.statusCode}).');
    }
    final remote = LibraryPayload.fromJson(
        jsonDecode(getBody) as Map<String, dynamic>);

    final local = await exportLibrary();
    final merged = mergeLibraries(local, remote);
    final summary = await importLibrary(merged);

    final postRequest = await client.postUrl(Uri.parse(base));
    postRequest.headers.contentType = ContentType.json;
    postRequest.write(jsonEncode(merged.toJson()));
    final postResponse = await postRequest.close();
    await utf8.decoder.bind(postResponse).join();
    if (postResponse.statusCode != HttpStatus.ok) {
      throw const SyncException(
          'Downloaded and merged here, but sending back to the other '
          'device failed. Try syncing again.');
    }
    return summary;
  } on SocketException {
    throw const SyncException('Could not reach that device. Make sure '
        'both devices are on the same Wi-Fi and sharing is turned on '
        'there.');
  } on TimeoutException {
    throw const SyncException(
        'The other device did not answer in time. Check the Wi-Fi and '
        'try again.');
  } finally {
    client.close(force: true);
  }
}
