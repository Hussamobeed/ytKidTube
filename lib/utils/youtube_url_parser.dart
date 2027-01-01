// Pure-Dart parsing of YouTube video / Shorts links.
//
// This intentionally does not rely on youtube_explode_dart's
// `VideoId.parseVideoId`, whose Shorts pattern requires the video ID to be
// at the very end of the string, so real shared links such as
// `https://www.youtube.com/shorts/VIDEO_ID?si=...` fail to parse.

/// A successfully parsed YouTube video reference.
class ParsedYouTubeVideo {
  /// The 11-character YouTube video ID.
  final String id;

  /// True when the link itself was a `/shorts/` URL.
  final bool isShortUrl;

  const ParsedYouTubeVideo({required this.id, required this.isShortUrl});

  @override
  String toString() => 'ParsedYouTubeVideo(id: $id, isShortUrl: $isShortUrl)';
}

final RegExp _videoIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

/// Finds a YouTube URL inside arbitrary shared text, e.g.
/// `Look at this! https://youtu.be/VIDEO_ID?si=xyz so cute`.
final RegExp _urlInTextPattern = RegExp(
  r'(?:https?://)?(?:www\.|m\.|music\.)?(?:youtube\.com|youtube-nocookie\.com|youtu\.be)/[^\s]+',
  caseSensitive: false,
);

bool _isValidVideoId(String? value) =>
    value != null && _videoIdPattern.hasMatch(value);

/// Parses [input] into a video ID, or returns null when the input does not
/// contain a recognisable YouTube video/Shorts link or bare video ID.
///
/// Handles:
/// - `https://www.youtube.com/watch?v=ID` (extra query params anywhere)
/// - `https://youtu.be/ID?si=...`
/// - `https://www.youtube.com/shorts/ID?si=...` (isShortUrl = true)
/// - `https://www.youtube.com/live/ID`, `/embed/ID`, `/v/ID`
/// - `m.` / `music.` / `www.` subdomains, missing scheme
/// - shared text containing a link
/// - a bare 11-character video ID
ParsedYouTubeVideo? parseYouTubeVideoId(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return null;

  // Bare video ID.
  if (_isValidVideoId(trimmed)) {
    return ParsedYouTubeVideo(id: trimmed, isShortUrl: false);
  }

  final match = _urlInTextPattern.firstMatch(trimmed);
  if (match == null) return null;

  // Strip trailing punctuation that commonly sticks to shared links.
  var urlText = match.group(0)!;
  urlText = urlText.replaceAll(RegExp(r'[)\]}>,.;!?"' "'" r']+$'), '');
  if (!urlText.toLowerCase().startsWith('http')) {
    urlText = 'https://$urlText';
  }

  final uri = Uri.tryParse(urlText);
  if (uri == null) return null;

  final host = uri.host.toLowerCase();
  final segments =
      uri.pathSegments.where((segment) => segment.isNotEmpty).toList();

  // youtu.be/ID
  if (host == 'youtu.be' || host.endsWith('.youtu.be')) {
    if (segments.isNotEmpty && _isValidVideoId(segments.first)) {
      return ParsedYouTubeVideo(id: segments.first, isShortUrl: false);
    }
    return null;
  }

  final isYouTubeHost = host == 'youtube.com' ||
      host.endsWith('.youtube.com') ||
      host == 'youtube-nocookie.com' ||
      host.endsWith('.youtube-nocookie.com');
  if (!isYouTubeHost || segments.isEmpty) return null;

  switch (segments.first.toLowerCase()) {
    case 'watch':
      final id = uri.queryParameters['v'];
      if (_isValidVideoId(id)) {
        return ParsedYouTubeVideo(id: id!, isShortUrl: false);
      }
      return null;
    case 'shorts':
      if (segments.length >= 2 && _isValidVideoId(segments[1])) {
        return ParsedYouTubeVideo(id: segments[1], isShortUrl: true);
      }
      return null;
    case 'live':
    case 'embed':
    case 'v':
      if (segments.length >= 2 && _isValidVideoId(segments[1])) {
        return ParsedYouTubeVideo(id: segments[1], isShortUrl: false);
      }
      return null;
    default:
      return null;
  }
}
