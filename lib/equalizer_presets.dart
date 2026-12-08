import 'dart:math' as math;

enum EqualizerPreset {
  user('User / Custom'),
  normal('Normal'),
  rock('Rock'),
  pop('Pop'),
  classical('Classical'),
  jazz('Jazz'),
  bassBoost('Bass Boost');

  const EqualizerPreset(this.label);

  final String label;

  static EqualizerPreset fromName(String? name) {
    return EqualizerPreset.values.firstWhere(
      (preset) => preset.name == name,
      orElse: () => EqualizerPreset.normal,
    );
  }
}

class EqualizerBandSetting {
  final double frequencyHz;
  final double gainDb;

  const EqualizerBandSetting({
    required this.frequencyHz,
    required this.gainDb,
  });

  Map<String, double> toJson() => {
        'frequencyHz': frequencyHz,
        'gainDb': gainDb,
      };

  factory EqualizerBandSetting.fromJson(Map<String, dynamic> json) {
    final frequency = json['frequencyHz'];
    final gain = json['gainDb'];
    return EqualizerBandSetting(
      frequencyHz: frequency is num ? frequency.toDouble() : 0,
      gainDb: gain is num ? gain.toDouble() : 0,
    );
  }
}

const List<double> _anchorFrequenciesHz = [20, 60, 250, 1000, 4000, 16000];

const Map<EqualizerPreset, List<double>> _presetAnchorGains = {
  EqualizerPreset.normal: [0, 0, 0, 0, 0, 0],
  EqualizerPreset.rock: [3, 3, 1, -1.5, 2.5, 4],
  EqualizerPreset.pop: [0, 1.5, 3, 2, 0, 1],
  EqualizerPreset.classical: [3, 2, 0, -1, 1.5, 3],
  EqualizerPreset.jazz: [2, 1, 0.5, -1, 1.5, 2.5],
  EqualizerPreset.bassBoost: [6, 5, 3, 1, 0, 0],
};

double clampEqualizerGain(double gainDb, double minDb, double maxDb) {
  final safeMin = math.min(minDb, maxDb);
  final safeMax = math.max(minDb, maxDb);
  return gainDb.clamp(safeMin, safeMax).toDouble();
}

List<double> gainsForPreset({
  required EqualizerPreset preset,
  required List<double> centerFrequenciesHz,
  required double minDb,
  required double maxDb,
}) {
  final anchors = _presetAnchorGains[preset];
  if (anchors == null) {
    return List<double>.filled(centerFrequenciesHz.length, 0);
  }

  return centerFrequenciesHz
      .map((frequency) => clampEqualizerGain(
            _interpolateGain(frequency, _anchorFrequenciesHz, anchors),
            minDb,
            maxDb,
          ))
      .toList();
}

List<double> gainsFromSavedBands({
  required List<EqualizerBandSetting> savedBands,
  required List<double> centerFrequenciesHz,
  required double minDb,
  required double maxDb,
}) {
  final usableBands = savedBands
      .where((band) =>
          band.frequencyHz.isFinite &&
          band.frequencyHz > 0 &&
          band.gainDb.isFinite)
      .toList()
    ..sort((a, b) => a.frequencyHz.compareTo(b.frequencyHz));

  if (usableBands.isEmpty) {
    return List<double>.filled(centerFrequenciesHz.length, 0);
  }

  final frequencies = usableBands.map((band) => band.frequencyHz).toList();
  final gains = usableBands.map((band) => band.gainDb).toList();
  return centerFrequenciesHz
      .map((frequency) => clampEqualizerGain(
            _interpolateGain(frequency, frequencies, gains),
            minDb,
            maxDb,
          ))
      .toList();
}

double _interpolateGain(
  double frequencyHz,
  List<double> frequenciesHz,
  List<double> gainsDb,
) {
  if (!frequencyHz.isFinite || frequencyHz <= 0 || frequenciesHz.isEmpty) {
    return 0;
  }
  if (frequencyHz <= frequenciesHz.first) return gainsDb.first;
  if (frequencyHz >= frequenciesHz.last) return gainsDb.last;

  for (var index = 0; index < frequenciesHz.length - 1; index++) {
    final lowerFrequency = frequenciesHz[index];
    final upperFrequency = frequenciesHz[index + 1];
    if (frequencyHz > upperFrequency) continue;

    final logFrequency = math.log(frequencyHz);
    final lowerLogFrequency = math.log(lowerFrequency);
    final upperLogFrequency = math.log(upperFrequency);
    final proportion =
        (logFrequency - lowerLogFrequency) /
        (upperLogFrequency - lowerLogFrequency);
    return gainsDb[index] +
        (gainsDb[index + 1] - gainsDb[index]) * proportion;
  }
  return gainsDb.last;
}
