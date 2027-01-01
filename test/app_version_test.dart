import 'package:flutter_test/flutter_test.dart';
import 'package:safe_tube/utils/app_version.dart';

void main() {
  group('normalizeVersion', () {
    test('strips leading v and build metadata', () {
      expect(normalizeVersion('v1.2.0'), '1.2.0');
      expect(normalizeVersion('V1.2.0+5'), '1.2.0');
      expect(normalizeVersion(' 1.1.0 '), '1.1.0');
    });
  });

  group('compareVersions / isNewerVersion', () {
    test('newer patch, minor and major', () {
      expect(isNewerVersion('1.1.1', '1.1.0'), isTrue);
      expect(isNewerVersion('1.2.0', '1.1.9'), isTrue);
      expect(isNewerVersion('2.0.0', '1.9.9'), isTrue);
      expect(isNewerVersion('v1.10.0', '1.9.0'), isTrue);
    });

    test('equal or older is not newer', () {
      expect(isNewerVersion('1.1.0', '1.1.0'), isFalse);
      expect(isNewerVersion('v1.1.0', '1.1.0'), isFalse);
      expect(isNewerVersion('1.0.9', '1.1.0'), isFalse);
      expect(compareVersions('1.1', '1.1.0'), 0);
    });
  });
}
