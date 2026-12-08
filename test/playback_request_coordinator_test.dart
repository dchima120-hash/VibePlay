import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vibe_play/playback_request_coordinator.dart';

void main() {
  group('PlaybackRequestCoordinator', () {
    test('only the newest request remains current', () {
      final requests = PlaybackRequestCoordinator();
      final first = requests.beginRequest();
      final second = requests.beginRequest();

      expect(requests.isCurrentRequest(first), isFalse);
      expect(requests.isCurrentRequest(second), isTrue);

      requests.invalidatePendingRequests();
      expect(requests.isCurrentRequest(second), isFalse);
    });

    test('serializes audio source mutations', () async {
      final requests = PlaybackRequestCoordinator();
      final firstStarted = Completer<void>();
      final releaseFirst = Completer<void>();
      final operations = <String>[];

      final first = requests.runSerialized(() async {
        operations.add('first-start');
        firstStarted.complete();
        await releaseFirst.future;
        operations.add('first-end');
      });
      await firstStarted.future;

      final second = requests.runSerialized(() async {
        operations.add('second');
      });
      expect(operations, ['first-start']);

      releaseFirst.complete();
      await Future.wait([first, second]);
      expect(operations, ['first-start', 'first-end', 'second']);
    });
  });
}
