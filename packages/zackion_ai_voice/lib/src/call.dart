import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:zackion_ai/zackion_ai.dart';

import 'audio.dart';
import 'live.dart';

/// Where a call is.
enum VoiceCallPhase {
  /// Getting a token and connecting.
  connecting,

  /// Talking.
  live,

  /// Hung up (see [ZackionVoiceCall.note]).
  ended,

  /// Couldn't start or broke (see [ZackionVoiceCall.note]).
  error,
}

/// One line of the call transcript.
class VoiceLine {
  /// Creates a line.
  VoiceLine(this.role, this.text, {this.isFinal = false});

  /// `user` or `ai`.
  final String role;

  /// What was said.
  String text;

  /// The speaker finished this turn.
  bool isFinal;
}

/// One voice call with a Zackion AI chatbot. Mirrors the website's call
/// (`VoiceCallPanel.tsx`): token → connect → greeting → mic, knowledge lookups,
/// a hard stop at the plan's call length, and usage + summary reports.
class ZackionVoiceCall extends ChangeNotifier {
  /// Creates a call for [chat]'s chatbot. Audio and network are replaceable for tests.
  ZackionVoiceCall(this.chat,
      {http.Client? httpClient,
      VoiceMic? mic,
      VoicePlayer? player,
      WebSocketConnector? connector})
      : _http = httpClient ?? http.Client(),
        _ownsHttp = httpClient == null,
        _mic = mic ?? RecordVoiceMic(),
        _player = player ?? PcmVoicePlayer(),
        _connector = connector;

  /// The chat this call belongs to.
  final ZackionChatController chat;
  final http.Client _http;
  final bool _ownsHttp;
  final VoiceMic _mic;
  final VoicePlayer _player;
  final WebSocketConnector? _connector;

  VoiceCallPhase _phase = VoiceCallPhase.connecting;
  String _note = '';
  final List<VoiceLine> _lines = [];
  bool _muted = false;
  double _micLevel = 0, _aiLevel = 0;
  Duration _elapsed = Duration.zero;
  int? _maxSeconds;
  String? _callId;
  DateTime? _startedAt;
  LiveCall? _live;
  Timer? _ticker;
  bool _reported = false, _ended = false, _disposed = false;

  /// Current phase.
  VoiceCallPhase get phase => _phase;

  /// Why the call ended or failed (empty for a normal hang-up).
  String get note => _note;

  /// Transcript so far.
  List<VoiceLine> get lines => List.unmodifiable(_lines);

  /// Mic muted.
  bool get muted => _muted;

  /// Caller loudness 0…1.
  double get micLevel => _micLevel;

  /// Assistant loudness 0…1.
  double get aiLevel => _aiLevel;

  /// Time since the call went live.
  Duration get elapsed => _elapsed;

  /// The plan's call length limit, once known.
  int? get maxSeconds => _maxSeconds;

  String get _endpoint => '${chat.client.baseUrl}/api/voice/${chat.config!.id}';
  static const _json = {'Content-Type': 'application/json'};

  /// Starts the call.
  Future<void> start() async {
    try {
      if (chat.config == null) await chat.init();
      if (chat.config == null) {
        throw StateError(chat.error ?? "Couldn't start the call.");
      }
      if (!await _mic.requestPermission()) {
        throw StateError(
            'Microphone access was blocked. Allow the microphone in Settings and try again.');
      }

      final res = await _http
          .post(Uri.parse('$_endpoint/token'),
              headers: _json, body: jsonEncode({'client': zackionClientId}))
          .timeout(const Duration(seconds: 20));
      Map<String, dynamic> data = {};
      try {
        data = jsonDecode(res.body) as Map<String, dynamic>;
      } catch (_) {}
      if (res.statusCode >= 400 || data['token'] is! String) {
        throw StateError(data['error'] is String
            ? data['error'] as String
            : "Couldn't start the call.");
      }
      _callId = data['callId'] as String?;
      _maxSeconds = (data['maxSeconds'] as num?)?.toInt();
      if (_ended) {
        await _report();
        return;
      }

      // Player first: on iOS the mic then sets the session to play through the speaker.
      await _player.setup();
      final session = VoiceSession(
          provider: '${data['provider'] ?? 'gemini'}',
          token: data['token'] as String,
          model: '${data['model'] ?? ''}');
      final handlers = LiveHandlers(
        onAudio: (pcm) {
          _player.play(pcm);
          _aiLevel = pcmLevel(pcm);
          _notify();
        },
        onInterrupted: () => _player.interrupt(),
        onUserText: (t) => _append('user', t),
        onAiText: (t) => _append('ai', t),
        onTurnComplete: () {
          for (final l in _lines) {
            l.isFinal = true;
          }
          _aiLevel = 0;
          _notify();
        },
        onToolCall: _runTool,
        onGoAway: () => _setNote('The call will end shortly.'),
        onClose: (normal) => end(normal ? null : 'The call was disconnected.'),
      );
      final live = _connector == null
          ? await connectLive(session, handlers)
          : await connectLive(session, handlers, connector: _connector);
      if (_ended) {
        await live.close();
        return;
      }
      _live = live;
      await _mic.start((pcm) {
        _live?.sendAudio(pcm);
        _micLevel = pcmLevel(pcm);
      });
      _startedAt = DateTime.now();
      _phase = VoiceCallPhase.live;
      _ticker =
          Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
      _notify();
      live.sendText('(The caller just connected. Greet them.)');
    } catch (e) {
      _fail(e is StateError
          ? e.message
          : (e is TimeoutException
              ? "Couldn't connect the call. Check your internet and try again."
              : "Couldn't start the call."));
    }
  }

  void _tick() {
    if (_startedAt == null) return;
    _elapsed = DateTime.now().difference(_startedAt!);
    final max = _maxSeconds;
    if (max != null && _elapsed.inSeconds >= max) {
      end('Calls are limited to ${(max / 60).round()} minutes.');
      return;
    }
    _micLevel *= 0.8;
    _aiLevel *= 0.8;
    _notify();
  }

  void _append(String role, String text) {
    final last = _lines.isEmpty ? null : _lines.last;
    if (last != null && last.role == role && !last.isFinal) {
      last.text += text;
    } else {
      _lines.add(VoiceLine(role, text));
    }
    _notify();
  }

  Future<void> _runTool(
      String id, String name, Map<String, dynamic> args) async {
    var result = 'The lookup failed.';
    try {
      final res = await _http
          .post(Uri.parse('$_endpoint/tool'),
              headers: _json,
              body: jsonEncode({'callId': _callId, 'name': name, 'args': args}))
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(res.body);
      if (data is Map && data['result'] is String) {
        result = data['result'] as String;
      }
    } catch (_) {}
    _live?.sendToolResult(id, name, result);
  }

  /// Mutes or unmutes the mic.
  Future<void> toggleMute() async {
    _muted = !_muted;
    await _mic.setMuted(_muted);
    if (_muted) _live?.endAudio();
    _notify();
  }

  /// Hangs up. [message] explains why (shown on the call screen).
  Future<void> end([String? message]) async {
    if (_ended) return;
    _ended = true;
    _phase = VoiceCallPhase.ended;
    _note = message ?? '';
    await _cleanup();
    _notify();
  }

  void _fail(String message) {
    if (_ended) return;
    _ended = true;
    _phase = VoiceCallPhase.error;
    _note = message;
    _notify();
    unawaited(_cleanup());
  }

  void _setNote(String n) {
    _note = n;
    _notify();
  }

  Future<void> _cleanup() async {
    _ticker?.cancel();
    _ticker = null;
    await _report();
    try {
      await _mic.stop();
    } catch (_) {}
    try {
      await _live?.close();
    } catch (_) {}
    _live = null;
    try {
      await _player.close();
    } catch (_) {}
  }

  /// Usage (minutes) and, for the owner's call summary, the transcript. Once.
  Future<void> _report() async {
    if (_reported || _callId == null) return;
    _reported = true;
    final seconds = _startedAt == null
        ? 0
        : DateTime.now().difference(_startedAt!).inMilliseconds / 1000;
    try {
      await _http
          .post(Uri.parse('$_endpoint/usage'),
              headers: _json,
              body: jsonEncode({'callId': _callId, 'seconds': seconds}))
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
    var total = 0;
    final transcript = [
      for (final l in _lines)
        if (l.text.trim().isNotEmpty &&
            (total += l.text.trim().length) <= 20000)
          {'role': l.role, 'text': l.text.trim()},
    ];
    if (!transcript.any((l) => l['role'] == 'user')) return;
    final tail = transcript.length > 300
        ? transcript.sublist(transcript.length - 300)
        : transcript;
    try {
      await _http
          .post(Uri.parse('$_endpoint/summary'),
              headers: _json,
              body: jsonEncode({'callId': _callId, 'transcript': tail}))
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    unawaited(end());
    _disposed = true;
    if (_ownsHttp) _http.close();
    super.dispose();
  }
}
