import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:local_audio_scan/local_audio_scan.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibe_play/playback_queue.dart';
import 'package:vibe_play/equalizer_screen.dart';
import 'package:vibe_play/playback_request_coordinator.dart';
import 'package:vibe_play/album_artwork_cache.dart';
import 'package:vibe_play/video_library.dart';
import 'package:vibe_play/video_player_screen.dart';
import 'dart:async';
import 'dart:convert';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VibePlayApp());
}

class VibePlayApp extends StatefulWidget {
  const VibePlayApp({super.key});

  @override
  State<VibePlayApp> createState() => _VibePlayAppState();
}

class _VibePlayAppState extends State<VibePlayApp> {
  int selectedTheme = 0;
  bool isDarkMode = true;
  bool _preferencesLoaded = false;
  bool _themeChangedBeforePreferencesLoaded = false;
  bool _darkModeChangedBeforePreferencesLoaded = false;
  Future<void> _preferenceSaveTail = Future<void>.value();

  final List<Color> themeColors = [
    const Color(0xFF9B6DFF),
    const Color(0xFF16B89A),
    const Color(0xFFFF923E),
    const Color(0xFF398CFF),
  ];

  final List<String> themeNames = [
    'Purple Galaxy',
    'Emerald',
    'Sunset',
    'Ocean Blue',
  ];

  @override
  void initState() {
    super.initState();
    loadPreferences();
  }

  Future<void> loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;

      final savedTheme = prefs.getInt('selectedTheme') ?? 0;
      setState(() {
        if (!_themeChangedBeforePreferencesLoaded) {
          selectedTheme = savedTheme >= 0 && savedTheme < themeColors.length
              ? savedTheme
              : 0;
        }
        if (!_darkModeChangedBeforePreferencesLoaded) {
          isDarkMode = prefs.getBool('isDarkMode') ?? true;
        }
        _preferencesLoaded = true;
      });
    } catch (error, stackTrace) {
      // Keep the existing defaults if preferences are unavailable. The home
      // screen is already visible, so startup does not depend on this read.
      debugPrint('VibePlay preferences could not be loaded: $error');
      debugPrintStack(stackTrace: stackTrace);
      _preferencesLoaded = true;
    }
  }

  Future<void> savePreferences() {
    final themeToSave = selectedTheme;
    final darkModeToSave = isDarkMode;
    final save = _preferenceSaveTail.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('selectedTheme', themeToSave);
        await prefs.setBool('isDarkMode', darkModeToSave);
      } catch (error, stackTrace) {
        debugPrint('VibePlay preferences could not be saved: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    });
    _preferenceSaveTail = save;
    return save;
  }

  void changeTheme(int index) {
    if (!_preferencesLoaded) _themeChangedBeforePreferencesLoaded = true;
    setState(() => selectedTheme = index);
    unawaited(savePreferences());
  }

  void toggleDarkMode(bool value) {
    if (!_preferencesLoaded) _darkModeChangedBeforePreferencesLoaded = true;
    setState(() => isDarkMode = value);
    unawaited(savePreferences());
  }

  @override
  Widget build(BuildContext context) {
    final accent = themeColors[selectedTheme];

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'VibePlay',
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF111018),
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
          surface: const Color(0xFF191722),
        ),
      ),
      home: VibePlayHome(
        accent: accent,
        themeNames: themeNames,
        selectedTheme: selectedTheme,
        isDarkMode: isDarkMode,
        onThemeChanged: changeTheme,
        onDarkModeChanged: toggleDarkMode,
      ),
    );
  }
}

class Song {
  final String title;
  final String artist;
  final String album;
  final String duration;
  final List<Color> colors;
  final String? filePath;
  final String? mediaId;
  final Uint8List? artwork;

  const Song({
    required this.title,
    required this.artist,
    required this.duration,
    required this.colors,
    this.album = 'Unknown Album',
    this.filePath,
    this.mediaId,
    this.artwork,
  });
}

class MusicPlaylist {
  final String id;
  final String name;
  final List<String> songIds;

  const MusicPlaylist({
    required this.id,
    required this.name,
    required this.songIds,
  });

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'songIds': songIds};

  factory MusicPlaylist.fromJson(Map<String, dynamic> json) {
    return MusicPlaylist(
      id: json['id'] as String,
      name: json['name'] as String,
      songIds: (json['songIds'] as List<dynamic>).cast<String>(),
    );
  }
}

enum MusicCategory { songs, albums, artists, playlists }

const List<Song> demoSongs = [
  Song(
    title: 'Midnight Dreams',
    artist: 'Sample Artist',
    duration: '3:42',
    colors: [Color(0xFF6A35B5), Color(0xFF25134C)],
  ),
  Song(
    title: 'Golden Memories',
    artist: 'Sample Artist',
    duration: '4:15',
    colors: [Color(0xFFE68A35), Color(0xFF783A20)],
  ),
  Song(
    title: 'Beautiful Moments',
    artist: 'Sample Artist',
    duration: '3:28',
    colors: [Color(0xFF168C91), Color(0xFF123D59)],
  ),
  Song(
    title: 'Lost in Music',
    artist: 'Sample Artist',
    duration: '5:02',
    colors: [Color(0xFFB34880), Color(0xFF51234D)],
  ),
];

class VibePlayHome extends StatefulWidget {
  final Color accent;
  final List<String> themeNames;
  final int selectedTheme;
  final bool isDarkMode;
  final ValueChanged<int> onThemeChanged;
  final ValueChanged<bool> onDarkModeChanged;

  const VibePlayHome({
    super.key,
    required this.accent,
    required this.themeNames,
    required this.selectedTheme,
    required this.isDarkMode,
    required this.onThemeChanged,
    required this.onDarkModeChanged,
  });

  @override
  State<VibePlayHome> createState() => _VibePlayHomeState();
}

class _VibePlayHomeState extends State<VibePlayHome> {
  static const String _playlistsPreferenceKey = 'vibePlayPlaylists';
  Future<void> _playlistSaveTail = Future<void>.value();

  final TextEditingController _playlistNameController = TextEditingController();
  final AndroidEqualizer _equalizer = AndroidEqualizer();
  bool _equalizerSettingsRestored = false;
  late final AudioPlayer _audioPlayer = AudioPlayer(
    audioPipeline: AudioPipeline(androidAudioEffects: [_equalizer]),
  );

  late final StreamSubscription<ProcessingState> _playerStateSubscription;
  late final StreamSubscription<bool> _playingSubscription;
  late final StreamSubscription<SequenceState> _sequenceStateSubscription;
  final PlaybackRequestCoordinator _playbackRequests =
      PlaybackRequestCoordinator();
  bool _handlingPlaybackCompletion = false;

  @override
  void initState() {
    super.initState();
    _loadPlaylists();

    _playerStateSubscription = _audioPlayer.processingStateStream.listen((
      state,
    ) {
      if (state == ProcessingState.completed) {
        unawaited(_handlePlaybackCompletion());
      }
    });
    _playingSubscription = _audioPlayer.playingStream.listen((playing) {
      if (mounted && isPlaying != playing) {
        setState(() => isPlaying = playing);
      }
    });
    _sequenceStateSubscription = _audioPlayer.sequenceStateStream.listen((
      sequenceState,
    ) {
      final songId = sequenceState.currentSource?.tag?.toString();
      if (songId == null) return;
      final index = songs.indexWhere((song) => song.mediaId == songId);
      if (index >= 0 && mounted && currentSongIndex != index) {
        setState(() => currentSongIndex = index);
      }
    });
  }

  Future<void> _handlePlaybackCompletion() async {
    if (_handlingPlaybackCompletion || !mounted) return;
    _handlingPlaybackCompletion = true;
    try {
      if (repeatMode == 2) {
        final requestGeneration = _playbackRequests.currentGeneration;
        await _playbackRequests.runSerialized(() async {
          if (!_playbackRequests.isCurrentRequest(requestGeneration)) return;
          await _audioPlayer.seek(Duration.zero);
          await _audioPlayer.play();
        });
      } else {
        await nextSong();
      }
    } catch (error, stackTrace) {
      debugPrint('VibePlay could not continue playback: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _handlingPlaybackCompletion = false;
    }
  }

  void _recordStartedSong(
    int index,
    Song song, {
    required bool addToShuffleHistory,
    required bool addToPlaybackHistory,
    int? playbackHistoryPosition,
  }) {
    if (!mounted) return;
    setState(() {
      currentSongIndex = index;

      if (addToShuffleHistory && isShuffleEnabled) {
        if (_shuffleHistoryPosition < _shuffleHistory.length - 1) {
          _shuffleHistory.removeRange(
            _shuffleHistoryPosition + 1,
            _shuffleHistory.length,
          );
        }
        if (_shuffleHistory.isEmpty || _shuffleHistory.last != index) {
          _shuffleHistory.add(index);
        }
        _shuffleHistoryPosition = _shuffleHistory.length - 1;
      }

      if (addToPlaybackHistory) {
        if (_playHistoryPosition < _playHistory.length - 1) {
          _playHistory.removeRange(
            _playHistoryPosition + 1,
            _playHistory.length,
          );
        }
        _playHistory.add(song.mediaId!);
        _playHistoryPosition = _playHistory.length - 1;
      } else if (playbackHistoryPosition != null) {
        _playHistoryPosition = playbackHistoryPosition;
      }

      if (!addToShuffleHistory && isShuffleEnabled) {
        final shufflePosition = _shuffleHistory.lastIndexOf(index);
        if (shufflePosition >= 0) _shuffleHistoryPosition = shufflePosition;
      }

      recentlyPlayed.removeWhere((recent) => _songId(recent) == _songId(song));
      recentlyPlayed.insert(0, song);
      if (recentlyPlayed.length > 10) recentlyPlayed.removeLast();
    });
  }

  void _restoreEqualizerSettingsInBackground() {
    if (_equalizerSettingsRestored ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _equalizerSettingsRestored = true;
    unawaited(() async {
      try {
        final restored = await restoreEqualizerSettings(_equalizer);
        if (restored.errorMessage != null) {
          debugPrint(restored.errorMessage);
        }
      } catch (error, stackTrace) {
        debugPrint('VibePlay equalizer restore failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }());
  }

  int selectedPage = 0;
  int currentSongIndex = 0;
  bool isPlaying = false;

  bool isShuffleEnabled = false;
  int repeatMode = 0; // 0 = Off, 1 = All, 2 = One

  final List<int> _shuffleHistory = [];
  int _shuffleHistoryPosition = -1;

  final LocalAudioScanner _audioScanner = LocalAudioScanner();
  final AndroidVideoLibrary _videoLibrary = AndroidVideoLibrary();
  final PlaybackQueue _playbackQueue = PlaybackQueue();
  final List<String> _playHistory = [];
  int _playHistoryPosition = -1;

  List<Song> songs = [];
  final List<Song> recentlyPlayed = [];
  List<Song>? _filteredSongsSource;
  String? _filteredSongsQuery;
  List<MapEntry<int, Song>> _filteredSongsCache = [];
  List<Song>? _groupedSongsSource;
  Map<String, List<int>> _albumSongIndices = {};
  Map<String, List<int>> _artistSongIndices = {};
  List<Song>? _songEntryCacheSource;
  String? _songEntryCacheKey;
  Color? _songEntryCacheAccent;
  List<Widget> _songEntryWidgetCache = [];
  bool _isScanning = false;
  bool _hasAttemptedScan = false;
  String? _musicMessage;
  String _musicSearchQuery = '';
  MusicCategory _musicCategory = MusicCategory.songs;
  String? _selectedAlbum;
  String? _selectedArtist;
  String? _selectedPlaylistId;
  List<MusicPlaylist> _playlists = [];
  List<VideoFile> _videos = [];
  List<VideoFile>? _filteredVideosSource;
  String? _filteredVideosQuery;
  String? _filteredVideosFolder;
  List<VideoFile> _filteredVideosCache = [];
  List<VideoFile>? _videoFolderCountsSource;
  Map<String, int> _videoFolderCountsCache = {};
  bool _isVideoScanning = false;
  bool _hasAttemptedVideoScan = false;
  String? _videoMessage;
  String _videoSearchQuery = '';
  String? _selectedVideoFolder;
  Timer? _videoSearchDebounce;
  Song? get currentSong => songs.isEmpty
      ? null
      : songs[currentSongIndex < songs.length ? currentSongIndex : 0];

  Future<void> _loadPlaylists() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final storedPlaylists = prefs.getString(_playlistsPreferenceKey);
      if (!mounted || storedPlaylists == null) return;

      final decoded = jsonDecode(storedPlaylists) as List<dynamic>;
      final playlists = decoded
          .map((item) => MusicPlaylist.fromJson(item as Map<String, dynamic>))
          .toList();
      setState(() => _playlists = playlists);
    } catch (error) {
      debugPrint('VibePlay playlists could not be loaded: $error');
    }
  }

  Future<void> _savePlaylists() {
    final encoded = jsonEncode(
      _playlists.map((playlist) => playlist.toJson()).toList(),
    );
    final save = _playlistSaveTail.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_playlistsPreferenceKey, encoded);
      } catch (error, stackTrace) {
        debugPrint('VibePlay playlists could not be saved: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Playlist changes could not be saved.'),
            ),
          );
        }
      }
    });
    _playlistSaveTail = save;
    return save;
  }

  String _songId(Song song) => song.mediaId ?? song.filePath ?? song.title;

  String _metadataOrFallback(String value, String fallback) {
    final metadata = value.trim();
    if (metadata.isEmpty ||
        metadata.toLowerCase() == 'unknown' ||
        metadata.toLowerCase() == '<unknown>') {
      return fallback;
    }
    return metadata;
  }

  void _ensureSongGroupCaches() {
    if (identical(_groupedSongsSource, songs)) return;
    final albums = <String, List<int>>{};
    final artists = <String, List<int>>{};
    for (var index = 0; index < songs.length; index++) {
      final album = songs[index].album.trim();
      final artist = songs[index].artist.trim();
      final albumIndices = albums.putIfAbsent(
        album.isEmpty ? 'Unknown Album' : album,
        () => [],
      );
      albumIndices.add(index);
      artists
          .putIfAbsent(artist.isEmpty ? 'Unknown Artist' : artist, () => [])
          .add(index);
    }
    _groupedSongsSource = songs;
    _albumSongIndices = albums;
    _artistSongIndices = artists;
  }

  List<MapEntry<int, Song>> _filteredMusicSongs(String query) {
    if (!identical(_filteredSongsSource, songs) ||
        _filteredSongsQuery != query) {
      _filteredSongsSource = songs;
      _filteredSongsQuery = query;
      _filteredSongsCache = songs.asMap().entries.where((entry) {
        final song = entry.value;
        return query.isEmpty ||
            song.title.toLowerCase().contains(query) ||
            song.artist.toLowerCase().contains(query);
      }).toList();
    }
    return _filteredSongsCache;
  }

  List<VideoFile> _filteredVideoFiles() {
    final query = _videoSearchQuery.trim().toLowerCase();
    if (!identical(_filteredVideosSource, _videos) ||
        _filteredVideosQuery != query ||
        _filteredVideosFolder != _selectedVideoFolder) {
      _filteredVideosSource = _videos;
      _filteredVideosQuery = query;
      _filteredVideosFolder = _selectedVideoFolder;
      _filteredVideosCache = _videos.where((video) {
        final matchesSearch =
            query.isEmpty || video.title.toLowerCase().contains(query);
        final matchesFolder =
            _selectedVideoFolder == null ||
            _selectedVideoFolder == 'All Videos' ||
            video.folder == _selectedVideoFolder;
        return matchesSearch && matchesFolder;
      }).toList();
    }
    return _filteredVideosCache;
  }

  Map<String, int> _videoFolderCounts() {
    if (!identical(_videoFolderCountsSource, _videos)) {
      final counts = <String, int>{};
      for (final video in _videos) {
        counts.update(video.folder, (count) => count + 1, ifAbsent: () => 1);
      }
      _videoFolderCountsSource = _videos;
      _videoFolderCountsCache = counts;
    }
    return _videoFolderCountsCache;
  }

  Future<void> _createPlaylist({Song? songToAdd}) async {
    _playlistNameController.clear();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('New playlist'),
        content: TextField(
          controller: _playlistNameController,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Playlist name'),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _playlistNameController.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    final trimmedName = name?.trim() ?? '';
    if (trimmedName.isEmpty || !mounted) return;

    final playlist = MusicPlaylist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: trimmedName,
      songIds: songToAdd == null ? [] : [_songId(songToAdd)],
    );
    setState(() {
      _playlists.add(playlist);
      if (songToAdd == null) {
        _selectedPlaylistId = playlist.id;
      }
    });
    await _savePlaylists();
  }

  Future<void> _addSongToPlaylist(String playlistId, Song song) async {
    final index = _playlists.indexWhere(
      (playlist) => playlist.id == playlistId,
    );
    if (index == -1) return;

    final songId = _songId(song);
    final playlist = _playlists[index];
    if (playlist.songIds.contains(songId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This song is already in the playlist.')),
      );
      return;
    }

    setState(() {
      _playlists[index] = MusicPlaylist(
        id: playlist.id,
        name: playlist.name,
        songIds: [...playlist.songIds, songId],
      );
    });
    await _savePlaylists();
  }

  Future<void> _showAddToPlaylist(Song song) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add to playlist'),
        content: SizedBox(
          width: double.maxFinite,
          child: _playlists.isEmpty
              ? const Text('Create a playlist to add this song.')
              : ListView(
                  shrinkWrap: true,
                  children: _playlists
                      .map(
                        (playlist) => ListTile(
                          leading: const Icon(Icons.queue_music),
                          title: Text(playlist.name),
                          onTap: () {
                            Navigator.pop(dialogContext);
                            _addSongToPlaylist(playlist.id, song);
                          },
                        ),
                      )
                      .toList(),
                ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.pop(dialogContext);
              _createPlaylist(songToAdd: song);
            },
            icon: const Icon(Icons.add),
            label: const Text('New playlist'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _removeSongFromPlaylist(String playlistId, Song song) async {
    final index = _playlists.indexWhere(
      (playlist) => playlist.id == playlistId,
    );
    if (index == -1) return;

    final playlist = _playlists[index];
    setState(() {
      _playlists[index] = MusicPlaylist(
        id: playlist.id,
        name: playlist.name,
        songIds: playlist.songIds.where((id) => id != _songId(song)).toList(),
      );
    });
    await _savePlaylists();
  }

  Future<void> scanDeviceMusic({bool retry = false}) async {
    if (_isScanning || (_hasAttemptedScan && !retry)) return;

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      setState(() {
        _musicMessage = 'Music scanning is available on Android devices.';
      });
      return;
    }

    setState(() {
      _isScanning = true;
      _hasAttemptedScan = true;
      _musicMessage = 'Requesting permission to read your music...';
    });

    try {
      final hasPermission = await _audioScanner.requestPermission();

      if (!hasPermission) {
        if (!mounted) return;
        setState(() {
          _musicMessage =
              'Music access was not granted. Allow access to scan your songs.';
        });
        return;
      }

      if (!mounted) return;
      setState(() {
        _musicMessage = 'Scanning music stored on your phone...';
      });

      final tracks = await _audioScanner.scanTracks(
        filterJunkAudio: true,
        includeArtwork: true,
      );

      final artworkCache = AlbumArtworkCache();
      final scannedSongs = tracks.map((track) {
        final totalSeconds = (track.duration / 1000).floor();
        final minutes = (totalSeconds ~/ 60).toString();
        final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
        final artist = _metadataOrFallback(track.artist, 'Unknown Artist');
        final album = _metadataOrFallback(track.album, 'Unknown Album');
        final artwork = artworkCache.reuse(
          album: album,
          artist: artist,
          artwork: track.artwork,
        );

        return Song(
          title: _metadataOrFallback(track.title, 'Unknown title'),
          artist: artist,
          album: album,
          duration: '$minutes:$seconds',
          colors: const [Color(0xFF6A35B5), Color(0xFF25134C)],
          filePath: track.filePath,
          mediaId: track.id.toString(),
          artwork: artwork,
        );
      }).toList();

      if (!mounted) return;
      final activeSongId =
          _audioPlayer.sequenceState.currentSource?.tag?.toString() ??
          (_audioPlayer.audioSource == null ? null : currentSong?.mediaId);
      final previousRecentIds = recentlyPlayed
          .map((song) => song.mediaId)
          .whereType<String>()
          .toList();
      final previousShuffleIds = _shuffleHistory
          .where((index) => index >= 0 && index < songs.length)
          .map((index) => songs[index].mediaId)
          .whereType<String>()
          .toList();
      final previousShufflePositionId =
          _shuffleHistoryPosition >= 0 &&
              _shuffleHistoryPosition < _shuffleHistory.length &&
              _shuffleHistory[_shuffleHistoryPosition] >= 0 &&
              _shuffleHistory[_shuffleHistoryPosition] < songs.length
          ? songs[_shuffleHistory[_shuffleHistoryPosition]].mediaId
          : null;
      final updatedSongs = List<Song>.from(scannedSongs);
      if (activeSongId != null &&
          !updatedSongs.any((song) => song.mediaId == activeSongId)) {
        final oldActiveSongIndex = songs.indexWhere(
          (song) => song.mediaId == activeSongId,
        );
        if (oldActiveSongIndex >= 0) {
          updatedSongs.insert(0, songs[oldActiveSongIndex]);
        }
      }
      final restoredShuffleHistory = previousShuffleIds
          .map(
            (songId) =>
                updatedSongs.indexWhere((song) => song.mediaId == songId),
          )
          .where((index) => index >= 0)
          .toList();
      final restoredShufflePosition = previousShufflePositionId == null
          ? restoredShuffleHistory.length - 1
          : restoredShuffleHistory.lastIndexOf(
              updatedSongs.indexWhere(
                (song) => song.mediaId == previousShufflePositionId,
              ),
            );
      final updatedSongsById = {
        for (final song in updatedSongs)
          if (song.mediaId != null) song.mediaId!: song,
      };
      final updatedRecentlyPlayed = previousRecentIds
          .map((songId) => updatedSongsById[songId])
          .whereType<Song>()
          .take(10)
          .toList();
      setState(() {
        songs = updatedSongs;
        final activeIndex = activeSongId == null
            ? -1
            : updatedSongs.indexWhere((song) => song.mediaId == activeSongId);
        currentSongIndex = activeIndex >= 0 ? activeIndex : 0;
        recentlyPlayed
          ..clear()
          ..addAll(updatedRecentlyPlayed);
        _shuffleHistory
          ..clear()
          ..addAll(restoredShuffleHistory);
        _shuffleHistoryPosition = restoredShufflePosition;
        _musicMessage = scannedSongs.isEmpty
            ? 'No music files were found on your phone.'
            : '${scannedSongs.length} songs found on your phone.';
      });
    } catch (error, stackTrace) {
      debugPrint('VibePlay music scan failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _musicMessage = 'Could not scan music. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isScanning = false;
        });
      }
    }
  }

  void openMusicPage() {
    setState(() => selectedPage = 1);
    scanDeviceMusic();
  }

  void openVideosPage() {
    setState(() {
      selectedPage = 2;
      _selectedVideoFolder = null;
    });
    scanDeviceVideos();
  }

  Future<void> scanDeviceVideos({bool retry = false}) async {
    if (_isVideoScanning || (_hasAttemptedVideoScan && !retry)) {
      return;
    }
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      setState(() {
        _videoMessage = 'Video scanning is available on Android devices.';
      });
      return;
    }

    setState(() {
      _isVideoScanning = true;
      _hasAttemptedVideoScan = true;
      _videoMessage = 'Requesting permission to read your videos...';
    });
    try {
      final permission = await _videoLibrary.requestPermission();
      if (permission == 'denied') {
        if (!mounted) return;
        setState(() {
          _videos = [];
          _videoMessage =
              'Video access was not granted. Allow access to scan your videos.';
        });
        return;
      }

      final hasLimitedAccess = permission == 'limited';
      if (mounted) {
        setState(() {
          _videoMessage = hasLimitedAccess
              ? 'Scanning videos you selected...'
              : 'Scanning videos stored on your phone...';
        });
      }

      final scannedVideos = await _videoLibrary.scanVideos();
      if (!mounted) return;
      setState(() {
        _videos = scannedVideos;
        if (scannedVideos.isEmpty) {
          _videoMessage = hasLimitedAccess
              ? 'No selected videos were found. You can update video access in Android settings.'
              : 'No video files were found on your phone.';
        } else {
          _videoMessage = hasLimitedAccess
              ? '${scannedVideos.length} selected videos found. Access is limited.'
              : '${scannedVideos.length} videos found on your phone.';
        }
      });
    } catch (error) {
      debugPrint('Video scan failed: $error');
      if (!mounted) return;
      setState(() {
        _videoMessage = 'Could not scan videos. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isVideoScanning = false);
      }
    }
  }

  void _onVideoSearchChanged(String value) {
    _videoSearchDebounce?.cancel();
    _videoSearchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => _videoSearchQuery = value);
    });
  }

  Future<void> _openVideo(VideoFile video) async {
    _playbackRequests.invalidatePendingRequests();
    try {
      await _playbackRequests.runSerialized(() async {
        if (_audioPlayer.playing) await _audioPlayer.pause();
      });
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => VideoPlayerScreen(video: video),
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('VibePlay could not open video: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> playSong(
    int index, {
    bool addToShuffleHistory = true,
    bool addToPlaybackHistory = true,
    int? playbackHistoryPosition,
  }) async {
    if (songs.isEmpty || index < 0 || index >= songs.length) return;

    final selectedSong = songs[index];

    if (selectedSong.filePath == null ||
        selectedSong.filePath!.isEmpty ||
        selectedSong.mediaId == null) {
      return;
    }

    final requestGeneration = _playbackRequests.beginRequest();

    try {
      const audioChannel = MethodChannel('com.example.vibe_play/audio');

      final audioUri = await audioChannel.invokeMethod<String>('getAudioUri', {
        'id': selectedSong.mediaId,
        'filePath': selectedSong.filePath,
      });

      if (audioUri == null || audioUri.isEmpty) {
        throw Exception('Could not obtain the song URI.');
      }

      if (!mounted || !_playbackRequests.isCurrentRequest(requestGeneration)) {
        return;
      }
      await _playbackRequests.runSerialized(() async {
        if (!mounted ||
            !_playbackRequests.isCurrentRequest(requestGeneration)) {
          return;
        }
        final currentSongIndex = songs.indexWhere(
          (song) => song.mediaId == selectedSong.mediaId,
        );
        if (currentSongIndex < 0) return;
        await _audioPlayer.setUrl(audioUri, tag: selectedSong.mediaId);
        if (!mounted) return;

        // setUrl publishes the source tag through sequenceStateStream, which
        // keeps currentSongIndex aligned with the actual player source.
        final activeSongIndex = songs.indexWhere(
          (song) => song.mediaId == selectedSong.mediaId,
        );
        if (activeSongIndex < 0) {
          setState(() => songs = [...songs, selectedSong]);
        }
        if (!_playbackRequests.isCurrentRequest(requestGeneration)) return;
        _recordStartedSong(
          activeSongIndex >= 0 ? activeSongIndex : songs.length - 1,
          selectedSong,
          addToShuffleHistory: addToShuffleHistory,
          addToPlaybackHistory: addToPlaybackHistory,
          playbackHistoryPosition: playbackHistoryPosition,
        );
        await _audioPlayer.play();
        _restoreEqualizerSettingsInBackground();
      });
    } catch (error, stackTrace) {
      debugPrint('Audio playback error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not play this song.')),
      );
    }
  }

  Future<void> togglePlayback() async {
    if (songs.isEmpty) return;

    _playbackRequests.invalidatePendingRequests();
    var needsInitialSong = false;
    try {
      await _playbackRequests.runSerialized(() async {
        if (_audioPlayer.playing) {
          await _audioPlayer.pause();
        } else if (_audioPlayer.audioSource == null) {
          needsInitialSong = true;
        } else {
          await _audioPlayer.play();
        }
      });
      if (needsInitialSong && mounted) await playSong(currentSongIndex);
    } catch (error, stackTrace) {
      debugPrint('Playback control error: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void toggleShuffle() {
    setState(() {
      isShuffleEnabled = !isShuffleEnabled;

      _shuffleHistory.clear();
      _shuffleHistoryPosition = -1;

      if (isShuffleEnabled && _audioPlayer.audioSource != null) {
        _shuffleHistory.add(currentSongIndex);
        _shuffleHistoryPosition = 0;
      }
    });
  }

  void toggleRepeat() {
    setState(() {
      repeatMode = (repeatMode + 1) % 3;
    });
  }

  Future<void> nextSong() async {
    if (songs.isEmpty) return;

    if (_playHistoryPosition < _playHistory.length - 1) {
      final nextHistoryPosition = _playHistoryPosition + 1;
      final nextSongId = _playHistory[nextHistoryPosition];
      final nextHistoryIndex = songs.indexWhere(
        (song) => song.mediaId == nextSongId,
      );
      if (nextHistoryIndex >= 0) {
        await playSong(
          nextHistoryIndex,
          addToShuffleHistory: false,
          addToPlaybackHistory: false,
          playbackHistoryPosition: nextHistoryPosition,
        );
        return;
      }
      setState(() => _playHistoryPosition = _playHistory.length - 1);
    }

    while (!_playbackQueue.isEmpty) {
      final queuedSongId = _playbackQueue.takeNext()!;
      final queuedIndex = songs.indexWhere(
        (song) => song.mediaId == queuedSongId,
      );
      if (mounted) setState(() {});
      if (queuedIndex >= 0) {
        await playSong(queuedIndex);
        return;
      }
    }

    if (isShuffleEnabled) {
      // Start shuffle history with the current song if empty.
      if (_shuffleHistory.isEmpty) {
        _shuffleHistory.add(currentSongIndex);
        _shuffleHistoryPosition = 0;
      }

      // Find songs that have not yet played in this shuffle cycle.
      final playedSongs = _shuffleHistory.toSet();

      if (playedSongs.length >= songs.length) {
        if (repeatMode != 1) {
          return;
        }

        // Repeat All: begin another shuffle cycle.
        _shuffleHistory.clear();
        _shuffleHistory.add(currentSongIndex);
        _shuffleHistoryPosition = 0;
      }

      final updatedPlayedSongs = _shuffleHistory.toSet();

      final candidates = List<int>.generate(songs.length, (index) => index)
        ..removeWhere((index) => updatedPlayedSongs.contains(index));

      if (candidates.isEmpty) {
        return;
      }

      candidates.shuffle();

      final nextIndex = candidates.first;

      _shuffleHistory.add(nextIndex);
      _shuffleHistoryPosition = _shuffleHistory.length - 1;

      await playSong(nextIndex, addToShuffleHistory: false);
    } else {
      final nextIndex = currentSongIndex + 1;

      if (nextIndex >= songs.length) {
        if (repeatMode == 1) {
          await playSong(0);
        }
        return;
      }

      await playSong(nextIndex);
    }
  }

  Future<void> previousSong() async {
    if (songs.isEmpty) return;

    if (_playHistoryPosition > 0) {
      final previousHistoryPosition = _playHistoryPosition - 1;
      final previousSongId = _playHistory[previousHistoryPosition];
      final previousIndex = songs.indexWhere(
        (song) => song.mediaId == previousSongId,
      );
      if (previousIndex >= 0) {
        await playSong(
          previousIndex,
          addToShuffleHistory: false,
          addToPlaybackHistory: false,
          playbackHistoryPosition: previousHistoryPosition,
        );
        return;
      }
    }

    final previousIndex = (currentSongIndex - 1 + songs.length) % songs.length;
    await playSong(previousIndex);
  }

  void _enqueueSong(Song song, {bool playNext = false}) {
    final songId = song.mediaId;
    if (songId == null || songId.isEmpty) return;
    setState(() {
      if (playNext) {
        _playbackQueue.addNext(songId);
      } else {
        _playbackQueue.add(songId);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(playNext ? 'Added to play next.' : 'Added to queue.'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Widget _songActions(Song song, {String? playlistId}) {
    return PopupMenuButton<String>(
      tooltip: 'Song actions',
      onSelected: (action) {
        switch (action) {
          case 'queue':
            _enqueueSong(song);
          case 'play_next':
            _enqueueSong(song, playNext: true);
          case 'playlist':
            _showAddToPlaylist(song);
          case 'remove':
            if (playlistId != null) {
              _removeSongFromPlaylist(playlistId, song);
            }
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'queue', child: Text('Add to queue')),
        const PopupMenuItem(value: 'play_next', child: Text('Play next')),
        if (playlistId == null)
          const PopupMenuItem(value: 'playlist', child: Text('Add to playlist'))
        else
          const PopupMenuItem(
            value: 'remove',
            child: Text('Remove from playlist'),
          ),
      ],
    );
  }

  void showPlaybackQueue() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          return FractionallySizedBox(
            heightFactor: 0.85,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Playback queue',
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _playbackQueue.isEmpty
                              ? null
                              : () {
                                  setState(() => _playbackQueue.clear());
                                  setSheetState(() {});
                                },
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                    if (currentSong != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.equalizer, color: widget.accent),
                        title: Text(
                          currentSong!.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text('Now playing • ${currentSong!.artist}'),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Up next (${_playbackQueue.length})',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: _playbackQueue.isEmpty
                          ? const Center(
                              child: Text(
                                'Your queue is empty.',
                                style: TextStyle(color: Colors.grey),
                              ),
                            )
                          : ReorderableListView.builder(
                              itemCount: _playbackQueue.length,
                              onReorder: (oldIndex, newIndex) {
                                setState(
                                  () => _playbackQueue.reorder(
                                    oldIndex,
                                    newIndex,
                                  ),
                                );
                                setSheetState(() {});
                              },
                              itemBuilder: (context, index) {
                                final songId = _playbackQueue.songIds[index];
                                final song = songs.cast<Song?>().firstWhere(
                                  (item) => item?.mediaId == songId,
                                  orElse: () => null,
                                );
                                return ListTile(
                                  key: ValueKey('$songId-$index'),
                                  leading: const Icon(Icons.drag_handle),
                                  title: Text(
                                    song?.title ?? 'Unavailable song',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(song?.artist ?? songId),
                                  trailing: IconButton(
                                    tooltip: 'Remove from queue',
                                    icon: const Icon(Icons.close),
                                    onPressed: () {
                                      setState(
                                        () => _playbackQueue.removeAt(index),
                                      );
                                      setSheetState(() {});
                                    },
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _videoSearchDebounce?.cancel();
    unawaited(_playerStateSubscription.cancel());
    unawaited(_playingSubscription.cancel());
    unawaited(_sequenceStateSubscription.cancel());
    unawaited(_audioPlayer.dispose());
    _playlistNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      buildHomePage(),
      buildMusicPage(),
      buildVideosPage(),
      buildSettingsPage(),
    ];

    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: selectedPage, children: pages),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (currentSong != null)
            MiniPlayer(
              song: currentSong!,
              accent: widget.accent,
              isPlaying: isPlaying,
              onPlayPause: togglePlayback,
              onNext: nextSong,
              onShowQueue: showPlaybackQueue,
              onTap: () => showNowPlaying(context),
            ),
          NavigationBar(
            selectedIndex: selectedPage,
            onDestinationSelected: (index) {
              if (index == 2) {
                openVideosPage();
                return;
              }
              setState(() => selectedPage = index);
              if (index == 1) {
                scanDeviceMusic();
              }
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.music_note_outlined),
                selectedIcon: Icon(Icons.music_note),
                label: 'Music',
              ),
              NavigationDestination(
                icon: Icon(Icons.video_library_outlined),
                selectedIcon: Icon(Icons.video_library),
                label: 'Videos',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'Settings',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget buildHomePage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: widget.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.graphic_eq_rounded,
                color: widget.accent,
                size: 27,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'VibePlay',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Your world of music and videos',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => setState(() => selectedPage = 3),
              icon: const Icon(Icons.palette_outlined),
            ),
          ],
        ),
        const SizedBox(height: 25),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                widget.accent,
                widget.accent.withValues(alpha: 0.45),
                const Color(0xFF29203F),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'YOUR OFFLINE ENTERTAINMENT',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 13),
              const Text(
                'Your music.\nYour videos.\nYour world.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  height: 1.2,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Everything you love, in one place.',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF272035),
                    ),
                    onPressed: openMusicPage,
                    icon: const Icon(Icons.music_note),
                    label: const Text('My Music'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white70),
                    ),
                    onPressed: openVideosPage,
                    icon: const Icon(Icons.video_library),
                    label: const Text('My Videos'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 27),
        sectionHeading('Recently added', 'See all', openMusicPage),
        const SizedBox(height: 13),
        if (songs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text(
              'Open My Music to scan songs stored on your phone.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          )
        else
          SizedBox(
            height: 154,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: songs.length > 8 ? 8 : songs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 13),
              itemBuilder: (context, index) {
                final song = songs[index];
                return GestureDetector(
                  onTap: () => playSong(index),
                  child: SizedBox(
                    width: 118,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: AlbumArtwork(song: song, radius: 15)),
                        const SizedBox(height: 8),
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                        const Text(
                          'On your device',
                          style: TextStyle(color: Colors.grey, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 25),
        sectionHeading('Recently played', 'View all', openMusicPage),
        const SizedBox(height: 10),
        if (recentlyPlayed.isEmpty)
          const Text(
            'Songs you play will appear here.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          )
        else
          ...recentlyPlayed.take(3).map((song) {
            final index = songs.indexOf(song);
            return SongTile(
              song: song,
              accent: widget.accent,
              onTap: () => playSong(index),
            );
          }),
        const SizedBox(height: 20),
        sectionHeading('Explore videos', 'Browse', () {
          openVideosPage();
        }),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: shortcutCard(
                'All videos',
                Icons.video_library_rounded,
                const Color(0xFF168C91),
                openVideosPage,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: shortcutCard(
                'Video folders',
                Icons.folder_rounded,
                const Color(0xFFE58B39),
                openVideosPage,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget buildMusicPage() {
    final searchQuery = _musicSearchQuery.trim().toLowerCase();
    final filteredSongs = _filteredMusicSongs(searchQuery);
    if (_selectedAlbum != null ||
        _selectedArtist != null ||
        _musicCategory == MusicCategory.albums ||
        _musicCategory == MusicCategory.artists) {
      _ensureSongGroupCaches();
    }
    final categoryTitle = switch (_musicCategory) {
      MusicCategory.songs => 'All songs',
      MusicCategory.albums => 'Albums',
      MusicCategory.artists => 'Artists',
      MusicCategory.playlists => 'Playlists',
    };

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'My Music',
                style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              tooltip: 'Playback queue',
              onPressed: showPlaybackQueue,
              icon: const Icon(Icons.queue_music),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Your music collection, all in one place.',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(15),
          ),
          child: TextField(
            onChanged: (value) {
              setState(() => _musicSearchQuery = value);
            },
            decoration: InputDecoration(
              border: InputBorder.none,
              icon: const Icon(Icons.search),
              hintText: 'Search songs or artists',
            ),
          ),
        ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            _musicChip('Songs', Icons.music_note, MusicCategory.songs),
            _musicChip('Albums', Icons.album, MusicCategory.albums),
            _musicChip('Artists', Icons.person, MusicCategory.artists),
            _musicChip('Playlists', Icons.queue_music, MusicCategory.playlists),
          ],
        ),
        const SizedBox(height: 25),
        Text(
          _selectedAlbum ??
              _selectedArtist ??
              _selectedPlaylist()?.name ??
              categoryTitle,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        if (_musicMessage != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _musicMessage!,
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
        if (_selectedAlbum != null ||
            _selectedArtist != null ||
            _selectedPlaylistId != null)
          TextButton.icon(
            onPressed: () => setState(() {
              _selectedAlbum = null;
              _selectedArtist = null;
              _selectedPlaylistId = null;
            }),
            icon: const Icon(Icons.arrow_back),
            label: Text('Back to ${categoryTitle.toLowerCase()}'),
          ),
        if (_isScanning)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_musicCategory != MusicCategory.playlists && songs.isEmpty)
          _buildEmptyMusicLibrary()
        else
          ..._buildCategoryContent(filteredSongs),
        const SizedBox(height: 20),
        if (songs.isNotEmpty && _musicCategory == MusicCategory.songs)
          Text(
            '${songs.length} songs on this device',
            style: const TextStyle(color: Colors.grey, fontSize: 11),
          ),
      ],
    );
  }

  Widget _buildEmptyMusicLibrary() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            Icon(Icons.library_music_outlined, size: 52, color: widget.accent),
            const SizedBox(height: 12),
            const Text(
              'Your music library is waiting',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              'Scan your phone to find music files stored on this device.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => scanDeviceMusic(retry: true),
              icon: const Icon(Icons.refresh),
              label: const Text('Scan music'),
            ),
          ],
        ),
      ),
    );
  }

  MusicPlaylist? _selectedPlaylist() {
    for (final playlist in _playlists) {
      if (playlist.id == _selectedPlaylistId) return playlist;
    }
    return null;
  }

  List<Widget> _buildCategoryContent(List<MapEntry<int, Song>> filteredSongs) {
    if (_selectedAlbum != null) {
      return _buildSongEntries(_albumSongIndices[_selectedAlbum] ?? []);
    }
    if (_selectedArtist != null) {
      return _buildSongEntries(_artistSongIndices[_selectedArtist] ?? []);
    }
    final playlist = _selectedPlaylist();
    if (playlist != null) {
      final playlistEntries = playlist.songIds
          .map((id) => songs.indexWhere((song) => _songId(song) == id))
          .where((index) => index >= 0)
          .toList();
      if (playlistEntries.isEmpty) {
        return const [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'This playlist has no available songs yet.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
        ];
      }
      return _buildSongEntries(playlistEntries, playlistId: playlist.id);
    }

    switch (_musicCategory) {
      case MusicCategory.songs:
        if (filteredSongs.isEmpty) {
          return const [
            Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'No songs match your search.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ),
          ];
        }
        return _buildSongEntries(
          filteredSongs.map((entry) => entry.key).toList(),
        );
      case MusicCategory.albums:
        return _buildAlbumList();
      case MusicCategory.artists:
        return _buildArtistList();
      case MusicCategory.playlists:
        return _buildPlaylistList();
    }
  }

  List<Widget> _buildSongEntries(List<int> songIndices, {String? playlistId}) {
    final cacheKey = '$playlistId:${songIndices.join(',')}';
    if (identical(_songEntryCacheSource, songs) &&
        _songEntryCacheKey == cacheKey &&
        _songEntryCacheAccent == widget.accent) {
      return _songEntryWidgetCache;
    }

    _songEntryCacheSource = songs;
    _songEntryCacheKey = cacheKey;
    _songEntryCacheAccent = widget.accent;
    _songEntryWidgetCache = songIndices.map((index) {
      final song = songs[index];
      return SongTile(
        song: song,
        accent: widget.accent,
        onTap: () => playSong(index),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              song.duration,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            _songActions(song, playlistId: playlistId),
          ],
        ),
      );
    }).toList();
    return _songEntryWidgetCache;
  }

  List<Widget> _buildAlbumList() {
    final albums = _albumSongIndices;
    if (albums.isEmpty) return _emptyCategoryMessage('No albums found.');
    return albums.entries.map((entry) {
      final artists = entry.value
          .map((index) => songs[index].artist)
          .where((artist) => artist != 'Unknown Artist')
          .toSet();
      final artistText = artists.isEmpty ? '' : '${artists.first} • ';
      return ListTile(
        leading: CircleAvatar(
          backgroundColor: widget.accent.withValues(alpha: 0.14),
          child: Icon(Icons.album, color: widget.accent),
        ),
        title: Text(entry.key, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('$artistText${entry.value.length} songs'),
        onTap: () => setState(() => _selectedAlbum = entry.key),
      );
    }).toList();
  }

  List<Widget> _buildArtistList() {
    final artists = _artistSongIndices;
    if (artists.isEmpty) return _emptyCategoryMessage('No artists found.');
    return artists.entries.map((entry) {
      return ListTile(
        leading: CircleAvatar(
          backgroundColor: widget.accent.withValues(alpha: 0.14),
          child: Icon(Icons.person, color: widget.accent),
        ),
        title: Text(entry.key, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${entry.value.length} songs'),
        onTap: () => setState(() => _selectedArtist = entry.key),
      );
    }).toList();
  }

  List<Widget> _buildPlaylistList() {
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: _createPlaylist,
          icon: const Icon(Icons.add),
          label: const Text('Create playlist'),
        ),
      ),
      if (_playlists.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Text(
            'Your playlists will appear here.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ),
      ..._playlists.map((playlist) {
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: widget.accent.withValues(alpha: 0.14),
            child: Icon(Icons.queue_music, color: widget.accent),
          ),
          title: Text(
            playlist.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text('${playlist.songIds.length} songs'),
          onTap: () => setState(() => _selectedPlaylistId = playlist.id),
        );
      }),
    ];
  }

  List<Widget> _emptyCategoryMessage(String message) => [
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Text(
        message,
        style: const TextStyle(color: Colors.grey, fontSize: 12),
      ),
    ),
  ];

  Widget buildVideosPage() {
    final folders = [
      ('WhatsApp', Icons.chat, const Color(0xFF20A875)),
      ('Instagram', Icons.camera_alt, const Color(0xFFCC568F)),
      ('Facebook', Icons.facebook, const Color(0xFF398CFF)),
      ('Downloads', Icons.download, const Color(0xFFE58B39)),
      ('Camera', Icons.photo_camera, const Color(0xFF9B6DFF)),
      ('Other', Icons.folder, const Color(0xFF168C91)),
    ];
    final visibleVideos = _filteredVideoFiles();
    final folderCounts = _videoFolderCounts();

    return LayoutBuilder(
      builder: (context, _) {
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                _selectedVideoFolder == null ? 0 : 10,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'My Videos',
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Find videos saved on your device.',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: TextField(
                        onChanged: _onVideoSearchChanged,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          icon: Icon(Icons.search),
                          hintText: 'Search videos',
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _selectedVideoFolder ?? 'All Videos',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (_selectedVideoFolder != null)
                          TextButton.icon(
                            onPressed: () =>
                                setState(() => _selectedVideoFolder = null),
                            icon: const Icon(Icons.arrow_back),
                            label: const Text('Folders'),
                          ),
                        IconButton(
                          tooltip: 'Rescan videos',
                          onPressed: () => scanDeviceVideos(retry: true),
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    if (_videoMessage != null) ...[
                      Text(
                        _videoMessage!,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                      if (_videoMessage!.contains('limited') ||
                          _videoMessage!.contains('selected videos') ||
                          _videoMessage!.contains('access was not granted'))
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _videoLibrary.openAppSettings,
                            icon: const Icon(Icons.settings_outlined),
                            label: const Text('Manage video access'),
                          ),
                        ),
                    ],
                    if (_isVideoScanning) const LinearProgressIndicator(),
                    if (_selectedVideoFolder == null) ...[
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Video folders',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${folders.length} folders',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      const SizedBox(height: 16),
                    ],
                  ],
                ),
              ),
            ),
            if (_selectedVideoFolder == null) ...[
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 240,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 1.5,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final folder = folders[index];
                    final count = folderCounts[folder.$1] ?? 0;
                    return Material(
                      color: folder.$3.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () =>
                            setState(() => _selectedVideoFolder = folder.$1),
                        child: Container(
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: folder.$3.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Icon(folder.$2, color: folder.$3, size: 27),
                              Text(
                                folder.$1,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '$count videos',
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }, childCount: folders.length),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    'All Videos (${_videos.length})',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
            if (!_isVideoScanning && visibleVideos.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      _videos.isEmpty
                          ? 'No videos to show. Scan again or check video access.'
                          : 'No videos found here.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
              sliver: SliverList.builder(
                itemCount: visibleVideos.length,
                itemBuilder: (context, index) =>
                    _buildVideoTile(visibleVideos[index]),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildVideoTile(VideoFile video) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: SizedBox(
            width: 92,
            height: 58,
            child: FutureBuilder<Uint8List?>(
              future: _videoLibrary.thumbnail(video),
              builder: (context, snapshot) {
                if (snapshot.data != null) {
                  return Image.memory(
                    snapshot.data!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _videoThumbnailPlaceholder(),
                  );
                }
                return _videoThumbnailPlaceholder(loading: !snapshot.hasError);
              },
            ),
          ),
        ),
        title: Text(video.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${_formatVideoDuration(video.durationMilliseconds)} • '
          '${video.folder} • ${_formatVideoSize(video.sizeBytes)}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, color: Colors.grey),
        ),
        trailing: const Icon(Icons.play_circle_outline),
        onTap: () => _openVideo(video),
      ),
    );
  }

  Widget _videoThumbnailPlaceholder({bool loading = false}) {
    return Container(
      color: widget.accent.withValues(alpha: 0.14),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(Icons.video_file_outlined, color: widget.accent),
      ),
    );
  }

  String _formatVideoDuration(int milliseconds) {
    final totalSeconds = milliseconds ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:$seconds';
    }
    return '$minutes:$seconds';
  }

  String _formatVideoSize(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  Widget buildSettingsPage() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Settings',
          style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        const Text(
          'Make VibePlay yours.',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
        const SizedBox(height: 25),
        const Text(
          'Appearance',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Dark mode'),
          subtitle: const Text('Use a darker appearance'),
          value: widget.isDarkMode,
          onChanged: widget.onDarkModeChanged,
          secondary: const Icon(Icons.dark_mode_outlined),
        ),
        const SizedBox(height: 20),
        const Text(
          'Choose your colour theme',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 15),
        ...List.generate(widget.themeNames.length, (index) {
          final color = [
            const Color(0xFF9B6DFF),
            const Color(0xFF16B89A),
            const Color(0xFFFF923E),
            const Color(0xFF398CFF),
          ][index];

          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(backgroundColor: color, radius: 16),
            title: Text(widget.themeNames[index]),
            trailing: widget.selectedTheme == index
                ? Icon(Icons.check_circle, color: widget.accent)
                : const Icon(Icons.circle_outlined, color: Colors.grey),
            onTap: () => widget.onThemeChanged(index),
          );
        }),
        const SizedBox(height: 25),
        const Divider(),
        const ListTile(
          leading: Icon(Icons.offline_bolt_outlined),
          title: Text('Offline-first experience'),
          subtitle: Text('Designed to play media stored on your device'),
        ),
        const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('About VibePlay'),
          subtitle: Text('Version 1.0.0 • Prototype'),
        ),
      ],
    );
  }

  Widget _musicChip(String label, IconData icon, MusicCategory category) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => setState(() {
        _musicCategory = category;
        _selectedAlbum = null;
        _selectedArtist = null;
        _selectedPlaylistId = null;
      }),
      child: Chip(
        avatar: Icon(icon, size: 17, color: widget.accent),
        label: Text(label),
        backgroundColor: widget.accent.withValues(alpha: 0.12),
        side: BorderSide.none,
      ),
    );
  }

  Widget sectionHeading(String title, String action, VoidCallback onPressed) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        TextButton(
          onPressed: onPressed,
          child: Text(action, style: TextStyle(color: widget.accent)),
        ),
      ],
    );
  }

  Widget shortcutCard(
    String title,
    IconData icon,
    Color color,
    VoidCallback onPressed,
  ) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(17),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 27),
            const SizedBox(height: 13),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  String formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds.remainder(60);

    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  void showNowPlaying(BuildContext context) {
    if (currentSong == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 25, 24, 35),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  const SizedBox(height: 25),
                  AlbumArtwork(song: currentSong!, radius: 24, size: 240),
                  const SizedBox(height: 25),
                  Text(
                    currentSong!.title,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    currentSong!.artist,
                    style: const TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 20),
                  StreamBuilder<Duration>(
                    stream: _audioPlayer.positionStream,
                    builder: (context, positionSnapshot) {
                      final position = positionSnapshot.data ?? Duration.zero;

                      return StreamBuilder<Duration?>(
                        stream: _audioPlayer.durationStream,
                        builder: (context, durationSnapshot) {
                          final duration =
                              durationSnapshot.data ?? Duration.zero;

                          final totalMilliseconds = duration.inMilliseconds;

                          final currentMilliseconds = position.inMilliseconds
                              .clamp(
                                0,
                                totalMilliseconds > 0 ? totalMilliseconds : 1,
                              );

                          final progress = totalMilliseconds > 0
                              ? currentMilliseconds / totalMilliseconds
                              : 0.0;

                          return Column(
                            children: [
                              Slider(
                                value: progress,
                                onChanged: totalMilliseconds > 0
                                    ? (value) {
                                        final newPosition = Duration(
                                          milliseconds:
                                              (value * totalMilliseconds)
                                                  .round(),
                                        );

                                        _audioPlayer.seek(newPosition);
                                      }
                                    : null,
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    formatDuration(position),
                                    style: const TextStyle(color: Colors.grey),
                                  ),
                                  Text(
                                    formatDuration(duration),
                                    style: const TextStyle(color: Colors.grey),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _openEqualizer,
                      icon: const Icon(Icons.graphic_eq),
                      label: const Text('Equalizer'),
                    ),
                  ),
                  const SizedBox(height: 15),
                  const SizedBox(height: 15),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Shuffle
                      IconButton(
                        onPressed: () {
                          toggleShuffle();
                          setSheetState(() {});
                        },
                        icon: Icon(
                          Icons.shuffle,
                          size: 24,
                          color: isShuffleEnabled
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey,
                        ),
                      ),

                      // Previous
                      IconButton(
                        onPressed: () async {
                          await previousSong();
                          setSheetState(() {});
                        },
                        icon: const Icon(Icons.skip_previous, size: 35),
                      ),

                      // Play / Pause
                      IconButton.filled(
                        onPressed: () {
                          togglePlayback();
                          setSheetState(() {});
                        },
                        icon: Icon(
                          isPlaying ? Icons.pause : Icons.play_arrow,
                          size: 32,
                        ),
                      ),

                      // Next
                      IconButton(
                        onPressed: () {
                          nextSong();
                          setSheetState(() {});
                        },
                        icon: const Icon(Icons.skip_next, size: 35),
                      ),

                      // Repeat
                      IconButton(
                        onPressed: () {
                          toggleRepeat();
                          setSheetState(() {});
                        },
                        tooltip: repeatMode == 0
                            ? 'Repeat Off'
                            : repeatMode == 1
                            ? 'Repeat All'
                            : 'Repeat One',
                        icon: Icon(
                          repeatMode == 2 ? Icons.repeat_one : Icons.repeat,
                          size: 24,
                          color: repeatMode != 0
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _openEqualizer() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => EqualizerScreen(
          equalizer: _equalizer,
          accent: widget.accent,
          hasAudioSource: _audioPlayer.audioSource != null,
        ),
      ),
    );
  }
}

class AlbumArtwork extends StatelessWidget {
  final Song song;
  final double radius;
  final double? size;

  const AlbumArtwork({
    super.key,
    required this.song,
    this.radius = 12,
    this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: song.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(radius),
      ),
      clipBehavior: Clip.antiAlias,
      child: song.artwork != null
          ? Image.memory(
              song.artwork!,
              fit: BoxFit.cover,
              width: size,
              height: size,
              cacheWidth:
                  ((size ?? 128) * MediaQuery.devicePixelRatioOf(context))
                      .round(),
              errorBuilder: (context, error, stackTrace) => const Icon(
                Icons.music_note_rounded,
                size: 38,
                color: Colors.white,
              ),
            )
          : Icon(
              Icons.music_note_rounded,
              size: size == null ? 38 : size! * 0.35,
              color: Colors.white.withValues(alpha: 0.85),
            ),
    );
  }
}

class SongTile extends StatelessWidget {
  final Song song;
  final Color accent;
  final VoidCallback onTap;
  final Widget? trailing;

  const SongTile({
    super.key,
    required this.song,
    required this.accent,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 3),
      leading: SizedBox(
        width: 49,
        height: 49,
        child: AlbumArtwork(song: song, radius: 10),
      ),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        song.artist,
        style: const TextStyle(fontSize: 11, color: Colors.grey),
      ),
      trailing:
          trailing ??
          Text(
            song.duration,
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
      onTap: onTap,
    );
  }
}

class MiniPlayer extends StatelessWidget {
  final Song song;
  final Color accent;
  final bool isPlaying;
  final VoidCallback onPlayPause;
  final VoidCallback onNext;
  final VoidCallback onShowQueue;
  final VoidCallback onTap;

  const MiniPlayer({
    super.key,
    required this.song,
    required this.accent,
    required this.isPlaying,
    required this.onPlayPause,
    required this.onNext,
    required this.onShowQueue,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 9, 12, 9),
          child: Row(
            children: [
              SizedBox(
                width: 42,
                height: 42,
                child: AlbumArtwork(song: song, radius: 9),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.grey, fontSize: 10),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onPlayPause,
                icon: Icon(
                  isPlaying ? Icons.pause : Icons.play_arrow,
                  color: accent,
                ),
              ),
              IconButton(
                tooltip: 'Playback queue',
                onPressed: onShowQueue,
                icon: const Icon(Icons.queue_music),
              ),
              IconButton(onPressed: onNext, icon: const Icon(Icons.skip_next)),
            ],
          ),
        ),
      ),
    );
  }
}
