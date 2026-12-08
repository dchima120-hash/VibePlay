import 'dart:async';

/// Orders audio source mutations and identifies the most recent user request.
class PlaybackRequestCoordinator {
  Future<void> _commandTail = Future<void>.value();
  int _generation = 0;

  int get currentGeneration => _generation;

  int beginRequest() => ++_generation;

  int invalidatePendingRequests() => ++_generation;

  bool isCurrentRequest(int generation) => generation == _generation;

  Future<void> runSerialized(Future<void> Function() command) async {
    final previousCommand = _commandTail;
    final commandCompleted = Completer<void>();
    _commandTail = commandCompleted.future;
    await previousCommand;
    try {
      await command();
    } finally {
      commandCompleted.complete();
    }
  }
}
