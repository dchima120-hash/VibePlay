/// A timed subtitle cue using the media player's elapsed time.
class SubtitleCue {
  final Duration start;
  final Duration end;
  final String text;

  const SubtitleCue({
    required this.start,
    required this.end,
    required this.text,
  });
}

/// Parses the common SubRip (.srt) and WebVTT (.vtt) cue formats.
///
/// Cue identifiers, WebVTT settings, and basic inline tags are ignored while
/// preserving the displayed text and line breaks.
List<SubtitleCue> parseSubtitleText(String source) {
  final lines = source
      .replaceFirst('\uFEFF', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');
  final timingLines = <int>[];
  final timingPattern = RegExp(r'-->');
  for (var index = 0; index < lines.length; index++) {
    if (timingPattern.hasMatch(lines[index])) timingLines.add(index);
  }

  final cues = <SubtitleCue>[];
  for (var cueIndex = 0; cueIndex < timingLines.length; cueIndex++) {
    final lineIndex = timingLines[cueIndex];
    final parts = lines[lineIndex].split('-->');
    if (parts.length != 2) continue;
    final start = _parseTimestamp(parts[0]);
    final end = _parseTimestamp(parts[1]);
    if (start == null || end == null || end <= start) continue;

    final textEnd = cueIndex + 1 < timingLines.length
        ? timingLines[cueIndex + 1]
        : lines.length;
    final textLines = <String>[];
    for (var textIndex = lineIndex + 1; textIndex < textEnd; textIndex++) {
      final line = lines[textIndex];
      if (line.trim().isEmpty) break;
      textLines.add(line);
    }
    final text = _cleanSubtitleText(textLines.join('\n'));
    if (text.isNotEmpty) {
      cues.add(SubtitleCue(start: start, end: end, text: text));
    }
  }

  if (cues.isEmpty) {
    throw const FormatException('No valid subtitle cues were found.');
  }
  cues.sort((first, second) => first.start.compareTo(second.start));
  return List.unmodifiable(cues);
}

Duration? _parseTimestamp(String source) {
  final match = RegExp(
    r'^\s*(?:(\d+):)?(\d{1,2}):(\d{2})[,.](\d{1,3})',
  ).firstMatch(source);
  if (match == null) return null;
  final hours = int.tryParse(match.group(1) ?? '0') ?? 0;
  final minutes = int.tryParse(match.group(2) ?? '') ?? 0;
  final seconds = int.tryParse(match.group(3) ?? '') ?? 0;
  final fraction = (match.group(4) ?? '').padRight(3, '0');
  final milliseconds = int.tryParse(fraction) ?? 0;
  return Duration(
    hours: hours,
    minutes: minutes,
    seconds: seconds,
    milliseconds: milliseconds,
  );
}

String _cleanSubtitleText(String text) => text
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&nbsp;', ' ')
    .trim();
