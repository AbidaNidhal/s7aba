import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../services/settings.dart';

enum Cue { tick, untick, complete, answer }

/// Short sound and vibration that confirm a tap. Both can be turned off, and
/// a missing audio device never breaks the tap itself.
class FeedbackPlayer {
  final Settings settings;
  FeedbackPlayer(this.settings);

  final _players = <Cue, AudioPlayer>{};

  /// Interface sounds: follow the silent switch, never pause the user's music.
  static final _context = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.assistanceSonification,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  Future<void> play(Cue cue) async {
    if (settings.vibration) {
      cue == Cue.complete ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick();
    }
    if (!settings.sounds) return;
    try {
      await playSound(cue);
    } catch (e) {
      debugPrint('sound ${cue.name}: $e');
    }
  }

  @protected
  Future<void> playSound(Cue cue) async {
    var player = _players[cue];
    if (player == null) {
      player = _players[cue] = AudioPlayer(playerId: 's7aba.${cue.name}');
      await player.setAudioContext(_context);
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setPlayerMode(PlayerMode.lowLatency);
      await player.setSource(AssetSource('sounds/${cue.name}.wav'));
    }
    await player.stop(); // restart when the same sound is still playing
    await player.resume();
  }
}
