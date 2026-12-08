import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'video_library.dart';
import 'subtitle_parser.dart';

enum _VideoAppearance { standard, grayscale, sepia, blur }

enum _VideoRatio { fit, fill, original, stretch, widescreen, classic }

enum _VideoMenuAction { subtitles }

class VideoPlayerScreen extends StatefulWidget {
  final VideoFile video;

  const VideoPlayerScreen({super.key, required this.video});

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  static const _controlsDelay = Duration(seconds: 3);
  static const _seekStep = Duration(seconds: 10);

  late final VideoPlayerController _controller;
  Timer? _controlsTimer;
  Object? _initializationError;
  bool _showControls = true;
  bool _isFullscreen = false;
  Duration? _dragPosition;
  List<SubtitleCue> _subtitleCues = const [];
  String? _subtitleFileName;
  double _subtitleFontSize = 20;
  Color _subtitleColor = Colors.white;
  double _lastAudibleVolume = 0.5;
  _VideoAppearance _appearance = _VideoAppearance.standard;
  _VideoRatio _ratio = _VideoRatio.fit;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.contentUri(Uri.parse(widget.video.uri));
    _controller.addListener(_handlePlayerUpdate);
    _initializeAndPlay();
    _scheduleControlsHide();
  }

  Future<void> _initializeAndPlay() async {
    try {
      await _controller.initialize();
      if (!mounted) return;
      setState(() {});
      await _controller.play();
    } catch (error) {
      if (mounted) setState(() => _initializationError = error);
    }
  }

  void _handlePlayerUpdate() {
    if (mounted) setState(() {});
  }

  void _scheduleControlsHide() {
    _controlsTimer?.cancel();
    if (!_showControls) {
      return;
    }
    _controlsTimer = Timer(_controlsDelay, () {
      if (mounted && _dragPosition == null) {
        setState(() => _showControls = false);
      }
    });
  }

  void _showControlsAgain() {
    if (!_showControls) setState(() => _showControls = true);
    _scheduleControlsHide();
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    _scheduleControlsHide();
  }

  Future<void> _toggleFullscreen() async {
    final enterFullscreen = !_isFullscreen;
    setState(() {
      _isFullscreen = enterFullscreen;
      _showControls = true;
    });
    if (enterFullscreen) {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(const []);
    }
    if (mounted) _scheduleControlsHide();
  }

  Future<void> _seekBy(Duration amount) async {
    _showControlsAgain();
    final value = _controller.value;
    final duration = value.duration;
    if (!value.isInitialized || duration <= Duration.zero) return;
    final target = value.position + amount;
    await _controller.seekTo(
      target < Duration.zero
          ? Duration.zero
          : (target > duration ? duration : target),
    );
  }

  Future<void> _togglePlayback() async {
    _showControlsAgain();
    if (!_controller.value.isInitialized) return;
    if (_controller.value.isPlaying) {
      await _controller.pause();
    } else {
      await _controller.play();
    }
  }

  Future<void> _changeVolume(double change) async {
    _showControlsAgain();
    if (!_controller.value.isInitialized) return;
    final nextVolume = (_controller.value.volume + change).clamp(0.0, 1.0);
    if (nextVolume > 0) _lastAudibleVolume = nextVolume;
    await _controller.setVolume(nextVolume);
  }

  Future<void> _toggleMute() async {
    _showControlsAgain();
    if (!_controller.value.isInitialized) return;
    if (_controller.value.volume > 0) {
      _lastAudibleVolume = _controller.value.volume;
      await _controller.setVolume(0);
    } else {
      await _controller.setVolume(_lastAudibleVolume.clamp(0.1, 1.0));
    }
  }

  Future<void> _pickSubtitleFile() async {
    _showControlsAgain();
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['srt', 'vtt'],
        withData: true,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.single;
      final extension = file.extension?.toLowerCase();
      if (extension != 'srt' && extension != 'vtt') {
        throw const FormatException('Choose an .srt or .vtt subtitle file.');
      }
      if (file.size > 10 * 1024 * 1024) {
        throw const FormatException('Subtitle files must be 10 MB or smaller.');
      }
      final bytes = file.bytes;
      if (bytes == null) {
        throw const FormatException(
          'The selected subtitle file could not be read.',
        );
      }
      final cues = parseSubtitleText(utf8.decode(bytes, allowMalformed: true));
      if (!mounted) return;
      setState(() {
        _subtitleCues = cues;
        _subtitleFileName = file.name;
      });
    } catch (error) {
      if (!mounted) return;
      final message = error is FormatException
          ? error.message
          : 'Could not open that subtitle file.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message.toString())));
    }
  }

  String? _subtitleAt(Duration position) {
    var low = 0;
    var high = _subtitleCues.length - 1;
    var candidate = -1;
    while (low <= high) {
      final middle = (low + high) ~/ 2;
      if (_subtitleCues[middle].start <= position) {
        candidate = middle;
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    for (var index = candidate; index >= 0; index--) {
      final cue = _subtitleCues[index];
      if (cue.end > position) return cue.text;
      if (index < candidate && cue.end <= position) break;
    }
    return null;
  }

  Future<void> _showSubtitleSettings() async {
    _showControlsAgain();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Subtitles',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  _subtitleFileName ?? 'No subtitle file selected',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () async {
                        await _pickSubtitleFile();
                        if (context.mounted) setSheetState(() {});
                      },
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Choose .srt / .vtt'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _subtitleCues.isEmpty
                          ? null
                          : () {
                              setState(() {
                                _subtitleCues = const [];
                                _subtitleFileName = null;
                              });
                              setSheetState(() {});
                            },
                      icon: const Icon(Icons.subtitles_off),
                      label: const Text('Turn off'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(child: Text('Subtitle text size')),
                    IconButton(
                      tooltip: 'Decrease subtitle size',
                      onPressed: _subtitleFontSize <= 14
                          ? null
                          : () => setState(() {
                              _subtitleFontSize -= 2;
                              setSheetState(() {});
                            }),
                      icon: const Icon(Icons.remove),
                    ),
                    Text('${_subtitleFontSize.round()} px'),
                    IconButton(
                      tooltip: 'Increase subtitle size',
                      onPressed: _subtitleFontSize >= 32
                          ? null
                          : () => setState(() {
                              _subtitleFontSize += 2;
                              setSheetState(() {});
                            }),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('Subtitle text colour'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    _subtitleColorChoice('White', Colors.white, setSheetState),
                    _subtitleColorChoice(
                      'Yellow',
                      Colors.yellow,
                      setSheetState,
                    ),
                    _subtitleColorChoice(
                      'Cyan',
                      Colors.cyanAccent,
                      setSheetState,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    _showControlsAgain();
  }

  Widget _subtitleColorChoice(
    String label,
    Color color,
    StateSetter setSheetState,
  ) => ChoiceChip(
    label: Text(label),
    selected: _subtitleColor == color,
    avatar: CircleAvatar(backgroundColor: color, radius: 7),
    onSelected: (_) {
      setState(() => _subtitleColor = color);
      setSheetState(() {});
    },
  );

  String _formatDuration(Duration duration) {
    final safeDuration = duration < Duration.zero ? Duration.zero : duration;
    final hours = safeDuration.inHours;
    final minutes = safeDuration.inMinutes
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    final seconds = safeDuration.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  ColorFilter? get _colorFilter {
    switch (_appearance) {
      case _VideoAppearance.standard:
      case _VideoAppearance.blur:
        return null;
      case _VideoAppearance.grayscale:
        return const ColorFilter.matrix([
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]);
      case _VideoAppearance.sepia:
        return const ColorFilter.matrix([
          0.393,
          0.769,
          0.189,
          0,
          0,
          0.349,
          0.686,
          0.168,
          0,
          0,
          0.272,
          0.534,
          0.131,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]);
    }
  }

  Widget _buildVideoSurface(VideoPlayerValue value) {
    final videoRatio = value.aspectRatio > 0 ? value.aspectRatio : 16 / 9;
    Widget video = VideoPlayer(_controller);
    final filter = _colorFilter;
    if (filter != null) {
      video = ColorFiltered(colorFilter: filter, child: video);
    }
    if (_appearance == _VideoAppearance.blur) {
      video = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: video,
      );
    }

    switch (_ratio) {
      case _VideoRatio.fit:
        return Center(
          child: AspectRatio(aspectRatio: videoRatio, child: video),
        );
      case _VideoRatio.fill:
        return ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: value.size.width,
              height: value.size.height,
              child: video,
            ),
          ),
        );
      case _VideoRatio.original:
        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: value.size.width,
              height: value.size.height,
              child: video,
            ),
          ),
        );
      case _VideoRatio.stretch:
        return SizedBox.expand(child: video);
      case _VideoRatio.widescreen:
        return Center(
          child: AspectRatio(aspectRatio: 16 / 9, child: video),
        );
      case _VideoRatio.classic:
        return Center(
          child: AspectRatio(aspectRatio: 4 / 3, child: video),
        );
    }
  }

  Widget _buildSettingsMenu() {
    return PopupMenuButton<Object>(
      tooltip: 'Video settings',
      icon: const Icon(Icons.more_vert, color: Colors.white),
      onOpened: _showControlsAgain,
      onSelected: (selection) {
        _showControlsAgain();
        if (selection == _VideoMenuAction.subtitles) {
          _showSubtitleSettings();
          return;
        }
        setState(() {
          if (selection is _VideoAppearance) _appearance = selection;
          if (selection is _VideoRatio) _ratio = selection;
        });
      },
      itemBuilder: (context) => [
        const PopupMenuItem<Object>(enabled: false, child: Text('Appearance')),
        ..._VideoAppearance.values.map(
          (appearance) => CheckedPopupMenuItem<Object>(
            value: appearance,
            checked: _appearance == appearance,
            child: Text(switch (appearance) {
              _VideoAppearance.standard => 'Standard',
              _VideoAppearance.grayscale => 'Grayscale',
              _VideoAppearance.sepia => 'Sepia',
              _VideoAppearance.blur => 'Blur',
            }),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<Object>(
          enabled: false,
          child: Text('Screen ratio'),
        ),
        ..._VideoRatio.values.map(
          (ratio) => CheckedPopupMenuItem<Object>(
            value: ratio,
            checked: _ratio == ratio,
            child: Text(switch (ratio) {
              _VideoRatio.fit => 'Fit',
              _VideoRatio.fill => 'Fill',
              _VideoRatio.original => 'Original',
              _VideoRatio.stretch => 'Stretch',
              _VideoRatio.widescreen => '16:9 widescreen',
              _VideoRatio.classic => '4:3',
            }),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<Object>(
          value: _VideoMenuAction.subtitles,
          child: Row(
            children: [
              Icon(Icons.subtitles_outlined),
              SizedBox(width: 12),
              Text('Subtitles…'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildControls(VideoPlayerValue value) {
    final duration = value.duration > Duration.zero
        ? value.duration
        : Duration.zero;
    final position = _dragPosition ?? value.position;
    final clampedPosition = position > duration ? duration : position;
    final remaining = duration - clampedPosition;

    return IgnorePointer(
      ignoring: !_showControls,
      child: AnimatedOpacity(
        opacity: _showControls ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Back to videos',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
                Expanded(
                  child: Text(
                    widget.video.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _buildSettingsMenu(),
              ],
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.05),
                    Colors.black.withValues(alpha: 0.82),
                  ],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: Text(
                          _formatDuration(clampedPosition),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.left,
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          min: 0,
                          max: duration.inMilliseconds > 0
                              ? duration.inMilliseconds.toDouble()
                              : 1,
                          value: duration.inMilliseconds > 0
                              ? clampedPosition.inMilliseconds
                                    .clamp(0, duration.inMilliseconds)
                                    .toDouble()
                              : 0,
                          onChangeStart: (_) {
                            setState(() => _dragPosition = value.position);
                            _showControlsAgain();
                          },
                          onChanged: duration > Duration.zero
                              ? (milliseconds) {
                                  setState(() {
                                    _dragPosition = Duration(
                                      milliseconds: milliseconds.round(),
                                    );
                                  });
                                  _showControlsAgain();
                                }
                              : null,
                          onChangeEnd: duration > Duration.zero
                              ? (milliseconds) async {
                                  final target = Duration(
                                    milliseconds: milliseconds.round(),
                                  );
                                  setState(() => _dragPosition = null);
                                  await _controller.seekTo(target);
                                  _scheduleControlsHide();
                                }
                              : null,
                        ),
                      ),
                      SizedBox(
                        width: 52,
                        child: Text(
                          '-${_formatDuration(remaining)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Decrease volume',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _changeVolume(-0.1),
                        icon: const Icon(
                          Icons.volume_down,
                          color: Colors.white,
                        ),
                      ),
                      Expanded(
                        child: Slider(
                          min: 0,
                          max: 1,
                          value: value.volume.clamp(0.0, 1.0),
                          onChangeStart: (_) => _showControlsAgain(),
                          onChanged: (volume) {
                            _showControlsAgain();
                            if (volume > 0) _lastAudibleVolume = volume;
                            _controller.setVolume(volume);
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: 'Increase volume',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _changeVolume(0.1),
                        icon: const Icon(Icons.volume_up, color: Colors.white),
                      ),
                      IconButton(
                        tooltip: value.volume == 0 ? 'Unmute' : 'Mute',
                        visualDensity: VisualDensity.compact,
                        onPressed: _toggleMute,
                        icon: Icon(
                          value.volume == 0
                              ? Icons.volume_off
                              : Icons.volume_mute,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(
                        width: 38,
                        child: Text(
                          '${(value.volume * 100).round()}%',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Back 10 seconds',
                        onPressed: () => _seekBy(-_seekStep),
                        icon: const Icon(
                          Icons.replay_10,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton.filled(
                        tooltip: value.isPlaying ? 'Pause' : 'Play',
                        onPressed: _togglePlayback,
                        iconSize: 32,
                        icon: Icon(
                          value.isPlaying ? Icons.pause : Icons.play_arrow,
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton(
                        tooltip: 'Forward 10 seconds',
                        onPressed: () => _seekBy(_seekStep),
                        icon: const Icon(
                          Icons.forward_10,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                      const SizedBox(width: 16),
                      IconButton(
                        tooltip: _isFullscreen
                            ? 'Exit fullscreen'
                            : 'Fullscreen',
                        onPressed: _toggleFullscreen,
                        icon: Icon(
                          _isFullscreen
                              ? Icons.fullscreen_exit
                              : Icons.fullscreen,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    _controller.removeListener(_handlePlayerUpdate);
    _controller.dispose();
    if (_isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(const []);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _controller.value;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _isFullscreen ? null : AppBar(title: Text(widget.video.title)),
      body: _initializationError != null || value.hasError
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'This video could not be played. ${value.errorDescription ?? ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            )
          : !value.isInitialized
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              top: !_isFullscreen,
              bottom: !_isFullscreen,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final subtitle = _subtitleAt(value.position);
                  final subtitleBottom = constraints.maxHeight < 420
                      ? 142.0
                      : 182.0;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggleControls,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _buildVideoSurface(value),
                        if (subtitle != null)
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: _showControls ? subtitleBottom : 28,
                            child: IgnorePointer(
                              child: Center(
                                child: Container(
                                  constraints: const BoxConstraints(
                                    maxWidth: 720,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    subtitle,
                                    textAlign: TextAlign.center,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _subtitleColor,
                                      fontSize: _subtitleFontSize,
                                      fontWeight: FontWeight.w600,
                                      height: 1.15,
                                      shadows: const [
                                        Shadow(
                                          color: Colors.black,
                                          blurRadius: 3,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        _buildControls(value),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }
}
