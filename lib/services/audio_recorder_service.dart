import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// تسجيل صوتي عبر MethodChannel أصلي (بلا تبعيات خارجية).
/// أندرويد: MediaRecorder (AAC/m4a) — iOS: AVAudioRecorder (AAC/m4a).
class AudioRecorderService {
  AudioRecorderService._();

  static final AudioRecorderService instance = AudioRecorderService._();

  static const MethodChannel _channel = MethodChannel('com.alghaith.audio_recorder');

  /// يطلب إذن الميكروفون ويعيد السماح.
  Future<bool> ensurePermission() async {
    final status = await Permission.microphone.request();
    return status.isGranted || status == PermissionStatus.limited;
  }

  /// يبدأ التسجيل ويعيد مسار الملف الناتج (m4a).
  Future<String?> start() async {
    final path = await _channel.invokeMethod<String>('start');
    return (path == null || path.toString().trim().isEmpty)
        ? null
        : path.toString();
  }

  /// يوقف التسجيل ويعيد مسار الملف الناتج.
  Future<String?> stop() async {
    final path = await _channel.invokeMethod<String>('stop');
    return (path == null || path.toString().trim().isEmpty)
        ? null
        : path.toString();
  }

  /// يوقف ويلغي الملف الحالي.
  Future<bool> cancel() async {
    try {
      final ok = await _channel.invokeMethod<bool>('cancel');
      return ok == true;
    } catch (_) {
      return false;
    }
  }
}
