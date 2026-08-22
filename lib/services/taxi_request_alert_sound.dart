import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// رنين تنبيه طلب تكسي (ليس مكالمة هاتفية).
class TaxiRequestAlertSound {
  TaxiRequestAlertSound._();

  static final TaxiRequestAlertSound instance = TaxiRequestAlertSound._();

  static const _assetPath = 'sounds/alghaith_notify.wav';

  AudioPlayer? _player;
  bool _playing = false;
  int _generation = 0;

  bool get isPlaying => _playing;

  Future<void> start() async {
    if (_playing) return;
    final gen = ++_generation;
    _playing = true;

    try {
      final player = AudioPlayer();
      if (gen != _generation) {
        await player.dispose();
        return;
      }
      _player = player;
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(1);
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.notificationRingtone,
            audioFocus: AndroidAudioFocus.gain,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: {
              AVAudioSessionOptions.duckOthers,
            },
          ),
        ),
      );
      if (gen != _generation) {
        await player.stop();
        await player.dispose();
        if (_player == player) _player = null;
        return;
      }
      await player.play(AssetSource(_assetPath));
      if (gen != _generation) {
        await player.stop();
        await player.dispose();
        if (_player == player) {
          _player = null;
          _playing = false;
        }
      }
    } catch (error) {
      if (gen == _generation) {
        _playing = false;
        _player = null;
      }
      debugPrint('TaxiRequestAlertSound: failed — $error');
    }
  }

  Future<void> stop() async {
    _generation++;
    if (!_playing && _player == null) return;
    _playing = false;
    final player = _player;
    _player = null;
    if (player == null) return;
    try {
      await player.stop();
      await player.dispose();
    } catch (error) {
      debugPrint('TaxiRequestAlertSound: stop failed — $error');
    }
  }
}
