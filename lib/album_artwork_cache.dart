import 'package:flutter/foundation.dart';

/// Reuses identical artwork byte buffers for tracks from the same known album.
class AlbumArtworkCache {
  final Map<String, List<Uint8List>> _artworkByAlbumAndArtist = {};

  Uint8List? reuse({
    required String album,
    required String artist,
    required Uint8List? artwork,
  }) {
    if (artwork == null ||
        album.trim().isEmpty ||
        artist.trim().isEmpty ||
        album == 'Unknown Album' ||
        artist == 'Unknown Artist') {
      return artwork;
    }

    final key = '${artist.trim()}\u0000${album.trim()}';
    final candidates = _artworkByAlbumAndArtist.putIfAbsent(key, () => []);
    for (final candidate in candidates) {
      if (listEquals(candidate, artwork)) return candidate;
    }
    candidates.add(artwork);
    return artwork;
  }
}
