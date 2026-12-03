import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'client.dart';
import 'config.dart';
import 'models.dart';
import 'text.dart';

/// Loading state of a [ZackionChatController].
enum ZackionChatStatus {
  /// Loading the chatbot settings.
  loading,

  /// Ready to chat.
  ready,

  /// Settings could not be loaded — see [ZackionChatController.error].
  error,
}

/// Holds one conversation with a Zackion AI chatbot: settings, messages,
/// streaming replies, live hand-off polling and local persistence.
///
/// The ready-made widgets create one for you (shared per chatbot key, see
/// `ZackionChat.controller`). Create your own to build a custom UI:
///
/// ```dart
/// final chat = ZackionChatController(chatbotKey: 'YOUR_KEY');
/// await chat.init();
/// await chat.send('Do you open on Sundays?');
/// print(chat.messages.last.displayText);
/// ```
class ZackionChatController extends ChangeNotifier {
  /// Creates a controller. [chatbotKey] is the `data-key` from your embed snippet.
  ///
  /// [visitorId] lets you tie chats to your own signed-in user (6–80 letters,
  /// digits, `_` or `-`). By default a random id is created and remembered.
  /// Set [persist] to false to forget the chat when the app restarts.
  ZackionChatController({
    required this.chatbotKey,
    String baseUrl = zackionDefaultBaseUrl,
    ZackionClient? client,
    String? visitorId,
    this.persist = true,
    this.handoffPollInterval = const Duration(seconds: 4),
  })  : client = client ?? ZackionClient(baseUrl: baseUrl),
        _ownsClient = client == null,
        _visitorId =
            visitorId != null && _idRe.hasMatch(visitorId) ? visitorId : null;

  /// The chatbot key this controller talks to.
  final String chatbotKey;

  /// API client (use it for custom calls such as booking).
  final ZackionClient client;

  /// Remember the conversation on the device between app launches.
  final bool persist;

  /// How often to check for team replies during a live hand-off.
  final Duration handoffPollInterval;

  final bool _ownsClient;
  static final _idRe = RegExp(r'^[A-Za-z0-9_-]{6,80}$');
  static const _maxSaved = 60;
  static const _savedTtl = Duration(days: 7);

  ZackionChatStatus _status = ZackionChatStatus.loading;
  String? _error;
  ZackionChatConfig? _config;
  String? _visitorId;
  String? _conversationId;
  final List<ZackionMessage> _messages = [];
  bool _sending = false;
  bool _online = true;
  ZackionHandoffStatus _handoff = ZackionHandoffStatus.none;
  DateTime _handoffAfter = DateTime.fromMillisecondsSinceEpoch(0);
  final Set<String> _seenTeamIds = {};
  final Set<int> _handoffAsked = {};
  Timer? _pollTimer;
  bool _polling = false;
  Future<void>? _init;
  bool _disposed = false;
  int _unread = 0;
  int _viewers = 0;

  /// Loading state.
  ZackionChatStatus get status => _status;

  /// Why loading failed (shown in the chat with a Retry button).
  String? get error => _error;

  /// Chatbot settings, once loaded.
  ZackionChatConfig? get config => _config;

  /// This device's visitor id (remembered per chatbot).
  String get visitorId => _visitorId ?? '';

  /// Server conversation id (null until the first reply).
  String? get conversationId => _conversationId;

  /// Messages, oldest first.
  List<ZackionMessage> get messages => List.unmodifiable(_messages);

  /// A reply is being written.
  bool get sending => _sending;

  /// False after a network error, until the next successful reply.
  bool get online => _online;

  /// Live hand-off state.
  ZackionHandoffStatus get handoff => _handoff;

  /// Team replies that arrived while no chat view was open.
  int get unread => _unread;

  /// Welcome text (without the `{"suggestions": …}` part).
  String get welcomeText => parseWelcome(_config?.welcomeMessage ?? '').text;

  /// Chips to show above the message box: the welcome suggestions before the
  /// first message, then follow-up questions from the latest AI reply.
  List<String> get suggestions {
    if (_sending || _config == null) return const [];
    if (_messages.isEmpty) {
      return parseWelcome(_config!.welcomeMessage).suggestions;
    }
    final last = _messages.last;
    if (last.isUser || last.error || last.human) return const [];
    return parseSuggestions(last.displayText);
  }

  /// Whether the "Talk to a person" option should be offered.
  bool get canRequestHandoff =>
      (_config?.handoffEnabled ?? false) &&
      _handoff == ZackionHandoffStatus.none &&
      !_sending &&
      _messages.isNotEmpty;

  /// Text to show for message [i]: tokens removed, and the follow-up list
  /// removed from the latest reply (it is shown as chips instead).
  String displayTextAt(int i) {
    final m = _messages[i];
    final text = m.displayText;
    if (i == _messages.length - 1 && !m.isUser && suggestions.isNotEmpty) {
      return stripSuggestions(text);
    }
    return text;
  }

  /// Index of the message that should show the booking form (the latest one
  /// that asked for it), or -1.
  int get bookingMessageIndex {
    if (!(_config?.bookingEnabled ?? false)) return -1;
    for (var i = _messages.length - 1; i >= 0; i--) {
      if (_messages[i].opensBooking) return i;
    }
    return -1;
  }

  /// Loads settings and the saved conversation. Safe to call many times.
  Future<void> init() => _init ??= _load();

  /// Tries loading again after an error.
  Future<void> retry() {
    _init = null;
    _status = ZackionChatStatus.loading;
    _error = null;
    _notify();
    return init();
  }

  Future<void> _load() async {
    await _restore();
    try {
      _applyConfig(await client.fetchConfigData(chatbotKey), cache: true);
      _online = true;
    } on ZackionException catch (e) {
      // A real answer from the server (key not found, not in plan …): show it.
      // No status code means the request never got an answer: treat as offline.
      if (e.statusCode != null || !await _useCachedConfig()) {
        _status = ZackionChatStatus.error;
        _error = e.message;
      }
    } catch (_) {
      // Offline (or the server is unreachable): keep working from the last
      // settings this device saw, so the saved chat stays visible.
      if (!await _useCachedConfig()) {
        _status = ZackionChatStatus.error;
        _error =
            'Could not connect. Check your internet connection and try again.';
      }
    }
    _notify();
  }

  void _applyConfig(Map<String, dynamic> data, {bool cache = false}) {
    final cfg = ZackionChatConfig.fromJson(data);
    if (!cfg.mobileEnabled) {
      throw const ZackionException(
          "The mobile app chat isn't included in this chatbot's plan. The owner can upgrade on zackion-ai.com/pricing.",
          statusCode: 403);
    }
    _config = cfg;
    _status = ZackionChatStatus.ready;
    _error = null;
    if (_handoff != ZackionHandoffStatus.none && cfg.handoffEnabled) {
      _startPolling();
    } else if (_handoff != ZackionHandoffStatus.none) {
      _handoff = ZackionHandoffStatus.none;
    }
    if (cache && persist) unawaited(_cacheConfig(data));
  }

  /// Loads the last settings saved on this device (offline start).
  Future<bool> _useCachedConfig() async {
    if (!persist) return false;
    try {
      final raw = (await _prefs())?.getString(_configKey);
      if (raw == null) return false;
      _applyConfig(jsonDecode(raw) as Map<String, dynamic>);
      _online = false;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _cacheConfig(Map<String, dynamic> data) async {
    try {
      // The encryption key is not cached: an offline chat can't send anyway,
      // and the next online start fetches it again.
      final copy = Map<String, dynamic>.from(data)..remove('encryptionKey');
      await (await _prefs())?.setString(_configKey, jsonEncode(copy));
    } catch (_) {}
  }

  /// Re-fetches the settings after an offline start, once the network is back.
  Future<void> _refreshConfig() async {
    try {
      _applyConfig(await client.fetchConfigData(chatbotKey), cache: true);
      _online = true;
      _notify();
    } catch (_) {}
  }

  /// Sends the last message again after it failed (for example offline).
  Future<void> retryLast() async {
    if (_sending || _messages.length < 2) return;
    final last = _messages.last;
    final prev = _messages[_messages.length - 2];
    if (!last.error || !prev.isUser) return;
    _messages
      ..removeLast()
      ..removeLast();
    _notify();
    await send(prev.content);
  }

  /// Sends a visitor message and streams the reply into [messages].
  Future<void> send(String text) async {
    final cfg = _config;
    final msg = text.trim();
    if (cfg == null || msg.isEmpty || _sending) return;
    if (cfg.charLimit > 0 && msg.length > cfg.charLimit) return;
    // Started offline: get fresh settings (and the encryption key) first.
    if (!_online || (cfg.encrypted && cfg.encryptionKey == null)) {
      await _refreshConfig();
    }
    final live = _config ?? cfg;

    _messages.add(ZackionMessage(role: ZackionRole.user, content: msg));
    _messages
        .add(const ZackionMessage(role: ZackionRole.assistant, content: ''));
    var replyIndex = _messages.length - 1;
    _sending = true;
    _notify();

    var handedOff = false;
    try {
      await for (final u in client.sendMessage(
          config: live,
          message: msg,
          visitorId: await _ensureVisitorId(),
          conversationId: _conversationId)) {
        if (_disposed) return;
        if (u.conversationId != null) _conversationId = u.conversationId;
        if (u.handoff != null) {
          // A team member has this chat: the message went to them, no AI reply.
          handedOff = true;
          if (replyIndex >= 0 &&
              replyIndex < _messages.length &&
              _messages[replyIndex].content.isEmpty) {
            _messages.removeAt(replyIndex);
            replyIndex = -1;
          }
          _setHandoff(u.handoff!);
        }
        if (u.text != null && replyIndex >= 0) {
          _messages[replyIndex] = _messages[replyIndex].withContent(u.text!);
          _notify();
        }
      }
      if (!handedOff &&
          replyIndex >= 0 &&
          _messages[replyIndex].content.isEmpty) {
        _messages[replyIndex] = _messages[replyIndex].withContent(
            'Sorry, I encountered an error. Please try again.',
            error: true);
      }
      _online = true;
    } on ZackionException catch (e) {
      _online = e.statusCode != null;
      _replaceReply(replyIndex, e.message);
    } catch (_) {
      // No answer at all: most likely offline. The message stays in the chat; tap to retry.
      _online = false;
      _replaceReply(replyIndex,
          "You're offline, so this message wasn't sent. Tap to try again.");
    }
    if (_disposed) return;
    _sending = false;
    _notify();
    unawaited(_save());

    // The AI ended its reply with [[HANDOFF]]: bring in a person once for it.
    final last = _messages.length - 1;
    if (last >= 0 &&
        _messages[last].asksHandoff &&
        live.handoffEnabled &&
        !_handoffAsked.contains(last)) {
      _handoffAsked.add(last);
      unawaited(requestHandoff());
    }
    if (live.leadCapture && _conversationId != null) {
      unawaited(client.captureLead(cfg, _conversationId!));
    }
  }

  void _replaceReply(int i, String text) {
    if (i >= 0 && i < _messages.length) {
      final keep = _messages[i].content;
      // Keep a partly streamed reply; only fill an empty one with the error.
      _messages[i] = keep.isEmpty
          ? _messages[i].withContent(text, error: true)
          : _messages[i];
    } else {
      _messages.add(ZackionMessage(
          role: ZackionRole.assistant, content: text, error: true));
    }
  }

  /// Asks for a team member to join the chat (live hand-off).
  Future<void> requestHandoff() async {
    final cfg = _config;
    if (cfg == null ||
        !cfg.handoffEnabled ||
        _handoff != ZackionHandoffStatus.none) {
      return;
    }
    try {
      final r = await client.requestHandoff(
          config: cfg,
          visitorId: await _ensureVisitorId(),
          conversationId: _conversationId);
      if (r.conversationId != null) _conversationId = r.conversationId;
      // Small margin for clock differences; replies are de-duplicated by id.
      _handoffAfter =
          DateTime.now().toUtc().subtract(const Duration(minutes: 2));
      if (r.notice != null && r.notice!.isNotEmpty) {
        _messages.add(
            ZackionMessage(role: ZackionRole.assistant, content: r.notice!));
      }
      _setHandoff(r.status);
    } on ZackionException catch (e) {
      _messages.add(ZackionMessage(
          role: ZackionRole.assistant, content: e.message, error: true));
    } catch (_) {
      _messages.add(const ZackionMessage(
          role: ZackionRole.assistant,
          content:
              "Sorry, I couldn't reach the team right now. Please try again in a moment.",
          error: true));
    }
    _notify();
    unawaited(_save());
  }

  void _setHandoff(ZackionHandoffStatus s) {
    _handoff = s;
    if (s == ZackionHandoffStatus.none) {
      _stopPolling();
    } else {
      _startPolling();
    }
    _notify();
  }

  void _startPolling() {
    if (_pollTimer != null || _disposed) return;
    _pollTimer = Timer.periodic(handoffPollInterval, (_) => _poll());
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> _poll() async {
    final cfg = _config;
    final cid = _conversationId;
    if (_polling ||
        cfg == null ||
        cid == null ||
        _handoff == ZackionHandoffStatus.none) {
      return;
    }
    _polling = true;
    try {
      final u = await client.pollHandoff(
          config: cfg,
          conversationId: cid,
          visitorId: await _ensureVisitorId(),
          after: _handoffAfter);
      if (_disposed) return;
      var changed = false;
      for (final m in u.messages) {
        if (!_seenTeamIds.add(m.id)) continue;
        _messages.add(ZackionMessage(
            role: ZackionRole.assistant, content: m.content, human: true));
        if (_viewers == 0) _unread++;
        changed = true;
        final at = DateTime.tryParse(m.at);
        if (at != null && at.isAfter(_handoffAfter)) _handoffAfter = at;
      }
      if (u.status == ZackionHandoffStatus.none) {
        _messages.add(ZackionMessage(
            role: ZackionRole.assistant,
            content: u.notice ??
                "The team member has left the chat. I'm back to help if you have more questions."));
        _setHandoff(ZackionHandoffStatus.none);
        changed = true;
      } else if (u.status != _handoff) {
        _setHandoff(u.status);
      }
      if (changed) {
        _notify();
        unawaited(_save());
      }
    } catch (_) {
      // Try again on the next tick.
    } finally {
      _polling = false;
    }
  }

  /// Starts a new conversation (clears messages on this device).
  Future<void> reset() async {
    _stopPolling();
    _messages.clear();
    _conversationId = null;
    _handoff = ZackionHandoffStatus.none;
    _handoffAsked.clear();
    _seenTeamIds.clear();
    _unread = 0;
    _notify();
    await _save();
  }

  /// Called by chat views while they are on screen (clears [unread]).
  void attachView() {
    _viewers++;
    if (_unread != 0) {
      _unread = 0;
      _notify();
    }
  }

  /// Called by chat views when they close.
  void detachView() {
    if (_viewers > 0) _viewers--;
  }

  /// Adds a local message (for example, the booking confirmation).
  void addLocalMessage(String text) {
    _messages.add(ZackionMessage(role: ZackionRole.assistant, content: text));
    _notify();
    unawaited(_save());
  }

  // ── Persistence ──────────────────────────────────────────────

  String get _visitorKey => 'zackion_visitor_$chatbotKey';
  String get _chatKey => 'zackion_chat_$chatbotKey';
  String get _configKey => 'zackion_config_$chatbotKey';

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null; // Storage unavailable: chat still works, just isn't remembered.
    }
  }

  Future<String> _ensureVisitorId() async {
    if (_visitorId != null) return _visitorId!;
    final rnd = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    _visitorId =
        'visitor_${List.generate(12, (_) => chars[rnd.nextInt(chars.length)]).join()}';
    if (persist) {
      try {
        await (await _prefs())?.setString(_visitorKey, _visitorId!);
      } catch (_) {}
    }
    return _visitorId!;
  }

  Future<void> _restore() async {
    if (!persist) {
      await _ensureVisitorId();
      return;
    }
    final p = await _prefs();
    if (_visitorId == null) {
      final saved = p?.getString(_visitorKey);
      if (saved != null && _idRe.hasMatch(saved)) _visitorId = saved;
    }
    await _ensureVisitorId();
    final raw = p?.getString(_chatKey);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt = DateTime.tryParse('${j['savedAt']}');
      if (savedAt == null || DateTime.now().difference(savedAt) > _savedTtl) {
        return;
      }
      _conversationId = j['conversationId'] as String?;
      _messages
        ..clear()
        ..addAll([
          for (final m in (j['messages'] as List? ?? const []))
            if (m is Map<String, dynamic>) ZackionMessage.fromJson(m)
        ]);
      _handoff = ZackionHandoffStatus.parse(j['handoff']);
      _handoffAfter =
          DateTime.tryParse('${j['handoffAfter']}') ?? _handoffAfter;
      // Every earlier [[HANDOFF]] was already handled.
      for (var i = 0; i < _messages.length; i++) {
        _handoffAsked.add(i);
      }
    } catch (_) {
      // Ignore a corrupt save.
    }
  }

  Future<void> _save() async {
    if (!persist) return;
    final p = await _prefs();
    if (p == null) return;
    try {
      final keep =
          _messages.where((m) => !m.error && m.content.isNotEmpty).toList();
      final tail = keep.length > _maxSaved
          ? keep.sublist(keep.length - _maxSaved)
          : keep;
      await p.setString(
        _chatKey,
        jsonEncode({
          'savedAt': DateTime.now().toIso8601String(),
          'conversationId': _conversationId,
          'handoff': _handoff.name,
          'handoffAfter': _handoffAfter.toIso8601String(),
          'messages': [for (final m in tail) m.toJson()],
        }),
      );
    } catch (_) {}
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopPolling();
    if (_ownsClient) client.close();
    super.dispose();
  }
}
