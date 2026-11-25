import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../../core/realtime/realtime_subscription_mixin.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_exception.dart';
import '../../../models/chat_message.dart';
import '../../../modules/auth/providers/auth_provider_context.dart';
import '../../../modules/auth/services/auth_service.dart';
import '../../courier/providers/courier_provider_context.dart';
import '../../courier/services/delivery_service.dart';
import '../../marketplace/providers/customer_provider_context.dart';
import '../../marketplace/services/customer_service.dart';
import '../../merchant/providers/merchant_provider_context.dart';
import '../../merchant/services/merchant_service.dart';
import '../../../services/audio_recorder_service.dart';
import '../../../services/cloudflare_service.dart';
import '../../../utils/call_navigation.dart';
import '../../../utils/chat_profile_gate.dart';
import '../../../utils/chat_thread_labels.dart';
import '../../../modules/driver/services/driver_service.dart';
import '../../../modules/auth/screens/customer_setup_screen.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/call_history_sheet.dart';
import '../../../services/image_storage_service.dart';
import '../../../services/incoming_call_coordinator.dart';
import '../../../services/voice_call_service.dart';
import '../../../services/feature_config.dart';
import '../services/chat_service.dart';
import '../services/chat_thread_refresh.dart';
import '../services/socket_service.dart';
import '../utils/chat_message_presenter.dart';
import '../widgets/sticker_picker_sheet.dart';
import '../../../services/supabase_service.dart';

class ChatScreen extends StatefulWidget {
  final String threadType;
  final String threadId;
  final String otherPartyName;
  final String? receiverPhone;
  final Map<String, dynamic>? merchantProfile;
  final String? contextLabel;
  final bool embeddedInSheet;
  final bool compactComposer;
  final List<String>? quickReplies;
  final VoidCallback? onClose;

  const ChatScreen({
    super.key,
    required this.threadType,
    required this.threadId,
    required this.otherPartyName,
    this.receiverPhone,
    this.merchantProfile,
    this.contextLabel,
    this.embeddedInSheet = false,
    this.compactComposer = false,
    this.quickReplies,
    this.onClose,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with WidgetsBindingObserver, RealtimeSubscriptionMixin {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<ChatMessage> _messages = [];
  final Map<String, String> _localImagePaths = {};
  bool _isLoading = true;
  bool _isFetchingInitial = false;
  bool _isLoadingOlder = false;
  bool _hasMoreOlder = true;
  bool _isSending = false;
  bool _fetchInFlight = false;
  bool _fetchNewInFlight = false;
  Timer? _pollTimer;
  Timer? _callPollTimer;
  final Set<String> _handledIncomingCallIds = {};
  String? _sessionPhone;

  final SocketService _socketService = SocketService();
  StreamSubscription? _socketSub;
  StreamSubscription<bool>? _socketStatusSub;
  StreamSubscription<Map<String, dynamic>>? _typingSub;
  StreamSubscription<Map<String, dynamic>>? _readSub;
  StreamSubscription<Map<String, dynamic>>? _deletedSub;
  StreamSubscription<Map<String, dynamic>>? _reactionSub;
  Timer? _typingDebounce;
  bool _otherIsTyping = false;
  String? _otherTypingName;

  // اقتباس / بحث
  ChatMessage? _replyingTo;
  bool _isSearchOpen = false;
  final TextEditingController _searchController = TextEditingController();

  // رسائل صوتية
  final AudioPlayer _audioPlayer = AudioPlayer();
  String? _playingVoiceId;
  final AudioRecorderService _recorder = AudioRecorderService.instance;
  bool _isRecording = false;
  int _recSeconds = 0;
  Timer? _recTimer;
  String? _recPath;

  static const _initialLimit = 30;
  static const _loadMoreLimit = 30;
  static const _fastPollInterval = Duration(seconds: 20);
  static const _slowPollInterval = Duration(seconds: 120);

  bool get _useVpsRealtime =>
      FeatureConfig().chatV2 && FeatureConfig().useVpsSocket;

  bool get _isSupportThread => widget.threadType == 'support';

  String? get _otherPartyPhone {
    final phone = widget.receiverPhone?.trim() ?? '';
    return phone.isEmpty ? null : phone;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingVoiceId = null);
    });
    _sessionPhone = context.authProvider.authPhone;
    if (_isSupportThread) {
      _isLoading = false;
      _isFetchingInitial = true;
    }
    ChatThreadRefreshHub.instance.register(
      threadType: widget.threadType,
      threadId: widget.threadId,
      otherPartyPhone: _otherPartyPhone,
      onRefresh: _refreshFromExternalEvent,
    );
    _subscribeToRealtime();
    if (!_isSupportThread) {
      _connectSocketIfEnabled();
      // عند تغيّر حالة الـ Socket نكيّف سرعة الـ polling الاحتياطي.
      _socketStatusSub = _socketService.onStatus.listen((connected) {
        if (!mounted) return;
        _restartPolling(fast: !connected);
      });
    }
    _loadInitialMessages();
    _restartPolling(fast: true);
    if (!_isSupportThread) {
      _startIncomingCallPolling();
    }
  }

  @override
  void dispose() {
    ChatThreadRefreshHub.instance.unregister(
      threadType: widget.threadType,
      threadId: widget.threadId,
      otherPartyPhone: _otherPartyPhone,
    );
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _callPollTimer?.cancel();
    _socketSub?.cancel();
    _socketStatusSub?.cancel();
    _typingSub?.cancel();
    _readSub?.cancel();
    _deletedSub?.cancel();
    _reactionSub?.cancel();
    _typingDebounce?.cancel();
    _recTimer?.cancel();
    _audioPlayer.dispose();
    _searchController.dispose();
    _socketService.disconnect();
    _scrollController.removeListener(_onScroll);
    disposeRealtime();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldOther = oldWidget.receiverPhone?.trim() ?? '';
    final newOther = widget.receiverPhone?.trim() ?? '';
    if (oldWidget.threadType == widget.threadType &&
        oldWidget.threadId == widget.threadId &&
        oldOther == newOther) {
      return;
    }

    ChatThreadRefreshHub.instance.unregister(
      threadType: oldWidget.threadType,
      threadId: oldWidget.threadId,
      otherPartyPhone: oldOther.isEmpty ? null : oldOther,
    );
    ChatThreadRefreshHub.instance.register(
      threadType: widget.threadType,
      threadId: widget.threadId,
      otherPartyPhone: _otherPartyPhone,
      onRefresh: _refreshFromExternalEvent,
    );

    disposeRealtime();
    _pollTimer?.cancel();
    _callPollTimer?.cancel();
    _socketSub?.cancel();
    _socketStatusSub?.cancel();
    _typingSub?.cancel();
    _readSub?.cancel();
    _typingDebounce?.cancel();
    _socketService.disconnect();
    _handledIncomingCallIds.clear();
    _messages = [];
    _isLoading = !_isSupportThread;
    _isFetchingInitial = _isSupportThread;
    _hasMoreOlder = true;
    _isSending = false;
    _textController.clear();
    _subscribeToRealtime();
    if (!_isSupportThread) {
      _connectSocketIfEnabled();
      _socketStatusSub = _socketService.onStatus.listen((connected) {
        if (!mounted) return;
        _restartPolling(fast: !connected);
      });
    }
    _loadInitialMessages();
    _restartPolling(fast: true);
    if (!_isSupportThread) {
      _startIncomingCallPolling();
    }
  }

  void _connectSocketIfEnabled() {
    if (!_useVpsRealtime) return;

    final room = '${widget.threadType}:${widget.threadId}';
    _socketService.connect(room);
    _socketSub = _socketService.onMessage.listen((ChatMessage msg) {
      if (!mounted) return;
      _appendIncomingMessage(msg);
    });
    _typingSub = _socketService.onTyping.listen((Map<String, dynamic> data) {
      if (!mounted) return;
      final typist = (data['phone'] ?? '').toString();
      final other = _otherPartyPhone;
      if (typist.isEmpty || other == null) return;
      if (!_phonesMatch(typist, other)) return;
      final isTyping = data['isTyping'] == true;
      setState(() {
        _otherIsTyping = isTyping;
        _otherTypingName = isTyping ? _otherPartyPhone : null;
      });
    });
    _readSub = _socketService.onRead.listen((Map<String, dynamic> data) {
      if (!mounted) return;
      final reader = (data['readerPhone'] ?? '').toString();
      final other = _otherPartyPhone;
      if (reader.isEmpty || other == null) return;
      if (!_phonesMatch(reader, other)) return;
      _markMyMessagesRead();
    });
    _deletedSub = _socketService.onMessageDeleted.listen((Map<String, dynamic> data) {
      if (!mounted) return;
      final messageId = (data['messageId'] ?? '').toString();
      if (messageId.isEmpty) return;
      setState(() {
        _messages = _messages
            .where((m) => m.id != messageId)
            .toList();
      });
    });
    _reactionSub = _socketService.onReaction.listen((Map<String, dynamic> data) {
      if (!mounted) return;
      final messageId = (data['messageId'] ?? '').toString();
      final reactionsRaw = data['reactions'];
      if (messageId.isEmpty) return;
      final reactions = reactionsRaw is Map
          ? Map<String, dynamic>.from(reactionsRaw)
          : <String, dynamic>{};
      setState(() {
        _messages = [
          for (final m in _messages)
            if (m.id == messageId) m.copyWith(reactions: reactions) else m,
        ];
      });
    });
  }

  void _markMyMessagesRead() {
    if (_messages.isEmpty || !mounted) return;
    final now = DateTime.now();
    final changed = <ChatMessage>[];
    for (final m in _messages) {
      if (_isMine(m) && m.readAt == null) {
        changed.add(ChatMessage(
          id: m.id,
          threadType: m.threadType,
          threadId: m.threadId,
          senderPhone: m.senderPhone,
          receiverPhone: m.receiverPhone,
          senderName: m.senderName,
          messageType: m.messageType,
          content: m.content,
          createdAt: m.createdAt,
          readAt: now,
        ));
      } else {
        changed.add(m);
      }
    }
    setState(() => _messages = changed);
  }

  void _onTextChanged() {
    _typingDebounce?.cancel();
    final hasText = _textController.text.trim().isNotEmpty;
    _sendTyping(hasText);
    _typingDebounce = Timer(const Duration(milliseconds: 900), () {
      if (hasText && mounted) _sendTyping(false);
    });
  }

  Future<void> _sendTyping(bool isTyping) async {
    try {
      await ChatService.sendTyping(
        threadType: widget.threadType,
        threadId: widget.threadId,
        isTyping: isTyping,
        otherPartyPhone: widget.receiverPhone,
      );
    } catch (_) {
      // best-effort
    }
  }

  // ── رسائل صوتية: تسجيل ──
  Future<void> _startRecording() async {
    if (_isRecording) return;
    try {
      final granted = await _recorder.ensurePermission();
      if (!granted) return;
      final path = await _recorder.start();
      if (path == null || path.isEmpty) return;
      _recPath = path;
      setState(() {
        _isRecording = true;
        _recSeconds = 0;
      });
      _recTimer?.cancel();
      _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _isRecording) setState(() => _recSeconds++);
      });
    } catch (_) {
      if (mounted) setState(() => _isRecording = false);
    }
  }

  Future<void> _stopRecordingAndSend() async {
    if (!_isRecording) return;
    _recTimer?.cancel();
    final seconds = _recSeconds;
    setState(() => _isRecording = false);
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {}
    path ??= _recPath;
    if (path == null) return;
    if (seconds < 1) {
      try {
        File(path).deleteSync();
      } catch (_) {}
      return;
    }
    await _sendVoice(path, seconds);
  }

  Future<void> _sendVoice(String path, int seconds) async {
    final auth = context.authProvider;
    final courier = context.courierProvider;
    final merchant = context.merchantProvider;
    final customer = context.customerProvider;
    final senderPhone = auth.authPhone ?? '';
    final senderName = _senderDisplayName(auth, courier, customer, merchant);

    final content = jsonEncode({'url': path, 'duration': seconds});
    final localId = 'local-${DateTime.now().millisecondsSinceEpoch}';
    final local = ChatMessage(
      id: localId,
      threadType: widget.threadType,
      threadId: widget.threadId,
      senderPhone: senderPhone,
      receiverPhone: widget.receiverPhone,
      senderName: senderName,
      messageType: 'voice',
      content: content,
      createdAt: DateTime.now(),
    );

    setState(() {
      _isSending = true;
      _messages = [..._messages, local];
    });
    _scrollToBottom();

    try {
      final file = File(path);
      final uploadUrl = await CloudflareService.uploadFile(file);
      if (uploadUrl == null || uploadUrl.isEmpty) {
        throw Exception('فشل رفع المقطع الصوتي');
      }
      final saved = await ChatService.sendMessage(
        threadType: widget.threadType,
        threadId: widget.threadId,
        content: jsonEncode({'url': uploadUrl, 'duration': seconds}),
        receiverPhone: widget.receiverPhone,
        senderName: senderName,
        messageType: 'voice',
        replyTo: _replyingTo?.id,
      );
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _messages = _messages.where((m) => m.id != localId).toList();
      });
      _replaceLocalMessage(localId, saved);
      _replyingTo = null;
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _messages = _messages.where((m) => m.id != localId).toList();
      });
      final message = error is ApiException
          ? error.message
          : 'تعذر إرسال المقطع الصوتي، حاول مجدداً';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(fontFamily: 'Cairo')),
        ),
      );
    }
  }

  Future<void> _sendQuickReply(String text) => _sendMessage(contentOverride: text);

  Future<void> _toggleVoicePlayback(ChatMessage msg) async {
    if (_isSending) return;
    final source = ChatMessagePresenter.voiceSource(msg);
    if (source == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذر تشغيل الرسالة الصوتية',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    if (_playingVoiceId == msg.id) {
      await _audioPlayer.stop();
      setState(() => _playingVoiceId = null);
      return;
    }
    if (_playingVoiceId != null) {
      await _audioPlayer.stop();
    }
    setState(() => _playingVoiceId = msg.id);
    try {
      await _audioPlayer.play(source);
    } catch (_) {
      if (!mounted) return;
      setState(() => _playingVoiceId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذر تشغيل الرسالة الصوتية',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    }
  }

  // ── أفعال الرسالة: نسخ / اقتباس / تفاعلات / حذف ──
  Future<void> _showMessageActions(ChatMessage msg) async {
    if (msg.isDeleted) return;
    final isMine = _isMine(msg);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              // تفاعلات سريعة
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final emoji in const ['👍', '❤️', '😂', '😮', '😢', '🙏'])
                      InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () {
                          Navigator.pop(sheetContext);
                          unawaited(_toggleReaction(msg, emoji));
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(emoji, style: const TextStyle(fontSize: 24)),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 16),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('نسخ', style: TextStyle(fontFamily: 'Cairo')),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _copyMessage(msg);
                },
              ),
              ListTile(
                leading: const Icon(Icons.reply_rounded),
                title: const Text('رد / اقتباس', style: TextStyle(fontFamily: 'Cairo')),
                onTap: () {
                  Navigator.pop(sheetContext);
                  setState(() => _replyingTo = msg);
                },
              ),
              if (isMine)
                ListTile(
                  leading: Icon(Icons.delete_outline_rounded,
                      color: Colors.red.shade400),
                  title: Text('حذف',
                      style: TextStyle(
                          fontFamily: 'Cairo', color: Colors.red.shade400)),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    unawaited(_deleteMessage(msg));
                  },
                ),
              if (msg.pending)
                ListTile(
                  leading: const Icon(Icons.refresh_rounded,
                      color: AppColors.primary),
                  title: const Text('إعادة المحاولة',
                      style: TextStyle(fontFamily: 'Cairo')),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    unawaited(_retryMessage(msg));
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Future<void> _copyMessage(ChatMessage msg) async {
    if (ChatMessagePresenter.isTextLike(msg)) {
      await Clipboard.setData(ClipboardData(text: msg.content));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('تم نسخ الرسالة', style: TextStyle(fontFamily: 'Cairo'))),
        );
      }
    }
  }

  Future<void> _retryMessage(ChatMessage msg) async {
    if (_isSending) return;
    if (!await _ensureChatProfileReady()) return;
    setState(() {
      _messages = [
        for (final m in _messages) if (m.id == msg.id) m.copyWith(pending: false) else m,
      ];
    });
    try {
      final saved = await ChatService.sendMessage(
        threadType: msg.threadType,
        threadId: msg.threadId,
        content: msg.content,
        receiverPhone: msg.receiverPhone,
        senderName: msg.senderName,
        messageType: msg.messageType,
        replyTo: msg.replyTo,
      );
      if (!mounted) return;
      _replaceLocalMessage(msg.id, saved);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages = [
          for (final m in _messages) if (m.id == msg.id) m.copyWith(pending: true) else m,
        ];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is ApiException ? error.message : 'فشلت إعادة المحاولة',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    }
  }

  Future<void> _deleteMessage(ChatMessage msg) async {
    try {
      await ChatService.deleteMessage(
        threadType: widget.threadType,
        threadId: widget.threadId,
        messageId: msg.id,
      );
      if (!mounted) return;
      setState(() {
        _messages = _messages.where((m) => m.id != msg.id).toList();
      });
    } catch (_) {
      // best-effort
    }
  }

  Future<void> _toggleReaction(ChatMessage msg, String emoji) async {
    try {
      final result = await ChatService.toggleReaction(
        threadType: widget.threadType,
        threadId: widget.threadId,
        messageId: msg.id,
        emoji: emoji,
      );
      if (!mounted) return;
      final reactionsRaw = result['reactions'];
      final reactions = reactionsRaw is Map
          ? Map<String, dynamic>.from(reactionsRaw)
          : <String, dynamic>{};
      setState(() {
        _messages = [
          for (final m in _messages)
            if (m.id == msg.id) m.copyWith(reactions: reactions) else m,
        ];
      });
    } catch (_) {}
  }

  // ── بحث داخل المحادثة ──
  void _toggleSearch() {
    setState(() {
      _isSearchOpen = !_isSearchOpen;
      if (!_isSearchOpen) _searchController.clear();
    });
  }

  void _appendIncomingMessage(ChatMessage msg) {
    if (_messages.any((m) => m.id == msg.id)) return;
    if (!_messageBelongsToOpenThread(msg)) return;
    setState(() {
      _messages = [..._messages, msg];
    });
    _scrollToBottom();
    _markThreadRead();
  }

  bool _messageBelongsToOpenThread(ChatMessage msg) {
    final other = _otherPartyPhone;
    if (widget.threadType != 'store' || other == null) return true;
    return _phonesMatch(msg.senderPhone, other) ||
        _phonesMatch(msg.receiverPhone ?? '', other);
  }

  void _replaceLocalMessage(String localId, ChatMessage saved) {
    if (!mounted) return;
    setState(() {
      final index = _messages.indexWhere((m) => m.id == localId);
      if (index >= 0) {
        final updated = [..._messages];
        updated[index] = saved;
        _messages = updated;
      } else if (!_messages.any((m) => m.id == saved.id)) {
        _messages = [..._messages, saved];
      }
    });
    _scrollToBottom();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pollNewMessages();
      _restartPolling(fast: true);
      if (!_isSupportThread) {
        _startIncomingCallPolling();
      }
      return;
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _restartPolling(fast: false);
      _callPollTimer?.cancel();
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_isLoadingOlder || !_hasMoreOlder) return;
    if (_scrollController.position.pixels <= 100.0) {
      _loadOlderMessages();
    }
  }

  void _startIncomingCallPolling() {
    _callPollTimer?.cancel();
    _callPollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      unawaited(_pollIncomingCalls());
    });
    unawaited(_pollIncomingCalls());
  }

  Future<void> _pollIncomingCalls() async {
    try {
      final pending = await VoiceCallService.fetchPendingCalls();
      for (final record in pending) {
        final callId = record['id']?.toString() ?? '';
        if (callId.isEmpty || _handledIncomingCallIds.contains(callId)) continue;

        final threadType = record['thread_type']?.toString() ?? '';
        final threadId = record['thread_id']?.toString() ?? '';
        if (threadType != widget.threadType || threadId != widget.threadId) {
          continue;
        }

        final status = record['status']?.toString() ?? '';
        if (status != 'ringing') continue;

        _handledIncomingCallIds.add(callId);
        if (_handledIncomingCallIds.length > 16) {
          _handledIncomingCallIds.remove(_handledIncomingCallIds.first);
        }

        IncomingCallCoordinator.present({
          'eventKey': 'call:incoming',
          'threadType': threadType,
          'threadId': threadId,
          'channelName': record['channel_name']?.toString() ?? '',
          'callerName': record['caller_name']?.toString() ?? 'متصل',
          'callerPhone': record['caller_phone']?.toString() ?? '',
          'callLogId': callId,
        });
        break;
      }
    } catch (_) {
      // الاستطلاع احتياطي — لا يعطل المحادثة.
    }
  }

  void _subscribeToRealtime() {
    // الاشتراك بـ Supabase Realtime يعمل دائماً (حتى في وضع VPS) —
    // طبقة استقبال إضافية بجانب Socket، وdedup الرسائل يعالج أي تكرار.
    try {
      trackChannel(
        SupabaseService.realtime.subscribeToChatMessages(
          threadType: widget.threadType,
          threadId: widget.threadId,
          onInsert: () => _pollNewMessages(),
        ),
      );
    } catch (_) {
      // Realtime اختياري — يبقى polling كاحتياط.
    }
  }

  void _restartPolling({bool fast = false}) {
    _pollTimer?.cancel();
    // الـ polling يعمل دائماً كشبكة أمان. Socket متصل → poll بطيء؛
    // غير متصل أو أثناء الإقلاع → poll سريع (20 ثانية).
    final effectiveFast = fast || !_socketService.isConnected;
    _pollTimer = Timer.periodic(
      effectiveFast ? _fastPollInterval : _slowPollInterval,
      (_) => _pollNewMessages(),
    );
  }

  void _refreshFromExternalEvent() {
    if (!mounted) return;
    _pollNewMessages();
  }

  Future<void> _loadInitialMessages() async {
    if (_fetchInFlight) return;
    _fetchInFlight = true;

    if (mounted) setState(() => _isLoading = true);
    try {
      final messages = await ChatService.fetchMessages(
        threadType: widget.threadType,
        threadId: widget.threadId,
        limit: _initialLimit,
        offset: 0,
        otherPartyPhone: _otherPartyPhone,
      );
      if (!mounted) return;

      setState(() {
        _messages = messages.reversed.toList();
        _hasMoreOlder = messages.length >= _initialLimit;
        _isLoading = false;
        _isFetchingInitial = false;
      });

      _scrollToBottom();
      unawaited(_markThreadRead());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isFetchingInitial = false;
      });
    } finally {
      _fetchInFlight = false;
    }
  }

  Future<void> _loadOlderMessages() async {
    if (_isLoadingOlder || !_hasMoreOlder || _fetchInFlight) return;
    _isLoadingOlder = true;

    final offset = _messages.length;
    if (mounted) setState(() => _isLoadingOlder = true);
    try {
      final messages = await ChatService.fetchMessages(
        threadType: widget.threadType,
        threadId: widget.threadId,
        limit: _loadMoreLimit,
        offset: offset,
        otherPartyPhone: _otherPartyPhone,
      );
      if (!mounted) return;

      final reversed = messages.reversed.toList();
      setState(() {
        _messages = [...reversed, ..._messages];
        _hasMoreOlder = messages.length >= _loadMoreLimit;
        _isLoadingOlder = false;
      });
      await _markThreadRead();
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingOlder = false);
    } finally {
      _isLoadingOlder = false;
    }
  }

  Future<void> _pollNewMessages() async {
    if (_fetchNewInFlight || _messages.isEmpty) return;
    _fetchNewInFlight = true;

    final newest = _messages.last;
    final afterTimestamp = newest.createdAt?.toIso8601String();
    if (afterTimestamp == null) {
      _fetchNewInFlight = false;
      return;
    }
    try {
      final messages = await ChatService.fetchMessages(
        threadType: widget.threadType,
        threadId: widget.threadId,
        limit: _initialLimit,
        after: afterTimestamp,
        otherPartyPhone: _otherPartyPhone,
      );
      if (!mounted || messages.isEmpty) return;

      final reversed = messages.reversed.toList();
      // dedup: الرسالة قد تصل عبر Socket/Realtime وpolling معاً.
      final existingIds = _messages.map((m) => m.id).toSet();
      final fresh = reversed.where((m) => !existingIds.contains(m.id)).toList();
      if (fresh.isEmpty) return;

      setState(() {
        _messages = [..._messages, ...fresh];
      });
      _scrollToBottom();
      await _markThreadRead();
    } catch (_) {
      // silent
    } finally {
      _fetchNewInFlight = false;
    }
  }

  Future<void> _markThreadRead() async {
    try {
      await ChatService.markThreadRead(
        threadType: widget.threadType,
        threadId: widget.threadId,
        otherPartyPhone: widget.receiverPhone,
      );
    } catch (e) {
      debugPrint('Chat: markThreadRead failed: $e');
    }
  }

  String _senderDisplayName(
    AuthService auth,
    DeliveryService courier,
    CustomerService customer,
    MerchantService merchant,
  ) {
    final merchantName = merchant.merchantStoreName.trim();
    if (auth.userRole == 'merchant' && merchantName.isNotEmpty) {
      return merchantName;
    }
    final courierName = courier.deliveryCourierName.trim();
    if (auth.userRole == 'delivery' && courierName.isNotEmpty) {
      return courierName;
    }
    final customerName = customer.customerName.trim();
    if (customerName.isNotEmpty) return customerName;
    return 'مستخدم';
  }

  String? _profileBlockReason() {
    return ChatProfileGate.blockingReason(
      auth: context.authProvider,
      customer: context.customerProvider,
      merchant: context.merchantProvider,
      courier: context.courierProvider,
      driver: context.read<DriverService>(),
    );
  }

  Future<bool> _ensureChatProfileReady() async {
    final reason = _profileBlockReason();
    if (reason == null) return true;
    if (!mounted) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(reason, style: const TextStyle(fontFamily: 'Cairo')),
        action: SnackBarAction(
          label: 'إكمال الملف',
          onPressed: () {
            final auth = context.authProvider;
            if (auth.userRole == 'customer' || auth.userRole == null) {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CustomerSetupScreen()),
              );
            }
          },
        ),
      ),
    );
    return false;
  }

  Future<void> _sendMessage({String? contentOverride}) async {
    final content = (contentOverride ?? _textController.text).trim();
    if (content.isEmpty || _isSending) return;
    if (!await _ensureChatProfileReady()) return;

    final courier = context.courierProvider;
    final auth = context.authProvider;
    final merchant = context.merchantProvider;
    final customer = context.customerProvider;
    final senderPhone = auth.authPhone ?? '';
    final senderName = _senderDisplayName(auth, courier, customer, merchant);
    final replyId = _replyingTo?.id;
    final local = ChatMessage(
      id: 'local-${DateTime.now().millisecondsSinceEpoch}',
      threadType: widget.threadType,
      threadId: widget.threadId,
      senderPhone: senderPhone,
      receiverPhone: widget.receiverPhone,
      senderName: senderName,
      content: content,
      createdAt: DateTime.now(),
      replyTo: replyId,
    );

    setState(() {
      _isSending = true;
      _messages = [..._messages, local];
      _replyingTo = null;
    });
    if (contentOverride == null) {
      _textController.clear();
    }
    _typingDebounce?.cancel();
    _sendTyping(false);
    _scrollToBottom();

    try {
      final saved = await ChatService.sendMessage(
        threadType: widget.threadType,
        threadId: widget.threadId,
        content: content,
        receiverPhone: widget.receiverPhone,
        senderName: senderName,
        replyTo: replyId,
      );
      if (_useVpsRealtime) {
        _replaceLocalMessage(local.id, saved);
      } else {
        await _pollNewMessages();
      }
    } catch (error) {
      if (!mounted) return;
      // نحتفظ بالرسالة كـ«معلّقة» مع إعادة محاولة (ضغط مطوّل) بدل حذفها.
      setState(() {
        _isSending = false;
        _messages = [
          for (final m in _messages)
            if (m.id == local.id) m.copyWith(pending: true) else m,
        ];
      });
      final message = error is ApiException
          ? error.message
          : 'تعذر إرسال الرسالة، حاول مجدداً';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  bool _phonesMatch(String left, String right) {
    final a = left.replaceAll(RegExp(r'\D'), '');
    final b = right.replaceAll(RegExp(r'\D'), '');
    if (a.isEmpty || b.isEmpty) return left.trim() == right.trim();
    if (a == b) return true;
    final aCore = a.length >= 10 ? a.substring(a.length - 10) : a;
    final bCore = b.length >= 10 ? b.substring(b.length - 10) : b;
    return aCore == bCore || a.endsWith(bCore) || b.endsWith(aCore);
  }

  bool _isMine(ChatMessage msg) {
    final mine = _sessionPhone ?? context.authProvider.authPhone ?? '';
    if (mine.isEmpty) return false;
    return _phonesMatch(mine, msg.senderPhone);
  }

  bool get _canCall {
    if (widget.receiverPhone?.trim().isEmpty ?? true) return false;
    if (widget.threadType != 'store' && widget.merchantProfile == null) {
      return true;
    }
    return MerchantProfileFields.isAcceptingCustomerCalls(widget.merchantProfile);
  }

  Future<void> _startCall() async {
    final phone = widget.receiverPhone?.trim() ?? '';
    if (phone.isEmpty) return;

    final blocked =
        MerchantProfileFields.callsUnavailableMessageAr(widget.merchantProfile);
    if (blocked != null) {
      if (!mounted) return;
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

    final courier = context.courierProvider;
    final auth = context.authProvider;
    final merchant = context.merchantProvider;
    final customer = context.customerProvider;
    await CallNavigation.openOutgoing(
      context,
      threadType: widget.threadType,
      threadId: widget.threadId,
      otherPartyName: widget.otherPartyName,
      receiverPhone: phone,
      callerName: _senderDisplayName(auth, courier, customer, merchant),
      merchantProfile: widget.merchantProfile,
    );
    if (!mounted || _useVpsRealtime) return;
    await _pollNewMessages();
  }

  Future<void> _openStickerPicker() async {
    if (_isSending) return;
    if (!await _ensureChatProfileReady()) return;
    await StickerPickerSheet.show(
      context,
      onStickerSelected: _sendSticker,
    );
  }

  Future<void> _pickAndSendImage() async {
    if (_isSending) return;
    if (!await _ensureChatProfileReady()) return;

    final picked = await AppHelpers.pickImage(context);
    if (picked == null || !mounted) return;

    final courier = context.courierProvider;
    final auth = context.authProvider;
    final merchant = context.merchantProvider;
    final customer = context.customerProvider;
    final senderPhone = auth.authPhone ?? '';
    if (senderPhone.isEmpty) return;

    final senderName = _senderDisplayName(auth, courier, customer, merchant);
    final localId = 'local-${DateTime.now().millisecondsSinceEpoch}';
    final local = ChatMessage(
      id: localId,
      threadType: widget.threadType,
      threadId: widget.threadId,
      senderPhone: senderPhone,
      receiverPhone: widget.receiverPhone,
      senderName: senderName,
      messageType: 'image',
      content: picked.path,
      createdAt: DateTime.now(),
    );

    setState(() {
      _isSending = true;
      _localImagePaths[localId] = picked.path;
      _messages = [..._messages, local];
    });
    _scrollToBottom();

    try {
      final imageUrl = await ImageStorageService.uploadImageFile(
        File(picked.path),
        role: 'chat',
        ownerType: 'user',
        ownerId: senderPhone,
      );
      if (imageUrl == null || imageUrl.trim().isEmpty) {
        throw StateError('تعذر رفع الصورة.');
      }

      final saved = await ChatService.sendMessage(
        threadType: widget.threadType,
        threadId: widget.threadId,
        content: imageUrl.trim(),
        receiverPhone: widget.receiverPhone,
        senderName: senderName,
        messageType: 'image',
      );
      if (!mounted) return;
      setState(() {
        _localImagePaths.remove(localId);
        _messages = _messages.where((m) => m.id != localId).toList();
      });
      if (_useVpsRealtime) {
        _appendIncomingMessage(saved);
      } else {
        await _pollNewMessages();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _localImagePaths.remove(localId);
        _messages = _messages.where((m) => m.id != localId).toList();
      });
      final message = error is ApiException
          ? error.message
          : 'تعذر إرسال الصورة، حاول مجدداً';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _openImagePreview(String imageRef) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            InteractiveViewer(
              child: AppImage(
                imageData: imageRef,
                fit: BoxFit.contain,
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendSticker(String sticker) async {
    final content = sticker.trim();
    if (content.isEmpty || _isSending) return;

    final courier = context.courierProvider;
    final auth = context.authProvider;
    final merchant = context.merchantProvider;
    final customer = context.customerProvider;
    final senderPhone = auth.authPhone ?? '';
    final senderName = _senderDisplayName(auth, courier, customer, merchant);
    final local = ChatMessage(
      id: 'local-${DateTime.now().millisecondsSinceEpoch}',
      threadType: widget.threadType,
      threadId: widget.threadId,
      senderPhone: senderPhone,
      receiverPhone: widget.receiverPhone,
      senderName: senderName,
      messageType: 'sticker',
      content: content,
      createdAt: DateTime.now(),
    );

    setState(() {
      _isSending = true;
      _messages = [..._messages, local];
    });
    _scrollToBottom();

    try {
      final saved = await ChatService.sendMessage(
        threadType: widget.threadType,
        threadId: widget.threadId,
        content: content,
        receiverPhone: widget.receiverPhone,
        senderName: senderName,
        messageType: 'sticker',
      );
      if (_useVpsRealtime) {
        _replaceLocalMessage(local.id, saved);
      } else {
        await _pollNewMessages();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages = _messages.where((m) => m.id != local.id).toList();
      });
      final message = error is ApiException
          ? error.message
          : 'تعذر إرسال الملصق، حاول مجدداً';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  String _formatMessageTime(DateTime? date) {
    if (date == null) return '';
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  bool _isDifferentDay(int index) {
    final messages = _visibleMessages;
    if (index <= 0 || index >= messages.length) return false;
    final current = messages[index].createdAt;
    final previous = messages[index - 1].createdAt;
    if (current == null || previous == null) return false;
    return current.year != previous.year ||
        current.month != previous.month ||
        current.day != previous.day;
  }

  String _dateLabel(DateTime date) {
    final now = DateTime.now();
    if (date.year == now.year && date.month == now.month && date.day == now.day) {
      return 'اليوم';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (date.year == yesterday.year && date.month == yesterday.month && date.day == yesterday.day) {
      return 'أمس';
    }
    return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  }

  List<ChatMessage> get _visibleMessages {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return _messages;
    return _messages
        .where((m) => m.content.toLowerCase().contains(q))
        .toList();
  }

  int _totalItemCount() {
    final messages = _visibleMessages;
    int count = messages.length;
    if (_isLoadingOlder) count++;
    for (int i = 1; i < messages.length; i++) {
      if (_isDifferentDay(i)) count++;
    }
    if (messages.isNotEmpty && messages.first.createdAt != null) count++;
    return count;
  }

  Widget _buildListItem(int rawIndex) {
    final messages = _visibleMessages;
    int msgIndex = 0;
    int listIdx = 0;

    if (_isLoadingOlder) {
      if (rawIndex == 0) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: SizedBox(
              width: 24, height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      }
      listIdx = 1;
    }

    if (messages.isNotEmpty && messages.first.createdAt != null) {
      if (rawIndex == listIdx) {
        return _buildDateSeparator(messages.first.createdAt!);
      }
      listIdx++;
    }

    for (int i = 0; i < messages.length; i++) {
      if (i > 0 && _isDifferentDay(i)) {
        if (rawIndex == listIdx) {
          return _buildDateSeparator(messages[i].createdAt!);
        }
        listIdx++;
      }
      if (rawIndex == listIdx) {
        msgIndex = i;
        break;
      }
      listIdx++;
    }

    if (msgIndex >= messages.length) return const SizedBox.shrink();
    final msg = messages[msgIndex];
    return _buildMessageBubble(msg, _isMine(msg));
  }

  Widget _buildDateSeparator(DateTime date) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const Expanded(child: Divider(color: Color(0xFFE0E0E0))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _dateLabel(date),
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const Expanded(child: Divider(color: Color(0xFFE0E0E0))),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage msg, bool isMe) {
    if (msg.isDeleted) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Align(
          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'تم حذف هذه الرسالة',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.grey),
            ),
          ),
        ),
      );
    }

    ChatMessage? replied;
    final replyId = msg.replyTo;
    if (replyId != null && replyId.isNotEmpty) {
      for (final m in _messages) {
        if (m.id == replyId) {
          replied = m;
          break;
        }
      }
    }

    final content = _buildMessageContent(msg, isMe);
    return GestureDetector(
      onLongPress: () => unawaited(_showMessageActions(msg)),
      child: Column(
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (replied != null && !replied.isDeleted)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Align(
                alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.62,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isMe
                        ? Colors.white.withValues(alpha: 0.18)
                        : AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'رد على ${replied.senderName ?? (isMe ? 'الطرف الآخر' : 'أنت')}',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: isMe ? Colors.white : AppColors.primary,
                        ),
                      ),
                      Text(
                        ChatMessagePresenter.inboxPreview(replied),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: isMe ? Colors.white70 : Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          content,
          if (msg.reactions != null && msg.reactions!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Align(
                alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                child: Wrap(
                  spacing: 4,
                  children: [
                    for (final entry in msg.reactions!.entries)
                      if ((entry.value as List?)?.isNotEmpty == true)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 3,
                              ),
                            ],
                          ),
                          child: Text(
                            '${entry.key} ${(entry.value as List).length}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
                          ),
                        ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMessageContent(ChatMessage msg, bool isMe) {
    if (ChatMessagePresenter.isSystem(msg)) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            msg.content,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              color: Colors.black87,
            ),
          ),
        ),
      );
    }

    if (ChatMessagePresenter.isCall(msg)) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isMe ? Icons.call_made_rounded : Icons.call_received_rounded,
                size: 18,
                color: isMe ? AppColors.primary : Colors.redAccent,
              ),
              const SizedBox(width: 8),
              Text(
                ChatMessagePresenter.callLabel(msg, isMine: isMe),
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (ChatMessagePresenter.isSticker(msg)) {
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                msg.content,
                style: const TextStyle(fontSize: 72, height: 1.1),
              ),
              if (msg.createdAt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    _formatMessageTime(msg.createdAt),
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (ChatMessagePresenter.isImage(msg)) {
      final maxWidth = MediaQuery.of(context).size.width * 0.68;
      final localPath = _localImagePaths[msg.id];
      final imageChild = localPath != null
          ? Image.file(
              File(localPath),
              width: maxWidth,
              height: maxWidth * 0.75,
              fit: BoxFit.cover,
            )
          : AppImage(
              imageData: msg.content,
              width: maxWidth,
              height: maxWidth * 0.75,
              fit: BoxFit.cover,
              borderRadius: BorderRadius.circular(14),
            );

      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onTap: localPath == null ? () => _openImagePreview(msg.content) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.black12),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    imageChild,
                    if (localPath != null)
                      Container(
                        width: maxWidth,
                        height: maxWidth * 0.75,
                        color: Colors.black38,
                        child: const CircularProgressIndicator(color: Colors.white),
                      ),
                  ],
                ),
              ),
              if (msg.createdAt != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    _formatMessageTime(msg.createdAt),
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (ChatMessagePresenter.isVoice(msg)) {
      final voice = ChatMessagePresenter.voicePayload(msg);
      final duration = int.tryParse('${voice?['duration'] ?? 0}') ?? 0;
      final playing = _playingVoiceId == msg.id;
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isMe ? AppColors.primary : Colors.grey.shade200,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: () => unawaited(_toggleVoicePlayback(msg)),
                icon: Icon(
                  playing
                      ? Icons.stop_rounded
                      : Icons.play_arrow_rounded,
                  color: isMe ? Colors.white : AppColors.primary,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                ChatMessagePresenter.voiceLabel(msg),
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: isMe ? Colors.white : Colors.black87,
                ),
              ),
              if (msg.createdAt != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: Text(
                    _formatMessageTime(msg.createdAt),
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 10,
                      color: isMe ? Colors.white60 : Colors.grey.shade500,
                    ),
                  ),
                ),
              if (isMe && duration > 0)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 4),
                  child: Icon(
                    msg.isRead ? Icons.done_all_rounded : Icons.done_rounded,
                    size: 12,
                    color: isMe ? Colors.white : Colors.grey.shade400,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 10,
        ),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          color: isMe ? AppColors.primary : Colors.grey.shade200,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              msg.content,
              style: TextStyle(
                fontFamily: 'Cairo',
                color: isMe ? Colors.white : Colors.black87,
              ),
            ),
            if (msg.createdAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Align(
                  alignment: AlignmentDirectional.bottomEnd,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isMe)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 4),
                          child: msg.isRead
                              ? const Icon(
                                  Icons.done_all_rounded,
                                  size: 12,
                                  color: Colors.white,
                                )
                              : const Icon(
                                  Icons.done_rounded,
                                  size: 12,
                                  color: Colors.white60,
                                ),
                        ),
                      Text(
                        _formatMessageTime(msg.createdAt),
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10,
                          height: 1.0,
                          color: isMe ? Colors.white60 : Colors.grey.shade400,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCallHistory() async {
    await CallHistorySheet.show(
      context,
      threadType: widget.threadType,
      threadId: widget.threadId,
      otherPartyName: widget.otherPartyName,
      sessionPhone: _sessionPhone ?? context.authProvider.authPhone,
    );
  }

  Widget _buildEmbeddedHeader() {
    return Container(
      color: AppColors.primary,
      padding: const EdgeInsets.fromLTRB(4, 4, 16, 8),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: widget.onClose ?? () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  tooltip: 'إغلاق',
                ),
              ),
              Text(
                widget.otherPartyName,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickReplies() {
    final replies = widget.quickReplies;
    if (replies == null || replies.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        height: 38,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: replies.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final label = replies[index];
            return Material(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                onTap: _isSending ? null : () => _sendQuickReply(label),
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  PreferredSizeWidget _buildFullAppBar() {
    return AppBar(
      title: _isSearchOpen
          ? TextField(
              controller: _searchController,
              autofocus: true,
              style: const TextStyle(
                  fontFamily: 'Cairo', fontSize: 14, color: Colors.white),
              cursorColor: Colors.white,
              decoration: InputDecoration(
                hintText: 'بحث في المحادثة...',
                hintStyle: const TextStyle(color: Colors.white60),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              onChanged: (_) => setState(() {}),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.otherPartyName,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 16),
                ),
                if (!_isSearchOpen && _searchController.text.isNotEmpty)
                  Text(
                    '${_visibleMessages.length} نتيجة',
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 11),
                  ),
                Text(
                  ChatThreadLabels.chatScreenSubtitle(
                    threadType: widget.threadType,
                    threadId: widget.threadId,
                    contextLabel: widget.contextLabel,
                  ),
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            ),
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      actions: [
        IconButton(
          onPressed: _toggleSearch,
          icon: Icon(
            _isSearchOpen ? Icons.close_rounded : Icons.search_rounded,
          ),
          tooltip: _isSearchOpen ? 'إغلاق البحث' : 'بحث',
        ),
        if (!_isSupportThread && CallNavigation.isAvailable)
          IconButton(
            onPressed: _showCallHistory,
            icon: const Icon(Icons.history),
            tooltip: 'سجل المكالمات',
          ),
        if (_canCall && CallNavigation.isAvailable)
          IconButton(
            onPressed: _startCall,
            icon: const Icon(Icons.call),
            tooltip: 'اتصال صوتي',
          ),
      ],
    );
  }

  Widget _buildChatBody() {
    return Column(
          children: [
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _isFetchingInitial && _messages.isEmpty
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              SizedBox(height: 14),
                              Text(
                                'جاري تحميل الرسائل...',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        )
                      : _messages.isEmpty
                          ? Center(
                              child: Text(
                                _isSupportThread
                                    ? 'اكتب رسالتك وسيرد عليك فريق الدعم'
                                    : 'ابدأ المراسلة الآن',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.all(12),
                              itemCount: _totalItemCount(),
                              itemBuilder: (context, index) =>
                                  _buildListItem(index),
                            ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_profileBlockReason() != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF4E5),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _profileBlockReason()!,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: Color(0xFF8A5A00),
                          ),
                        ),
                      ),
                    if (_otherIsTyping)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                '${_otherTypingName ?? 'الطرف الآخر'} يكتب...',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_replyingTo != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.reply_rounded,
                                size: 16, color: AppColors.primary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'رد على ${_replyingTo!.senderName ?? 'رسالة'}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    color: AppColors.primary),
                              ),
                            ),
                            InkWell(
                              onTap: () => setState(() => _replyingTo = null),
                              child: const Icon(Icons.close_rounded,
                                  size: 16, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    if (_isRecording && !widget.compactComposer)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEBEE),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'تسجيل صوتي $_recSeconds ث — اضغط ⏹ للإيقاف والإرسال',
                              style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  color: Color(0xFFC62828)),
                            ),
                          ],
                        ),
                      ),
                    _buildQuickReplies(),
                    Row(
                      children: [
                        if (!widget.compactComposer) ...[
                          IconButton(
                            onPressed: _isSending ? null : _pickAndSendImage,
                            icon: const Icon(
                              Icons.image_outlined,
                              color: AppColors.primary,
                            ),
                            tooltip: 'إرسال صورة',
                          ),
                          IconButton(
                            onPressed: _isSending ? null : _openStickerPicker,
                            icon: const Icon(
                              Icons.sticky_note_2_outlined,
                              color: AppColors.primary,
                            ),
                            tooltip: 'ملصقات',
                          ),
                        ],
                        Expanded(
                          child: TextField(
                            controller: _textController,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendMessage(),
                            onChanged: (_) => _onTextChanged(),
                            decoration: InputDecoration(
                              hintText: 'اكتب رسالة...',
                              hintStyle: const TextStyle(fontFamily: 'Cairo'),
                              filled: true,
                              fillColor: Colors.grey.shade100,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(22),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (!widget.compactComposer)
                          IconButton(
                            onPressed: _isSending
                                ? null
                                : (_isRecording
                                    ? _stopRecordingAndSend
                                    : _startRecording),
                            icon: Icon(
                              _isRecording
                                  ? Icons.stop_rounded
                                  : Icons.mic_none_rounded,
                              color: _isRecording
                                  ? const Color(0xFFC62828)
                                  : AppColors.primary,
                            ),
                            tooltip:
                                _isRecording ? 'إيقاف وإرسال' : 'رسالة صوتية',
                          ),
                        IconButton(
                          onPressed: _isSending ? null : _sendMessage,
                          icon: _isSending
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.send_rounded,
                                  color: AppColors.primary,
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
  }

  @override
  Widget build(BuildContext context) {
    final chatBody = _buildChatBody();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: widget.embeddedInSheet
          ? Material(
              color: Colors.white,
              child: Column(
                children: [
                  _buildEmbeddedHeader(),
                  Expanded(child: chatBody),
                ],
              ),
            )
          : Scaffold(
              appBar: _buildFullAppBar(),
              body: chatBody,
            ),
    );
  }
}
