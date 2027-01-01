import 'package:youtube_player_flutter/youtube_player_flutter.dart';

/// Playback quality cap, chosen by the parent in the dashboard.
///
/// YouTube's embedded player picks quality by player size and its own
/// bandwidth estimate; on a slow/VPN connection it often picks too high,
/// so the picture crawls and stutters while audio stays fine. Capping
/// the quality (default 480p) keeps motion smooth. 'default' = Auto.
const Map<String, String> qualityOptions = {
  'medium': '360p (smoothest)',
  'large': '480p (recommended)',
  'hd720': '720p',
  'default': 'Auto (YouTube decides)',
};

const Map<String, int> _qualityRank = {
  'tiny': 0,
  'small': 1,
  'medium': 2,
  'large': 3,
  'hd720': 4,
  'hd1080': 5,
  'hd1440': 6,
  'hd2160': 7,
  'highres': 8,
};

/// True when [current] quality is above the parent's [cap].
bool qualityExceedsCap(String? current, String cap) {
  if (cap == 'default' || current == null) return false;
  final currentRank = _qualityRank[current];
  final capRank = _qualityRank[cap];
  if (currentRank == null || capRank == null) return false;
  return currentRank > capRank;
}

/// Asks the embedded player to use at most [cap] quality.
void applyQualityCap(YoutubePlayerController controller, String cap) {
  if (cap == 'default') return;
  controller.value.webViewController?.evaluateJavascript(
    source: "if (typeof player !== 'undefined' && player.setPlaybackQuality) "
        "{ player.setPlaybackQuality('$cap'); }",
  );
}
