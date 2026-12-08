import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vibe_play/album_artwork_cache.dart';

void main() {
  test('reuses identical artwork for the same album and artist', () {
    final cache = AlbumArtworkCache();
    final first = Uint8List.fromList([1, 2, 3]);
    final duplicate = Uint8List.fromList([1, 2, 3]);

    final stored = cache.reuse(
      album: 'Album A',
      artist: 'Artist A',
      artwork: first,
    );
    final reused = cache.reuse(
      album: 'Album A',
      artist: 'Artist A',
      artwork: duplicate,
    );

    expect(identical(stored, first), isTrue);
    expect(identical(reused, first), isTrue);
  });

  test('keeps different artwork and unknown albums separate', () {
    final cache = AlbumArtworkCache();
    final first = Uint8List.fromList([1, 2, 3]);
    final different = Uint8List.fromList([3, 2, 1]);

    final stored = cache.reuse(
      album: 'Album A',
      artist: 'Artist A',
      artwork: first,
    );
    final distinct = cache.reuse(
      album: 'Album A',
      artist: 'Artist A',
      artwork: different,
    );
    final unknown = cache.reuse(
      album: 'Unknown Album',
      artist: 'Unknown Artist',
      artwork: different,
    );

    expect(identical(stored, first), isTrue);
    expect(identical(distinct, different), isTrue);
    expect(identical(unknown, different), isTrue);
  });
}
