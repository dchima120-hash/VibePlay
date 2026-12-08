import 'dart:collection';

import 'package:flutter/services.dart';

class VideoFile {
  final String id;
  final String uri;
  final String title;
  final int durationMilliseconds;
  final int sizeBytes;
  final String relativePath;
  final String mimeType;
  final int dateAddedSeconds;
  final String folder;

  const VideoFile({
    required this.id,
    required this.uri,
    required this.title,
    required this.durationMilliseconds,
    required this.sizeBytes,
    required this.relativePath,
    required this.mimeType,
    required this.dateAddedSeconds,
    required this.folder,
  });

  factory VideoFile.fromMap(Map<Object?, Object?> values) {
    final path = values['relativePath'] as String? ?? '';
    final displayName = values['displayName'] as String? ?? '';
    final rawTitle = values['title'] as String? ?? '';
    final title = rawTitle.trim().isNotEmpty
        ? rawTitle.trim()
        : _titleFromDisplayName(displayName);
    return VideoFile(
      id: values['id']?.toString() ?? '',
      uri: values['uri'] as String? ?? '',
      title: title.isEmpty ? 'Unknown video' : title,
      durationMilliseconds: _asInt(values['duration']),
      sizeBytes: _asInt(values['size']),
      relativePath: path,
      mimeType: values['mimeType'] as String? ?? 'video/*',
      dateAddedSeconds: _asInt(values['dateAdded']),
      folder: videoFolderForPath(path),
    );
  }

  static int _asInt(Object? value) => value is num ? value.toInt() : 0;

  static String _titleFromDisplayName(String name) {
    final trimmed = name.trim();
    final dot = trimmed.lastIndexOf('.');
    return dot > 0 ? trimmed.substring(0, dot) : trimmed;
  }
}

String videoFolderForPath(String path) {
  final normalizedPath = path.toLowerCase().replaceAll('\\', '/');
  if (normalizedPath.contains('whatsapp')) return 'WhatsApp';
  if (normalizedPath.contains('instagram')) return 'Instagram';
  if (normalizedPath.contains('facebook')) return 'Facebook';
  if (normalizedPath.split('/').any((part) => part.contains('download'))) {
    return 'Downloads';
  }
  if (normalizedPath.split('/').any((part) => part == 'camera')) {
    return 'Camera';
  }
  return 'Other';
}

class AndroidVideoLibrary {
  static const MethodChannel _channel = MethodChannel(
    'com.example.vibe_play/video',
  );
  static const int _maxThumbnailCacheEntries = 160;

  final LinkedHashMap<String, Future<Uint8List?>> _thumbnailCache =
      LinkedHashMap<String, Future<Uint8List?>>();

  Future<String> requestPermission() async {
    return await _channel.invokeMethod<String>('requestPermission') ?? 'denied';
  }

  Future<void> openAppSettings() async {
    await _channel.invokeMethod<void>('openAppSettings');
  }

  Future<List<VideoFile>> scanVideos() async {
    const pageSize = 200;
    final videos = <VideoFile>[];
    var offset = 0;
    while (true) {
      final page = await _channel.invokeListMethod<Object?>('scanVideos', {
        'offset': offset,
        'limit': pageSize,
      });
      final values = page ?? const <Object?>[];
      final parsedVideos = values
          .whereType<Map<Object?, Object?>>()
          .map(VideoFile.fromMap)
          .toList();
      final videosWithUris = parsedVideos
          .where((video) => video.uri.isNotEmpty)
          .toList();
      videos.addAll(videosWithUris);
      if (values.length < pageSize) break;
      offset += values.length;
    }
    return videos;
  }

  Future<Uint8List?> thumbnail(VideoFile video) {
    final key = video.id;
    final cached = _thumbnailCache.remove(key);
    if (cached != null) {
      _thumbnailCache[key] = cached;
      return cached;
    }

    final future = _channel.invokeMethod<Uint8List>('getThumbnail', {
      'id': video.id,
      'uri': video.uri,
    });
    _thumbnailCache[key] = future;
    if (_thumbnailCache.length > _maxThumbnailCacheEntries) {
      _thumbnailCache.remove(_thumbnailCache.keys.first);
    }
    return future;
  }
}
