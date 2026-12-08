# VibePlay

VibePlay is an offline Flutter media player for music and videos stored on your
device. It is under active development and currently focuses on Android device
media access.

## Features

### Music

- Scan and play music stored on the device.
- Search songs by title or artist while typing.
- Browse songs by album and artist.
- Create playlists, add and remove songs, and keep playlists on the device
  between app launches.
- View and control the playback queue, including Play Next, reordering,
  removing tracks, and clearing the queue.
- Play, pause, seek, skip tracks, shuffle, and repeat.
- View recently played songs.
- Use the Android equalizer with presets and adjustable frequency bands where
  the device supports it.

### Videos

- Scan videos stored on an Android device and browse the available folders.
- Search the scanned video library and view video metadata and thumbnails.
- Play videos from MediaStore content URIs.
- Use fullscreen playback, seeking, ±10 second controls, volume and mute
  controls, and display-ratio options.
- Apply Standard, Grayscale, Sepia, or Blur appearance effects.
- Select local external subtitles in SRT or WebVTT format, adjust subtitle size
  and colour, or turn subtitles off. Subtitle files are selected manually;
  automatic matching by filename is not currently provided.

### Appearance and settings

- Purple Galaxy, Emerald, Sunset, and Ocean Blue themes.
- Dark mode.
- Saved app preferences and local playlist/equalizer settings.

## Technology

- Flutter and Dart.
- `just_audio` for music playback and its Android equalizer support.
- `video_player` for video playback.
- `file_picker` for selecting local subtitle files through the system file
  picker.
- `local_audio_scan` for scanning device music.
- `shared_preferences` for local app settings and playlist persistence.
- Android Kotlin MediaStore integration for video discovery and thumbnails.

The app does not provide online music streaming or online subtitle search.
Video scanning and the equalizer are Android-specific. The source tree includes
other Flutter platform projects, but device media access is not implemented
uniformly across them.

## Requirements

- Flutter SDK compatible with the Dart SDK constraint in `pubspec.yaml`
  (Dart 3.9 or newer).
- Android Studio or the Android SDK and an Android device/emulator.
- For scanning personal media, run on an Android device or emulator containing
  local audio/video files and grant the requested media permissions.

## Install and run

From the project directory:

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

To select a connected Android device explicitly:

```sh
flutter devices
flutter run -d <device-id>
```

Music and video access is requested by the app when the corresponding library
is opened. Subtitle selection uses Android's system document picker and does
not require broad storage access. Choose an SRT or WebVTT file that is available
locally on the device.

## Project structure

```text
lib/
  main.dart                    App shell, music library, queue, playlists, themes
  playback_queue.dart          Queue sequence and playback ordering
  playback_request_coordinator.dart
  album_artwork_cache.dart     Artwork reuse
  video_library.dart           Video models, MediaStore channel, thumbnails
  video_player_screen.dart     Video playback controls and subtitles
  subtitle_parser.dart         SRT/WebVTT cue parsing
  equalizer_screen.dart        Android equalizer interface and settings
  equalizer_presets.dart       Equalizer preset curves
android/
  app/src/main/kotlin/...      Android MediaStore and permission integration
Assests/images/                Existing VibePlay icon artwork
test/                          Unit and widget tests
```

## Development status

VibePlay is a development prototype. The current Android Gradle configuration
uses the debug signing key for release builds and retains the starter Android
application ID `com.example.vibe_play`. Before distributing a production APK
or publishing through an app store, configure a unique application ID and a
private release signing key outside this repository. Do not commit signing
keys, passwords, or local machine configuration.

The music and video interfaces and playback features are implemented, but
device-specific permission handling, codec support, equalizer availability,
and rendering should continue to be checked on physical Android devices.

## License

VibePlay is distributed under the MIT License. See [LICENSE](LICENSE) for the
license terms.
