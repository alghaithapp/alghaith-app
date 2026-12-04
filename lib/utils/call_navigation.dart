import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/config/app_flavor.dart';
import '../core/theme/app_colors.dart';
import '../modules/notifications/screens/incoming_call_screen.dart';
import '../modules/notifications/services/push_notification_inbox.dart';
import '../services/incoming_call_ringtone.dart';
import '../modules/notifications/services/push_notification_service.dart';
import '../services/voice_call_service.dart';
import '../modules/chat/services/chat_thread_refresh.dart';
import '../services/livekit_voice_service.dart';
import '../services/voice_call_state.dart';
import '../services/zego_voice_service.dart';
import '../utils/guest_gate.dart';
import '../utils/merchant_profile_fields.dart';
import '../utils/store_chat_thread.dart';

/// فتح مكالمة صوتية داخلية عبر LiveKit (Zego احتياطي حسب إعداد الخادم).
class CallNavigation {
  CallNavigation._();

  static bool _incomingCallVisible = false;
  static String? _visibleCallLogId;
  static String? _visibleChannelName;
  static String? _visibleThreadId;

  /// تطبيق الكابتن بلا مكالمات داخلية (لا صلاحية ميكروفون) — الاتصال برقم الهاتف فقط.
  static bool get isAvailable => !AppFlavor.isCaptain;

  static void _showUnavailable(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'المكالمة الداخلية غير متاحة في تطبيق الكابتن — استخدم الاتصال الهاتفي.',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
      ),
    );
  }

  static Future<void> openOutgoing(
    BuildContext context, {
    required String threadType,
    required String threadId,
    required String otherPartyName,
    String? receiverPhone,
    String? callerName,
    Map<String, dynamic>? merchantProfile,
  }) async {
    if (!isAvailable) {
      _showUnavailable(context);
      return;
    }
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لإجراء مكالمة داخل التطبيق.',
    )) {
      return;
    }
    if (!context.mounted) return;

    final blocked =
        MerchantProfileFields.callsUnavailableMessageAr(merchantProfile);
    if (blocked != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            blocked,
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    final micGranted = await _ensureCallPermissions(context);
    if (!micGranted || !context.mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VoiceCallScreen(
          threadType: threadType,
          threadId: threadId,
          otherPartyName: otherPartyName,
          receiverPhone: receiverPhone,
          callerName: callerName,
          isIncoming: false,
        ),
      ),
    );
  }

  static Future<void> openIncoming(
    BuildContext context, {
    required String threadType,
    required String threadId,
    required String otherPartyName,
    String? channelName,
    String? otherPartyPhone,
    String? callLogId,
  }) async {
    if (!isAvailable) return;
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك للرد على المكالمة.',
    )) {
      return;
    }
    if (!context.mounted) return;

    final micGranted = await _ensureCallPermissions(context);
    if (!micGranted || !context.mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VoiceCallScreen(
          threadType: threadType,
          threadId: threadId,
          otherPartyName: otherPartyName,
          channelName: channelName,
          otherPartyPhone: otherPartyPhone,
          callLogId: callLogId,
          isIncoming: true,
        ),
      ),
    );
  }

  static void _dismissIncomingCall() {
    final nav = PushNotificationService.rootNavigatorKey?.currentState;
    if (nav == null || !nav.mounted) return;
    nav.pop();
  }

  static Future<void> handlePushData(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final eventKey = data['eventKey']?.toString() ?? '';
    if (eventKey == 'call:cancelled') {
      final threadId = data['threadId']?.toString().trim();
      final callLogId = data['callLogId']?.toString().trim();
      final channelName = data['channelName']?.toString().trim();
      await PushNotificationInbox.dismissIncomingCallNotification(
        threadId: threadId,
        channelName: channelName,
        callLogId: callLogId,
      );
      final bool matchesVisibleCall;
      if (!_incomingCallVisible) {
        matchesVisibleCall = false;
      } else if (callLogId?.isNotEmpty == true) {
        matchesVisibleCall = callLogId == _visibleCallLogId;
      } else if (channelName?.isNotEmpty == true) {
        matchesVisibleCall = channelName == _visibleChannelName;
      } else {
        matchesVisibleCall =
            threadId?.isNotEmpty == true && threadId == _visibleThreadId;
      }
      if (matchesVisibleCall) {
        _incomingCallVisible = false;
        await IncomingCallRingtone.instance.stop();
        _dismissIncomingCall();
      }
      return;
    }
    if (eventKey != 'call:incoming') return;
    if (!isAvailable) return;
    if (_incomingCallVisible) return;

    final threadType = data['threadType']?.toString() ?? 'order';
    final threadId = data['threadId']?.toString() ?? '';
    if (threadId.isEmpty) return;

    final callerName = data['callerName']?.toString().trim();
    final channelName = data['channelName']?.toString().trim();
    final callerPhone = data['callerPhone']?.toString().trim();
    final callLogId = data['callLogId']?.toString().trim();
    if (callLogId?.isNotEmpty == true) {
      try {
        final status =
            await VoiceCallService.fetchCallStatus(callLogId: callLogId!);
        if (status?['status']?.toString() != 'ringing') {
          await PushNotificationInbox.dismissIncomingCallNotification(
            threadId: threadId,
            channelName: channelName,
            callLogId: callLogId,
          );
          return;
        }
      } catch (_) {
        // عند تعذر التحقق مؤقتاً، اسمح بمسار الرنين بدلاً من إسقاط مكالمة صحيحة.
      }
    }

    _incomingCallVisible = true;
    _visibleCallLogId = callLogId;
    _visibleChannelName = channelName;
    _visibleThreadId = threadId;
    bool accepted = false;
    try {
      await IncomingCallRingtone.instance.start();
      final result = await Navigator.of(context, rootNavigator: true).push<bool>(
        PageRouteBuilder<bool>(
          opaque: true,
          fullscreenDialog: true,
          pageBuilder: (_, __, ___) => IncomingCallScreen(
            callerName: callerName?.isNotEmpty == true ? callerName! : 'متصل',
            threadType: threadType,
            threadId: threadId,
            channelName: channelName,
            callerPhone: callerPhone,
            callLogId: callLogId?.isNotEmpty == true ? callLogId : null,
          ),
          transitionsBuilder: (_, animation, __, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );
      accepted = result == true;
    } finally {
      _incomingCallVisible = false;
      _visibleCallLogId = null;
      _visibleChannelName = null;
      _visibleThreadId = null;
      await IncomingCallRingtone.instance.stop();
    }

    if (!accepted || !context.mounted) return;
    await openIncoming(
      context,
      threadType: threadType,
      threadId: threadId,
      otherPartyName: callerName?.isNotEmpty == true ? callerName! : 'متصل',
      channelName: channelName,
      otherPartyPhone: callerPhone,
      callLogId: callLogId,
    );
  }

  static Future<bool> _ensureCallPermissions(BuildContext context) async {
    var micStatus = await Permission.microphone.status;
    if (!micStatus.isGranted) {
      micStatus = await Permission.microphone.request();
    }
    if (!micStatus.isGranted) {
      if (!context.mounted) return false;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text(
            'إذن الميكروفون',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          ),
          content: const Text(
            'يلزم السماح بالوصول إلى الميكروفون لإجراء المكالمات داخل التطبيق.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('حسناً', style: TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        ),
      );
      return false;
    }

    if (!kIsWeb && Platform.isAndroid) {
      final btStatus = await Permission.bluetoothConnect.status;
      if (!btStatus.isGranted && !btStatus.isLimited) {
        await Permission.bluetoothConnect.request();
      }
    }

    return true;
  }

  static Future<void> openOrderCall(
    BuildContext context, {
    required String orderId,
    required String otherPartyName,
    required String receiverPhone,
    String? callerName,
  }) {
    return openOutgoing(
      context,
      threadType: 'order',
      threadId: orderId,
      otherPartyName: otherPartyName,
      receiverPhone: receiverPhone,
      callerName: callerName,
    );
  }

  static Future<void> openTaxiCall(
    BuildContext context, {
    required String requestId,
    required String otherPartyName,
    required String receiverPhone,
    String? callerName,
  }) {
    return openOutgoing(
      context,
      threadType: 'taxi',
      threadId: requestId,
      otherPartyName: otherPartyName,
      receiverPhone: receiverPhone,
      callerName: callerName,
    );
  }

  static Future<void> openStoreCall(
    BuildContext context, {
    required String merchantPhone,
    required String storeName,
    String? callerName,
    Map<String, dynamic>? merchantProfile,
  }) {
    final phone = merchantPhone.trim();
    final threadId = StoreChatThread.buildId(
      phone,
      merchantProfile: merchantProfile,
    );
    return openOutgoing(
      context,
      threadType: 'store',
      threadId: threadId,
      otherPartyName: storeName,
      receiverPhone: phone,
      callerName: callerName,
      merchantProfile: merchantProfile,
    );
  }
}

class VoiceCallScreen extends StatefulWidget {
  final String threadType;
  final String threadId;
  final String otherPartyName;
  final String? receiverPhone;
  final String? callerName;
  final String? channelName;
  final String? otherPartyPhone;
  final String? callLogId;
  final bool isIncoming;

  const VoiceCallScreen({
    super.key,
    required this.threadType,
    required this.threadId,
    required this.otherPartyName,
    this.receiverPhone,
    this.callerName,
    this.channelName,
    this.otherPartyPhone,
    this.callLogId,
    this.isIncoming = false,
  });

  @override
  State<VoiceCallScreen> createState() => _VoiceCallScreenState();
}

class _VoiceCallScreenState extends State<VoiceCallScreen> {
  final ZegoVoiceService _zego = ZegoVoiceService.instance;
  final LiveKitVoiceService _liveKit = LiveKitVoiceService.instance;
  String _provider = 'livekit';
  bool _muted = false;
  bool _speaker = true;
  String _statusText = 'جاري الاتصال...';
  String? _errorText;
  String? _callLogId;
  String? _channelName;
  DateTime? _startedAt;
  DateTime? _connectedAt;
  bool _logFinalized = false;
  bool _wasConnected = false;
  bool _remoteAnswered = false;
  bool _rejectHandled = false;
  bool _disposing = false;
  Future<void>? _startCallFuture;
  Timer? _uiTimer;
  Timer? _statusPollTimer;

  VoiceCallState get _callState =>
      _provider == 'livekit' ? _liveKit.state : _zego.state;

  @override
  void initState() {
    super.initState();
    _startedAt = DateTime.now();
    _callLogId = widget.callLogId;
    _bindVoiceCallbacks();
    _uiTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    if (!widget.isIncoming) {
      _startCallStatusPolling();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startCallFuture = _startCall();
    });
  }

  void _bindVoiceCallbacks() {
    void onState(VoiceCallState state) => _onCallStateChanged(state);
    void onRemoteJoined(String _) => _markRemoteAnswered();
    void onRemoteLeft() {
      if (!mounted || _disposing) return;
      if (!_wasConnected) return;
      _endCall(popRoute: true);
    }

    _zego.onStateChanged = onState;
    _zego.onRemoteUserJoined = onRemoteJoined;
    _zego.onRemoteUserLeft = onRemoteLeft;
    _liveKit.onStateChanged = onState;
    _liveKit.onRemoteUserJoined = onRemoteJoined;
    _liveKit.onRemoteUserLeft = onRemoteLeft;
  }

  void _clearVoiceCallbacks() {
    _zego.onStateChanged = null;
    _zego.onRemoteUserJoined = null;
    _zego.onRemoteUserLeft = null;
    _liveKit.onStateChanged = null;
    _liveKit.onRemoteUserJoined = null;
    _liveKit.onRemoteUserLeft = null;
  }

  Future<void> _leaveVoice() async {
    if (_provider == 'livekit') {
      await _liveKit.leave();
    } else {
      await _zego.leave();
    }
  }

  Future<void> _setMuted(bool muted) async {
    if (_provider == 'livekit') {
      await _liveKit.setMuted(muted);
    } else {
      await _zego.setMuted(muted);
    }
  }

  Future<void> _setSpeaker(bool enabled) async {
    if (_provider == 'livekit') {
      await _liveKit.setSpeakerphone(enabled);
    } else {
      await _zego.setSpeakerphone(enabled);
    }
  }

  @override
  void dispose() {
    _disposing = true;
    _uiTimer?.cancel();
    _statusPollTimer?.cancel();
    _clearVoiceCallbacks();
    unawaited(_disposeCallSafely());
    super.dispose();
  }

  Future<void> _disposeCallSafely() async {
    final pendingStart = _startCallFuture;
    if (pendingStart != null) {
      try {
        await pendingStart.timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    await _cleanupCall();
  }

  Future<void> _cleanupCall() async {
    try {
      await IncomingCallRingtone.instance.stop();
    } catch (_) {}
    try {
      await _leaveVoice();
    } catch (_) {}
    await _finalizeCallLog(status: _errorText != null ? 'failed' : 'ended');
  }

  Future<void> _startCall() async {
    try {
      final config = await VoiceCallService.fetchConfig();
      if (!mounted || _disposing) return;
      if (!config.isReady) {
        // الخادم مفعّل لكن هذه النسخة لا تفهم إعداده (نسخة سابقة لدعم LiveKit).
        if (config.enabled) {
          throw StateError(
            'نسخة التطبيق على هذا الجهاز قديمة ولا تدعم خادم المكالمات الحالي. '
            'حدّث التطبيق لآخر إصدار.',
          );
        }
        throw StateError('خدمة الاتصال الداخلي غير مفعّلة حالياً.');
      }
      if (!config.publiclyReachable) {
        throw StateError(
          'خادم المكالمات مضبوط على عنوان شبكة محلية، فلا تصله الهواتف. '
          'يلزم نشره على عنوان عام (wss://).',
        );
      }
      _provider = config.provider;

      final VoiceCallSession session;
      if (widget.isIncoming) {
        session = await VoiceCallService.fetchToken(
          threadType: widget.threadType,
          threadId: widget.threadId,
          channelName: widget.channelName,
          callLogId: widget.callLogId,
        );
        _callLogId = session.callLogId ?? widget.callLogId;
      } else {
        final receiver = widget.receiverPhone?.trim() ?? '';
        if (receiver.isEmpty && widget.threadType != 'taxi') {
          throw StateError('رقم الطرف الآخر غير متوفر.');
        }
        session = await VoiceCallService.startCall(
          threadType: widget.threadType,
          threadId: widget.threadId,
          receiverPhone: receiver.isNotEmpty ? receiver : null,
          callerName: widget.callerName,
        );
        _callLogId = session.callLogId;
        _startCallStatusPolling();
      }

      if (!mounted || _disposing) return;
      _channelName = session.channelName;
      if (session.provider == 'livekit' || config.isLiveKit) {
        _provider = 'livekit';
      }

      // إيقاف الرنين قبل تفعيل RTC لتجنب تعارض جلسة الصوت على أندرويد.
      await IncomingCallRingtone.instance.stop();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      if (_provider == 'livekit') {
        final url = session.livekitUrl.isNotEmpty
            ? session.livekitUrl
            : config.livekitUrl;
        await _liveKit.joinVoiceCall(
          url: url,
          token: session.token,
          roomName: session.roomId,
          identity: session.userId,
        );
      } else {
        await _zego.joinVoiceCall(
          appId: session.appId > 0 ? session.appId : config.appId,
          token: session.token,
          roomId: session.roomId,
          userId: session.userId,
          streamId: session.streamId,
        );
      }
      if (!mounted || _disposing) return;
      if (widget.isIncoming) {
        await VoiceCallService.markConnected(
          callLogId: _callLogId,
          threadType: widget.threadType,
          threadId: widget.threadId,
          channelName: session.channelName,
        );
      }
      if (!mounted || _disposing) return;
      await _setSpeaker(_speaker);
    } catch (error, stack) {
      debugPrint('VOICE_CALL_START_ERROR: $error\n$stack');
      await _leaveVoice();
      if (!mounted || _disposing) return;
      setState(() {
        _errorText = _friendlyCallError(error);
        _statusText = 'تعذّر الاتصال';
      });
      unawaited(_finalizeCallLog(status: 'failed'));
    }
  }

  String _friendlyCallError(Object error) {
    final raw = error.toString().replaceFirst('StateError: ', '');
    if (raw.contains('عنوان شبكة محلية')) return raw;
    if (raw.contains('نسخة التطبيق')) return raw;
    if (raw.contains('LiveKit is not configured') ||
        raw.contains('not configured') ||
        raw.contains('غير مفعّل')) {
      return 'خدمة الاتصال الداخلي غير مفعّلة حالياً.';
    }
    if (raw.contains('Failed to connect') ||
        raw.contains('ConnectionError') ||
        raw.contains('MediaConnectException') ||
        raw.contains('TimeoutException') ||
        raw.contains('SocketException') ||
        raw.contains('WebSocket')) {
      return 'تعذّر الوصول لخادم المكالمات. تحقق من الشبكة أو عنوان الخادم.';
    }
    if (raw.contains('تعذّر قراءة إعداد المكالمات')) {
      return 'تعذّر الوصول للخادم. تحقق من الاتصال وحاول مجدداً.';
    }
    if (raw.contains('401') || raw.contains('authorization')) {
      return 'انتهت جلسة الدخول. أعد تسجيل الدخول.';
    }
    return raw.length > 120 ? 'تعذّر بدء المكالمة. حاول مجدداً.' : raw;
  }

  void _startCallStatusPolling() {
    _statusPollTimer?.cancel();
    _statusPollTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final logId = _callLogId;
      if (logId == null || _remoteAnswered || _disposing) return;
      final startedAt = _startedAt;
      if (startedAt != null &&
          DateTime.now().difference(startedAt) >= const Duration(seconds: 45)) {
        _statusPollTimer?.cancel();
        if (mounted) {
          setState(() => _statusText = 'لم يتم الرد');
        }
        await _endCall(popRoute: true, statusOverride: 'no_answer');
        return;
      }
      try {
        final status = await VoiceCallService.fetchCallStatus(callLogId: logId);
        final value = status?['status']?.toString() ?? '';
        if (value == 'connected') {
          _markRemoteAnswered();
        } else if (_isCalleeRejectedStatus(value)) {
          _handleCalleeRejected(value);
        }
      } catch (_) {}
    });
  }

  bool _isCalleeRejectedStatus(String status) {
    return status == 'missed' || status == 'no_answer' || status == 'failed';
  }

  void _handleCalleeRejected(String status) {
    if (_disposing || _remoteAnswered || _logFinalized || _rejectHandled) return;
    _rejectHandled = true;
    _statusPollTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _statusText = status == 'missed' ? 'تم رفض المكالمة' : 'لم يتم الرد';
    });
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 500), () async {
        if (!mounted || _disposing) return;
        await _endCall(
          popRoute: true,
          statusOverride: status == 'missed' ? 'missed' : 'no_answer',
        );
      }),
    );
  }

  void _markRemoteAnswered() {
    if (_remoteAnswered) return;
    _remoteAnswered = true;
    _wasConnected = true;
    _connectedAt ??= DateTime.now();
    _statusPollTimer?.cancel();
    if (!mounted || _disposing) return;
    setState(() => _statusText = 'متصل');
  }

  String _formatClock(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final minutes = safe ~/ 60;
    final seconds = safe % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String get _elapsedClock {
    if (!_remoteAnswered || _connectedAt == null) {
      return '00:00';
    }
    return _formatClock(DateTime.now().difference(_connectedAt!).inSeconds);
  }

  String get _phaseLabel {
    if (_errorText != null) return _errorText!;
    if (_remoteAnswered) {
      return 'متصل';
    }
    if (!widget.isIncoming &&
        (_callState == VoiceCallState.ringing ||
            _callState == VoiceCallState.connecting)) {
      return 'يرن...';
    }
    return _statusText;
  }

  Future<void> _finalizeCallLog({required String status}) async {
    if (_logFinalized) return;
    _logFinalized = true;

    final started = _startedAt ?? DateTime.now();
    final duration = _connectedAt != null
        ? DateTime.now().difference(_connectedAt!).inSeconds
        : 0;
    final normalizedStatus = duration > 0
        ? 'ended'
        : (!_remoteAnswered && !widget.isIncoming && status == 'ended')
            ? 'no_answer'
            : status;

    try {
      await VoiceCallService.completeCall(
        callLogId: _callLogId,
        threadType: widget.threadType,
        threadId: widget.threadId,
        otherPartyPhone: widget.isIncoming
            ? widget.otherPartyPhone
            : widget.receiverPhone,
        direction: widget.isIncoming ? 'incoming' : 'outgoing',
        status: normalizedStatus,
        durationSeconds: duration,
        channelName: _channelName,
      );
      ChatThreadRefreshHub.instance.notifyIfActive(
        threadType: widget.threadType,
        threadId: widget.threadId,
        otherPartyPhone: widget.isIncoming
            ? widget.otherPartyPhone
            : widget.receiverPhone,
      );
    } catch (_) {}
  }

  void _onCallStateChanged(VoiceCallState state) {
    if (!mounted || _disposing) return;
    switch (state) {
      case VoiceCallState.ringing:
        // لا نشغّل رنين audioplayers أثناء جلسة RTC — يسبب تعارض صوت/خروج التطبيق.
        break;
      case VoiceCallState.connected:
      case VoiceCallState.ended:
      case VoiceCallState.failed:
      case VoiceCallState.idle:
        unawaited(IncomingCallRingtone.instance.stop());
        break;
      case VoiceCallState.connecting:
        break;
    }
    if (!mounted || _disposing) return;
    setState(() {
      switch (state) {
        case VoiceCallState.connecting:
          _statusText = 'جاري الاتصال...';
        case VoiceCallState.ringing:
          _statusText = widget.isIncoming ? 'جاري الاتصال...' : 'يرن...';
        case VoiceCallState.connected:
          if (!_remoteAnswered) {
            _markRemoteAnswered();
          } else {
            _statusText = 'متصل';
          }
          break;
        case VoiceCallState.ended:
          _statusText = 'انتهت المكالمة';
        case VoiceCallState.failed:
          _statusText = 'فشل الاتصال';
        case VoiceCallState.idle:
          break;
      }
    });
  }

  Future<void> _toggleMute() async {
    final next = !_muted;
    await _setMuted(next);
    if (!mounted) return;
    setState(() => _muted = next);
  }

  Future<void> _toggleSpeaker() async {
    final next = !_speaker;
    await _setSpeaker(next);
    if (!mounted) return;
    setState(() => _speaker = next);
  }

  /// يُغلق الشاشة فوراً ويُكمل التنظيف في الخلفية — الانتظار على الشبكة
  /// وعلى جلسة RTC كان يجعل زر الإنهاء بطيئاً أو بلا استجابة.
  Future<void> _endCall({bool popRoute = false, String? statusOverride}) async {
    final alreadyEnding = _disposing;
    _disposing = true;
    _uiTimer?.cancel();
    _statusPollTimer?.cancel();

    if (popRoute && mounted) {
      final navigator = Navigator.of(context);
      if (navigator.canPop()) navigator.pop();
    }

    if (alreadyEnding) return;
    unawaited(_teardownCall(statusOverride ?? 'ended'));
  }

  Future<void> _teardownCall(String status) async {
    try {
      await IncomingCallRingtone.instance.stop();
    } catch (_) {}

    // قطع الصوت أولاً حتى يتوقف الميكروفون لحظة الضغط على الزر.
    try {
      await _leaveVoice();
    } catch (_) {}

    final pendingStart = _startCallFuture;
    if (pendingStart != null) {
      try {
        await pendingStart.timeout(const Duration(seconds: 2));
      } catch (_) {}
      try {
        await _leaveVoice();
      } catch (_) {}
    }

    await _finalizeCallLog(status: status);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Colors.white,
          title: const Text(
            'مكالمة داخلية',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                CircleAvatar(
                  radius: 56,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                  child: const Icon(
                    Icons.person,
                    size: 56,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  widget.otherPartyName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _elapsedClock,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 42,
                    fontWeight: FontWeight.w600,
                    color: _remoteAnswered ? const Color(0xFF4ADE80) : Colors.white,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _phaseLabel,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    color: _errorText != null
                        ? Colors.redAccent
                        : _remoteAnswered
                            ? const Color(0xFF86EFAC)
                            : Colors.white70,
                  ),
                ),
                if (!_remoteAnswered &&
                    !widget.isIncoming &&
                    _callState == VoiceCallState.ringing)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'في انتظار الرد...',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        color: Colors.white54,
                      ),
                    ),
                  ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _CallActionButton(
                      icon: _muted ? Icons.mic_off : Icons.mic,
                      label: _muted ? 'إلغاء كتم' : 'كتم',
                      onPressed: _toggleMute,
                    ),
                    _CallActionButton(
                      icon: _speaker ? Icons.volume_up : Icons.hearing,
                      label: _speaker ? 'سماعة' : 'أذن',
                      onPressed: _toggleSpeaker,
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton.icon(
                    onPressed: () => _endCall(popRoute: true),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.call_end),
                    label: const Text(
                      'إنهاء المكالمة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CallActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const _CallActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: Colors.white.withValues(alpha: 0.12),
          shape: const CircleBorder(),
          child: IconButton(
            onPressed: onPressed,
            icon: Icon(icon, color: Colors.white),
            iconSize: 28,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            color: Colors.white70,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}