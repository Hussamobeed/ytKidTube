/// App version, injected at build time by CI via
/// `--dart-define=APP_VERSION=<version>` (from the git tag).
/// The default must match `version:` in pubspec.yaml.
const String appVersion =
    String.fromEnvironment('APP_VERSION', defaultValue: '1.2.0');

/// Strips a leading `v`/`V` and any build metadata from a version string,
/// e.g. `v1.2.0+3` -> `1.2.0`.
String normalizeVersion(String raw) {
  var version = raw.trim();
  if (version.startsWith('v') || version.startsWith('V')) {
    version = version.substring(1);
  }
  final plusIndex = version.indexOf('+');
  if (plusIndex >= 0) {
    version = version.substring(0, plusIndex);
  }
  return version.trim();
}

List<int> _versionParts(String version) {
  final clean = normalizeVersion(version).split('-').first;
  return clean.split('.').map((part) {
    final digits = StringBuffer();
    for (var i = 0; i < part.length; i++) {
      final code = part.codeUnitAt(i);
      if (code < 0x30 || code > 0x39) break; // not 0-9
      digits.writeCharCode(code);
    }
    return int.tryParse(digits.toString()) ?? 0;
  }).toList();
}

/// Compares two dotted version strings numerically.
/// Returns a negative value if [a] < [b], 0 if equal, positive if [a] > [b].
int compareVersions(String a, String b) {
  final partsA = _versionParts(a);
  final partsB = _versionParts(b);
  final length = partsA.length > partsB.length ? partsA.length : partsB.length;
  for (var i = 0; i < length; i++) {
    final valueA = i < partsA.length ? partsA[i] : 0;
    final valueB = i < partsB.length ? partsB[i] : 0;
    if (valueA != valueB) return valueA.compareTo(valueB);
  }
  return 0;
}

/// True when [remote] is a strictly newer version than [current].
bool isNewerVersion(String remote, String current) =>
    compareVersions(remote, current) > 0;
