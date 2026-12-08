import 'package:flutter_test/flutter_test.dart';
import 'package:vibe_play/subtitle_parser.dart';

void main() {
  test('parses SRT cues, comma milliseconds, and multi-line text', () {
    final cues = parseSubtitleText('''
1
00:00:01,250 --> 00:00:03,500
Hello <i>there</i>
Second line
''');

    expect(cues, hasLength(1));
    expect(cues.single.start, const Duration(milliseconds: 1250));
    expect(cues.single.end, const Duration(milliseconds: 3500));
    expect(cues.single.text, 'Hello there\nSecond line');
  });

  test('parses WebVTT cues with settings and hour-less timestamps', () {
    final cues = parseSubtitleText('''
WEBVTT

00:02.100 --> 00:04.900 align:start
Offline caption
''');

    expect(cues, hasLength(1));
    expect(cues.single.start, const Duration(seconds: 2, milliseconds: 100));
    expect(cues.single.end, const Duration(seconds: 4, milliseconds: 900));
    expect(cues.single.text, 'Offline caption');
  });

  test('rejects subtitle text without valid cues', () {
    expect(
      () => parseSubtitleText('not a subtitle file'),
      throwsFormatException,
    );
  });
}
