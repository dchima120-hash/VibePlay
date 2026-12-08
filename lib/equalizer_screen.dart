import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'equalizer_presets.dart';

class EqualizerRestoration {
  final AndroidEqualizerParameters? parameters;
  final EqualizerPreset preset;
  final List<double> gains;
  final List<double> userGains;
  final bool enabled;
  final String? errorMessage;

  const EqualizerRestoration({
    required this.parameters,
    required this.preset,
    required this.gains,
    required this.userGains,
    required this.enabled,
    this.errorMessage,
  });
}

Future<EqualizerRestoration> restoreEqualizerSettings(
  AndroidEqualizer equalizer,
) async {
  Map<String, dynamic> settings = const {};
  String? errorMessage;
  try {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString('vibePlayEqualizerSettings');
    if (encoded != null) {
      final decoded = jsonDecode(encoded);
      if (decoded is Map<String, dynamic>) settings = decoded;
    }
  } catch (error) {
    debugPrint('VibePlay equalizer preferences could not be read: $error');
    errorMessage = 'Saved equalizer settings could not be read.';
  }

  AndroidEqualizerParameters parameters;
  try {
    parameters = await equalizer.parameters.timeout(
      const Duration(seconds: 5),
    );
  } catch (error) {
    return EqualizerRestoration(
      parameters: null,
      preset: EqualizerPreset.normal,
      gains: const [],
      userGains: const [],
      enabled: false,
      errorMessage: 'The equalizer could not initialize: $error',
    );
  }

  final centers = parameters.bands.map((band) => band.centerFrequency).toList();
  final preset = EqualizerPreset.fromName(settings['preset'] as String?);
  final savedGains = _readStoredBands(settings['bandGains']);
  final savedUserGains = _readStoredBands(settings['userBandGains']);
  final gains = savedGains.isNotEmpty
      ? gainsFromSavedBands(
          savedBands: savedGains,
          centerFrequenciesHz: centers,
          minDb: parameters.minDecibels,
          maxDb: parameters.maxDecibels,
        )
      : gainsForPreset(
          preset: preset == EqualizerPreset.user
              ? EqualizerPreset.normal
              : preset,
          centerFrequenciesHz: centers,
          minDb: parameters.minDecibels,
          maxDb: parameters.maxDecibels,
        );
  final userGains = savedUserGains.isEmpty
      ? List<double>.filled(centers.length, 0)
      : gainsFromSavedBands(
          savedBands: savedUserGains,
          centerFrequenciesHz: centers,
          minDb: parameters.minDecibels,
          maxDb: parameters.maxDecibels,
        );
  final enabled = settings['enabled'] == true;

  try {
    for (var index = 0; index < parameters.bands.length; index++) {
      await parameters.bands[index].setGain(gains[index]);
    }
  } catch (error) {
    debugPrint('VibePlay equalizer gains could not be restored: $error');
    errorMessage ??= 'Some saved equalizer gains could not be restored.';
  }
  try {
    await equalizer.setEnabled(enabled);
  } catch (error) {
    debugPrint('VibePlay equalizer state could not be restored: $error');
    errorMessage ??= 'The equalizer could not be enabled on this device.';
  }

  return EqualizerRestoration(
    parameters: parameters,
    preset: preset,
    gains: gains,
    userGains: userGains,
    enabled: enabled,
    errorMessage: errorMessage,
  );
}

List<EqualizerBandSetting> _readStoredBands(Object? value) {
  if (value is! List) return const [];
  return value
      .whereType<Map<String, dynamic>>()
      .map(EqualizerBandSetting.fromJson)
      .toList();
}

class EqualizerScreen extends StatefulWidget {
  final AndroidEqualizer equalizer;
  final Color accent;
  final bool hasAudioSource;

  const EqualizerScreen({
    super.key,
    required this.equalizer,
    required this.accent,
    required this.hasAudioSource,
  });

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  static const String _settingsKey = 'vibePlayEqualizerSettings';

  AndroidEqualizerParameters? _parameters;
  EqualizerPreset _selectedPreset = EqualizerPreset.normal;
  List<double> _gains = [];
  List<double> _userGains = [];
  bool _enabled = false;
  bool _isLoading = true;
  String? _errorMessage;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    if (!_isAndroid) {
      _isLoading = false;
    } else if (widget.hasAudioSource) {
      _initializeEqualizer();
    } else {
      _isLoading = false;
    }
  }

  Future<void> _initializeEqualizer() async {
    try {
      final restored = await restoreEqualizerSettings(widget.equalizer);
      if (!mounted) return;
      if (restored.parameters == null) {
        setState(() {
          _errorMessage = restored.errorMessage;
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _parameters = restored.parameters;
        _selectedPreset = restored.preset;
        _gains = restored.gains;
        _userGains = restored.userGains;
        _enabled = restored.enabled;
        _errorMessage = restored.errorMessage;
        _isLoading = false;
      });
    } catch (error, stackTrace) {
      debugPrint('VibePlay equalizer could not initialize: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'This device could not initialize its equalizer. Music playback is still available.';
      });
    }
  }

  Future<void> _setBandGains(
    AndroidEqualizerParameters parameters,
    List<double> gains,
  ) async {
    for (var index = 0; index < parameters.bands.length; index++) {
      await parameters.bands[index].setGain(gains[index]);
    }
  }

  List<EqualizerBandSetting> _settingsFor(List<double> gains) {
    final parameters = _parameters;
    if (parameters == null) return const [];
    return [
      for (var index = 0; index < parameters.bands.length; index++)
        EqualizerBandSetting(
          frequencyHz: parameters.bands[index].centerFrequency,
          gainDb: gains[index],
        ),
    ];
  }

  Future<void> _saveSettings() async {
    final settings = {
      'enabled': _enabled,
      'preset': _selectedPreset.name,
      'bandGains': _settingsFor(_gains).map((band) => band.toJson()).toList(),
      'userBandGains':
          _settingsFor(_userGains).map((band) => band.toJson()).toList(),
    };
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_settingsKey, jsonEncode(settings));
    } catch (error) {
      debugPrint('VibePlay equalizer settings could not be saved: $error');
      if (mounted) {
        setState(() {
          _errorMessage =
              'Equalizer works, but its settings could not be saved.';
        });
      }
    }
  }

  Future<void> _selectPreset(EqualizerPreset? preset) async {
    if (preset == null || _parameters == null) return;
    final parameters = _parameters!;
    final centers = parameters.bands
        .map((band) => band.centerFrequency)
        .toList();
    final gains = preset == EqualizerPreset.user
        ? _userGains
        : gainsForPreset(
            preset: preset,
            centerFrequenciesHz: centers,
            minDb: parameters.minDecibels,
            maxDb: parameters.maxDecibels,
          );

    try {
      await _setBandGains(parameters, gains);
      if (!mounted) return;
      setState(() {
        _selectedPreset = preset;
        _gains = List<double>.from(gains);
        _errorMessage = null;
      });
      await _saveSettings();
    } catch (error) {
      _showEffectError(error);
    }
  }

  Future<void> _setEnabled(bool value) async {
    try {
      await widget.equalizer.setEnabled(value);
      if (!mounted) return;
      setState(() {
        _enabled = value;
        _errorMessage = null;
      });
      await _saveSettings();
    } catch (error) {
      _showEffectError(error);
    }
  }

  void _changeBand(int index, double value) {
    final parameters = _parameters;
    if (parameters == null) return;
    final gain = clampEqualizerGain(
      value,
      parameters.minDecibels,
      parameters.maxDecibels,
    );
    setState(() {
      _gains[index] = gain;
      _userGains[index] = gain;
      _selectedPreset = EqualizerPreset.user;
    });
    unawaited(_applyBandGain(index, gain));
  }

  Future<void> _applyBandGain(int index, double gain) async {
    try {
      await _parameters!.bands[index].setGain(gain);
      if (mounted) setState(() => _errorMessage = null);
    } catch (error) {
      _showEffectError(error);
    }
  }

  Future<void> _reset() async {
    final parameters = _parameters;
    if (parameters == null) return;
    final gains = List<double>.filled(parameters.bands.length, 0);
    try {
      await _setBandGains(parameters, gains);
      if (!mounted) return;
      setState(() {
        _gains = gains;
        _userGains = List<double>.from(gains);
        _selectedPreset = EqualizerPreset.normal;
        _errorMessage = null;
      });
      await _saveSettings();
    } catch (error) {
      _showEffectError(error);
    }
  }

  void _showEffectError(Object error) {
    debugPrint('VibePlay equalizer operation failed: $error');
    if (!mounted) return;
    setState(() {
      _errorMessage =
          'The equalizer could not apply that change. Music playback can continue.';
    });
  }

  String _formatFrequency(double frequencyHz) {
    if (frequencyHz >= 1000) {
      final kilohertz = frequencyHz / 1000;
      final decimals = (kilohertz - kilohertz.round()).abs() < 0.05 ? 0 : 1;
      return '${kilohertz.toStringAsFixed(decimals)} kHz';
    }
    return '${frequencyHz.round()} Hz';
  }

  @override
  Widget build(BuildContext context) {
    final parameters = _parameters;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Equalizer'),
        actions: [
          TextButton(
            onPressed: parameters == null ? null : _reset,
            child: const Text('Reset'),
          ),
        ],
      ),
      body: SafeArea(
        child: !_isAndroid
            ? _message('Equalizer is available on Android only.')
            : !widget.hasAudioSource
                ? _message(
                    'Play a song first to load the frequency bands available on this device.',
                  )
                : _isLoading
                    ? _loading()
                    : parameters == null
                        ? _message(
                            _errorMessage ??
                                'The equalizer is unavailable on this device.',
                          )
                        : _buildControls(parameters),
      ),
    );
  }

  Widget _buildControls(AndroidEqualizerParameters parameters) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Equalizer'),
          subtitle: Text(_enabled ? 'Effect is on' : 'Effect is off'),
          value: _enabled,
          onChanged: _setEnabled,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<EqualizerPreset>(
          initialValue: _selectedPreset,
          decoration: const InputDecoration(
            labelText: 'Preset',
            border: OutlineInputBorder(),
          ),
          items: EqualizerPreset.values
              .map(
                (preset) => DropdownMenuItem(
                  value: preset,
                  child: Text(preset.label),
                ),
              )
              .toList(),
          onChanged: _selectPreset,
        ),
        const SizedBox(height: 24),
        Text(
          'Frequency bands',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          'Adjust each band within ${parameters.minDecibels.toStringAsFixed(0)} to ${parameters.maxDecibels.toStringAsFixed(0)} dB.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 12),
        for (var index = 0; index < parameters.bands.length; index++)
          _buildBandSlider(parameters, index),
        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            _errorMessage!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }

  Widget _buildBandSlider(AndroidEqualizerParameters parameters, int index) {
    final band = parameters.bands[index];
    final minDb = parameters.minDecibels;
    final maxDb = parameters.maxDecibels;
    final enabled = maxDb > minDb;
    final gain = enabled
        ? clampEqualizerGain(_gains[index], minDb, maxDb)
        : minDb;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 74,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatFrequency(band.centerFrequency),
                  maxLines: 1,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  '${_formatFrequency(band.lowerFrequency)}–'
                  '${_formatFrequency(band.upperFrequency)}',
                  maxLines: 1,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Slider(
              min: minDb,
              max: maxDb,
              value: gain,
              activeColor: widget.accent,
              onChanged: enabled ? (value) => _changeBand(index, value) : null,
              onChangeEnd: enabled ? (_) => _saveSettings() : null,
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              '${gain.toStringAsFixed(1)} dB',
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _loading() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: widget.accent),
            const SizedBox(height: 16),
            const Text(
              'Loading this device’s equalizer bands…',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(message, textAlign: TextAlign.center),
      ),
    );
  }
}
