import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Short sound effects + haptics. Sounds live in assets/sounds/*.wav
/// (made by _tools/make-sounds.js).
class Sfx {
  Sfx._();
  static final Sfx instance = Sfx._();

  static const _names = ['tap', 'bounce', 'pass1', 'pass2', 'pass3', 'pass4', 'pass5', 'smash', 'die', 'win'];

  final Map<String, AudioPool> _pools = {};
  final ValueNotifier<bool> enabled = ValueNotifier(true);

  /// Tests turn this off so no audio plugin is touched.
  static bool disabled = false;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    enabled.value = prefs.getBool('sound') ?? true;
    if (disabled) return;
    try {
      // Let the player's own music keep playing under the game sounds.
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(
          focus: AudioContextConfigFocus.mixWithOthers,
        ).build(),
      );
    } catch (_) {}
    for (final n in _names) {
      try {
        _pools[n] = await AudioPool.create(
          source: AssetSource('sounds/$n.wav'),
          maxPlayers: 3,
        );
      } catch (_) {
        // A missing sound should never break the game.
      }
    }
  }

  Future<void> toggle() async {
    enabled.value = !enabled.value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sound', enabled.value);
    if (enabled.value) play('tap');
  }

  void play(String name, {double volume = 1}) {
    if (!enabled.value || disabled) return;
    _pools[name]?.start(volume: volume).catchError((_) => () async {});
  }

  void haptic([HapticKind kind = HapticKind.light]) {
    if (!enabled.value || disabled || kIsWeb) return;
    switch (kind) {
      case HapticKind.light:
        HapticFeedback.lightImpact();
      case HapticKind.medium:
        HapticFeedback.mediumImpact();
      case HapticKind.heavy:
        HapticFeedback.heavyImpact();
    }
  }
}

enum HapticKind { light, medium, heavy }
