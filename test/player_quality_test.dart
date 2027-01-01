import 'package:flutter_test/flutter_test.dart';
import 'package:safe_tube/utils/player_quality.dart';

void main() {
  test('quality above cap is detected', () {
    expect(qualityExceedsCap('hd1080', 'large'), isTrue);
    expect(qualityExceedsCap('hd720', 'medium'), isTrue);
    expect(qualityExceedsCap('large', 'large'), isFalse);
    expect(qualityExceedsCap('medium', 'large'), isFalse);
  });

  test('auto cap never limits', () {
    expect(qualityExceedsCap('highres', 'default'), isFalse);
    expect(qualityExceedsCap(null, 'large'), isFalse);
  });
}
