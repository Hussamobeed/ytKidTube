import 'package:flutter_test/flutter_test.dart';
import 'package:safe_tube/utils/youtube_url_parser.dart';

void main() {
  group('parseYouTubeVideoId', () {
    const id = 'dQw4w9WgXcQ';

    test('watch URL', () {
      final result = parseYouTubeVideoId('https://www.youtube.com/watch?v=$id');
      expect(result?.id, id);
      expect(result?.isShortUrl, isFalse);
    });

    test('watch URL with extra params before and after v', () {
      final result = parseYouTubeVideoId(
          'https://www.youtube.com/watch?si=abc123&v=$id&t=42s&feature=share');
      expect(result?.id, id);
      expect(result?.isShortUrl, isFalse);
    });

    test('youtu.be short link with share param', () {
      final result = parseYouTubeVideoId('https://youtu.be/$id?si=xyz789');
      expect(result?.id, id);
      expect(result?.isShortUrl, isFalse);
    });

    test('shorts URL', () {
      final result = parseYouTubeVideoId('https://www.youtube.com/shorts/$id');
      expect(result?.id, id);
      expect(result?.isShortUrl, isTrue);
    });

    test('shorts URL with share query (the original bug)', () {
      final result =
          parseYouTubeVideoId('https://www.youtube.com/shorts/$id?si=abc123');
      expect(result?.id, id);
      expect(result?.isShortUrl, isTrue);
    });

    test('shorts URL with feature param and trailing slash', () {
      final result = parseYouTubeVideoId(
          'https://www.youtube.com/shorts/$id/?feature=share');
      expect(result?.id, id);
      expect(result?.isShortUrl, isTrue);
    });

    test('live URL', () {
      final result =
          parseYouTubeVideoId('https://www.youtube.com/live/$id?si=abc');
      expect(result?.id, id);
      expect(result?.isShortUrl, isFalse);
    });

    test('embed URL', () {
      final result = parseYouTubeVideoId(
          'https://www.youtube-nocookie.com/embed/$id?rel=0');
      expect(result?.id, id);
      expect(result?.isShortUrl, isFalse);
    });

    test('/v/ URL', () {
      final result = parseYouTubeVideoId('https://www.youtube.com/v/$id');
      expect(result?.id, id);
      expect(result?.isShortUrl, isFalse);
    });

    test('mobile and music subdomains', () {
      expect(parseYouTubeVideoId('https://m.youtube.com/watch?v=$id')?.id, id);
      expect(
          parseYouTubeVideoId('https://music.youtube.com/watch?v=$id')?.id, id);
      expect(
          parseYouTubeVideoId('https://m.youtube.com/shorts/$id?si=x')?.id, id);
    });

    test('missing scheme', () {
      expect(parseYouTubeVideoId('www.youtube.com/watch?v=$id')?.id, id);
      expect(parseYouTubeVideoId('youtube.com/shorts/$id?si=x')?.isShortUrl,
          isTrue);
      expect(parseYouTubeVideoId('youtu.be/$id')?.id, id);
    });

    test('shared text containing a link', () {
      final result = parseYouTubeVideoId(
          'Look at this video! https://youtu.be/$id?si=share123 so funny');
      expect(result?.id, id);
    });

    test('shared text containing a shorts link', () {
      final result = parseYouTubeVideoId(
          'Check this out https://www.youtube.com/shorts/$id?si=abc please');
      expect(result?.id, id);
      expect(result?.isShortUrl, isTrue);
    });

    test('bare video ID', () {
      final result = parseYouTubeVideoId('  $id  ');
      expect(result?.id, id);
      expect(result?.isShortUrl, isFalse);
    });

    test('ID with dash and underscore', () {
      const specialId = 'a-b_c123456';
      expect(
          parseYouTubeVideoId('https://www.youtube.com/shorts/$specialId?si=x')
              ?.id,
          specialId);
      expect(parseYouTubeVideoId(specialId)?.id, specialId);
    });

    test('rejects empty and non-YouTube input', () {
      expect(parseYouTubeVideoId(''), isNull);
      expect(parseYouTubeVideoId('   '), isNull);
      expect(parseYouTubeVideoId('hello world'), isNull);
      expect(parseYouTubeVideoId('https://example.com/watch?v=$id'), isNull);
      expect(parseYouTubeVideoId('https://vimeo.com/123456789'), isNull);
    });

    test('rejects channel and playlist links', () {
      expect(
          parseYouTubeVideoId('https://www.youtube.com/@SomeChannel'), isNull);
      expect(
          parseYouTubeVideoId(
              'https://www.youtube.com/channel/UC1234567890abcdefghijkl'),
          isNull);
      expect(
          parseYouTubeVideoId(
              'https://www.youtube.com/playlist?list=PL1234567890'),
          isNull);
    });

    test('rejects malformed IDs', () {
      expect(
          parseYouTubeVideoId('https://www.youtube.com/watch?v=short'), isNull);
      expect(parseYouTubeVideoId('https://www.youtube.com/shorts/'), isNull);
      expect(
          parseYouTubeVideoId(
              'https://www.youtube.com/shorts/toolongvideoid123?si=x'),
          isNull);
      expect(parseYouTubeVideoId('not-a-valid-id!'), isNull);
    });
  });
}
