import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import 'voice_call_state.dart';

/// عميل LiveKit للصوت فقط — مثيل واحد مع تنظيف عند مغادرة الغرفة.
class LiveKitVoiceService {
  LiveKitVoiceService._();

  static final LiveKitVoiceService instance = LiveKitVoiceService._();

  VoiceCallState _state = VoiceCallState.idle;
  Room? _room;
  EventsListener<RoomEvent>? _listener;
  int _joinGeneration = 0;
  Future<void>? _joinFuture;

  VoiceCallState get state => _state;
  bool get isInChannel =>
      _state == VoiceCallState.ringing ||
      _state == VoiceCallState.connected ||
      _state == VoiceCallState.connecting;

  void Function(VoiceCallState state)? onStateChanged;
  void Function(String remoteIdentity)? onRemoteUserJoined;
  void Function()? onRemoteUserLeft;

  Future<void> joinVoiceCall({
    required String url,
    required String token,
    required String roomName,
    required String identity,
  }) {
    final generation = ++_joinGeneration;
    final pending = _joinInternal(
      generation: generation,
      url: url,
      token: token,
      roomName: roomName,
      identity: identity,
    );
    _joinFuture = pending;
    return pending;
  }

  Future<void> _joinInternal({
    required int generation,
    required String url,
    required String token,
    required String roomName,
    required String identity,
  }) async {
    if (url.trim().isEmpty || token.trim().isEmpty || roomName.trim().isEmpty) {
      _setState(VoiceCallState.failed);
      throw StateError('LiveKit session is incomplete.');
    }

    await _disconnectRoom();
    if (generation != _joinGeneration) return;

    _setState(VoiceCallState.connecting);

    final room = Room(
      roomOptions: const RoomOptions(
        adaptiveStream: true,
        dynacast: true,
        defaultAudioCaptureOptions: AudioCaptureOptions(echoCancellation: true),
      ),
    );

    final listener = room.createListener();
    listener
      ..on<ParticipantConnectedEvent>((event) {
        if (generation != _joinGeneration) return;
        final remoteId = event.participant.identity;
        if (remoteId == identity) return;
        debugPrint('LiveKit: remote user joined $remoteId');
        _setState(VoiceCallState.connected);
        onRemoteUserJoined?.call(remoteId);
      })
      ..on<ParticipantDisconnectedEvent>((event) {
        if (generation != _joinGeneration) return;
        final remoteId = event.participant.identity;
        if (remoteId == identity) return;
        debugPrint('LiveKit: remote user left $remoteId');
        onRemoteUserLeft?.call();
        _setState(VoiceCallState.ended);
      })
      ..on<TrackSubscribedEvent>((event) {
        if (generation != _joinGeneration) return;
        if (event.track.kind != TrackType.AUDIO) return;
        debugPrint('LiveKit: remote audio subscribed');
        _setState(VoiceCallState.connected);
        onRemoteUserJoined?.call(event.participant.identity);
      })
      ..on<RoomDisconnectedEvent>((event) {
        if (generation != _joinGeneration) return;
        debugPrint('LiveKit: room disconnected ${event.reason}');
        if (_state != VoiceCallState.ended && _state != VoiceCallState.idle) {
          _setState(VoiceCallState.failed);
        }
      });

    try {
      await room.connect(
        url.trim(),
        token.trim(),
        connectOptions: const ConnectOptions(autoSubscribe: true),
      );
      if (generation != _joinGeneration) {
        await room.disconnect();
        await room.dispose();
        return;
      }

      _room = room;
      _listener = listener;

      await room.localParticipant?.setMicrophoneEnabled(true);
      if (generation != _joinGeneration) {
        await _disconnectRoom();
        return;
      }

      try {
        await AudioManager.instance.setSpeakerOutputPreferred(true);
      } catch (error) {
        debugPrint('LiveKit setSpeakerOutputPreferred: $error');
      }

      // إن وُجد مشارك مسبقاً (الطرف الآخر انضم أولاً)
      for (final participant in room.remoteParticipants.values) {
        if (participant.identity == identity) continue;
        _setState(VoiceCallState.connected);
        onRemoteUserJoined?.call(participant.identity);
        break;
      }

      if (_state == VoiceCallState.connecting) {
        _setState(VoiceCallState.ringing);
      }
      debugPrint('LiveKit: joined $roomName as $identity');
    } catch (error) {
      debugPrint('LiveKit join failed: $error');
      if (generation == _joinGeneration) {
        _setState(VoiceCallState.failed);
      }
      await _teardownRoom(room, listener);
      rethrow;
    }
  }

  Future<void> setMuted(bool muted) async {
    await _room?.localParticipant?.setMicrophoneEnabled(!muted);
  }

  Future<void> setSpeakerphone(bool enabled) async {
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(enabled);
    } catch (error) {
      debugPrint('LiveKit setSpeakerphone: $error');
    }
  }

  Future<void> leave() async {
    _joinGeneration++;
    final pendingJoin = _joinFuture;
    if (pendingJoin != null) {
      try {
        await pendingJoin;
      } catch (_) {}
    }
    await _disconnectRoom();
    _setState(VoiceCallState.idle);
  }

  Future<void> _disconnectRoom() async {
    final room = _room;
    final listener = _listener;
    _room = null;
    _listener = null;
    await _teardownRoom(room, listener);
  }

  Future<void> _teardownRoom(Room? room, EventsListener<RoomEvent>? listener) async {
    try {
      listener?.dispose();
    } catch (error) {
      debugPrint('LiveKit listener dispose: $error');
    }
    if (room == null) return;
    try {
      await room.disconnect();
    } catch (error) {
      debugPrint('LiveKit disconnect: $error');
    }
    try {
      await room.dispose();
    } catch (error) {
      debugPrint('LiveKit dispose: $error');
    }
  }

  void _setState(VoiceCallState next) {
    if (_state == next) return;
    _state = next;
    onStateChanged?.call(next);
  }
}
