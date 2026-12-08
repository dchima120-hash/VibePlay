/// Stores upcoming songs by their stable media IDs.
class PlaybackQueue {
  final List<String> _songIds = [];

  List<String> get songIds => List.unmodifiable(_songIds);

  bool get isEmpty => _songIds.isEmpty;

  int get length => _songIds.length;

  void add(String songId) => _songIds.add(songId);

  void addNext(String songId) => _songIds.insert(0, songId);

  String? takeNext() => _songIds.isEmpty ? null : _songIds.removeAt(0);

  void removeAt(int index) => _songIds.removeAt(index);

  void reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    final songId = _songIds.removeAt(oldIndex);
    _songIds.insert(newIndex, songId);
  }

  void clear() => _songIds.clear();
}
