import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';

import '../../../models/chat_message.dart';

class ChatMessagePresenter {
  ChatMessagePresenter._();

  static bool isCall(ChatMessage message) => message.messageType == 'call';

  static bool isSystem(ChatMessage message) => message.messageType == 'system';

  static bool isSticker(ChatMessage message) => message.messageType == 'sticker';

  static bool isImage(ChatMessage message) => message.messageType == 'image';

  static bool isVoice(ChatMessage message) =>
      message.messageType == 'voice' || looksLikeVoiceContent(message.content);

  static bool isTextLike(ChatMessage message) =>
      message.messageType == 'text' ||
      message.messageType == 'sticker' ||
      isVoice(message);

  static bool looksLikeVoiceContent(String raw) {
    final content = raw.trim();
    if (content.isEmpty) return false;
    try {
      final decoded = jsonDecode(content);
      if (decoded is! Map) return false;
      if (decoded.containsKey('status') || decoded.containsKey('durationSeconds')) {
        return false;
      }
      final url = decoded['url']?.toString().trim() ?? '';
      if (url.isEmpty) return false;
      if (decoded.containsKey('duration')) return true;
      return _isAudioUrl(url);
    } catch (_) {
      return _isAudioUrl(content);
    }
  }

  static bool _isAudioUrl(String value) {
    final lower = value.toLowerCase();
    if (!(lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('/') ||
        lower.startsWith('file:'))) {
      return false;
    }
    return lower.contains('.m4a') ||
        lower.contains('.aac') ||
        lower.contains('.mp3') ||
        lower.contains('.wav') ||
        lower.contains('.ogg');
  }

  static Map<String, dynamic>? voicePayload(ChatMessage message) {
    if (!isVoice(message)) return null;
    try {
      final decoded = jsonDecode(message.content);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    final url = message.content.trim();
    return url.isEmpty ? null : {'url': url, 'duration': 0};
  }

  static Source? voiceSource(ChatMessage message) {
    final data = voicePayload(message);
    final url = (data?['url'] ?? '').toString().trim();
    if (url.isEmpty) return null;
    if (url.startsWith('/') || url.startsWith('file:')) {
      final path = url.startsWith('file:') ? Uri.parse(url).toFilePath() : url;
      if (!File(path).existsSync()) return null;
      return DeviceFileSource(path);
    }
    final lower = url.toLowerCase();
    final mime = lower.contains('.mp3')
        ? 'audio/mpeg'
        : lower.contains('.wav')
            ? 'audio/wav'
            : lower.contains('.ogg')
                ? 'audio/ogg'
                : 'audio/mp4';
    return UrlSource(url, mimeType: mime);
  }

  static String voiceLabel(ChatMessage message) {
    final data = voicePayload(message);
    final seconds = int.tryParse('${data?['duration'] ?? 0}') ?? 0;
    if (seconds <= 0) return 'رسالة صوتية';
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return minutes > 0
        ? 'رسالة صوتية · $minutes:${secs.toString().padLeft(2, '0')}'
        : 'رسالة صوتية · $secs ث';
  }

  static Map<String, dynamic>? callPayload(ChatMessage message) {
    if (!isCall(message)) return null;
    try {
      final decoded = jsonDecode(message.content);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return null;
  }

  static String callLabel(ChatMessage message, {required bool isMine}) {
    final data = callPayload(message);
    if (data == null) return 'مكالمة صوتية';

    final status = data['status']?.toString() ?? 'ended';
    final duration = int.tryParse('${data['durationSeconds'] ?? 0}') ?? 0;
    final durationText = duration > 0 ? ' · ${_formatDuration(duration)}' : '';

    if (isMine) {
      switch (status) {
        case 'missed':
        case 'no_answer':
          return 'مكالمة صادرة · لم يرد';
        case 'failed':
          return 'مكالمة صادرة · فشل الاتصال';
        default:
          return 'مكالمة صادرة$durationText';
      }
    }

    switch (status) {
      case 'missed':
      case 'no_answer':
        return 'مكالمة فائتة';
      case 'failed':
        return 'مكالمة واردة · فشل الاتصال';
      default:
        return 'مكالمة واردة$durationText';
    }
  }

  static String inboxPreview(ChatMessage message) {
    if (isSystem(message)) return message.content;
    if (isSticker(message)) return 'ملصق';
    if (isImage(message)) return 'صورة';
    if (isVoice(message)) return '🎤 رسالة صوتية';
    if (isCall(message)) {
      return callLabel(message, isMine: false).replaceAll('واردة', 'صوتية');
    }
    return message.content;
  }

  static String _formatDuration(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final minutes = safe ~/ 60;
    final seconds = safe % 60;
    if (minutes <= 0) return '$seconds ث';
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
