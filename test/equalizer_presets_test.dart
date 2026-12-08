import 'package:flutter_test/flutter_test.dart';
import 'package:vibe_play/equalizer_presets.dart';

void main() {
  group('gainsForPreset', () {
    test('Normal returns zero for every band provided by a device', () {
      final gains = gainsForPreset(
        preset: EqualizerPreset.normal,
        centerFrequenciesHz: [60, 230, 1000, 4000, 16000],
        minDb: -12,
        maxDb: 12,
      );

      expect(gains, [0, 0, 0, 0, 0]);
    });

    test('presets map onto a different number of available bands', () {
      final gains = gainsForPreset(
        preset: EqualizerPreset.bassBoost,
        centerFrequenciesHz: [80, 500, 12000],
        minDb: -10,
        maxDb: 10,
      );

      expect(gains, hasLength(3));
      expect(gains.first, greaterThan(gains.last));
    });

    test('preset gains are clamped to the device range', () {
      final gains = gainsForPreset(
        preset: EqualizerPreset.bassBoost,
        centerFrequenciesHz: [20, 60, 250, 1000, 4000, 16000],
        minDb: -3,
        maxDb: 4,
      );

      expect(gains.every((gain) => gain >= -3 && gain <= 4), isTrue);
      expect(gains.first, 4);
    });
  });

  group('gainsFromSavedBands', () {
    test('restores a saved curve on a device with different bands', () {
      final gains = gainsFromSavedBands(
        savedBands: const [
          EqualizerBandSetting(frequencyHz: 100, gainDb: 6),
          EqualizerBandSetting(frequencyHz: 10000, gainDb: -4),
        ],
        centerFrequenciesHz: [100, 1000, 10000],
        minDb: -12,
        maxDb: 12,
      );

      expect(gains, hasLength(3));
      expect(gains.first, 6);
      expect(gains.last, -4);
      expect(gains[1], lessThan(6));
      expect(gains[1], greaterThan(-4));
    });

    test('restored gains are clamped and invalid saved points are ignored', () {
      final gains = gainsFromSavedBands(
        savedBands: const [
          EqualizerBandSetting(frequencyHz: 100, gainDb: 30),
          EqualizerBandSetting(frequencyHz: 0, gainDb: 8),
          EqualizerBandSetting(frequencyHz: 10000, gainDb: -30),
        ],
        centerFrequenciesHz: [100, 10000],
        minDb: -8,
        maxDb: 8,
      );

      expect(gains, [8, -8]);
    });
  });
}
