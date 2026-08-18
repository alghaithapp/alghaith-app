import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// رنين تنبيه طلب تكسي (ليس مكالمة هاتفية).
class TaxiRequestAlertSound {
  TaxiRequestAlertSound._();

  static final TaxiRequestAlertSound instance = TaxiRequestAlertSound._();

  static const _assetPath = 'sounds/alghaith_notify.wav';

  AudioPlayer? _player;
  bool _playing = false;

  bool get isPlaying => _playing;

  Future<void> start() async {
    if (_playing) return;
    _playing = true;

    try {
      final player = AudioPlayer();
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
      await player.play(AssetSource(_assetPath));
    } catch (error) {
      _playing = false;
      _player = null;
      debugPrint('TaxiRequestAlertSound: failed — $error');
    }
  }

  Future<void> stop() async {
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
