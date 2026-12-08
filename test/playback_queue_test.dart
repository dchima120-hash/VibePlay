import 'package:flutter_test/flutter_test.dart';
import 'package:vibe_play/playback_queue.dart';

void main() {
  group('PlaybackQueue', () {
    test('adds songs and puts play-next songs before upcoming songs', () {
      final queue = PlaybackQueue()
        ..add('song-a')
        ..add('song-b')
        ..addNext('song-c');

      expect(queue.songIds, ['song-c', 'song-a', 'song-b']);
    });

    test('takes, removes, reorders and clears songs', () {
      final queue = PlaybackQueue()
        ..add('song-a')
        ..add('song-b')
        ..add('song-c');

      expect(queue.takeNext(), 'song-a');
      queue.reorder(1, 0);
      expect(queue.songIds, ['song-c', 'song-b']);
      queue.removeAt(1);
      expect(queue.songIds, ['song-c']);
      queue.clear();
      expect(queue.isEmpty, isTrue);
    });
  });
}
