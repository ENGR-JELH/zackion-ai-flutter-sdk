import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:web_socket_channel/web_socket_channel.dart';

// One connection for both voice providers, a Dart port of Zackion-AI's
// lib/voice/live.ts. The token route picks the provider; the call only uses
// this interface.
//   gemini → Gemini Live (16 kHz PCM in, 24 kHz PCM out)
//   openai → OpenAI Realtime (24 kHz PCM both ways; the 16 kHz mic is upsampled)

/// Opens a WebSocket (replaceable in tests).
typedef WebSocketConnector = WebSocketChannel Function(
    Uri uri, Iterable<String>? protocols);

WebSocketChannel _defaultConnector(Uri uri, Iterable<String>? protocols) =>
    WebSocketChannel.connect(uri, protocols: protocols);

/// What the token route returned.
class VoiceSession {
  /// Creates a session.
  const VoiceSession(
      {required this.provider, required this.token, required this.model});

  /// `gemini` or `openai`.
  final String provider;

  /// Single-use token (prompt, tools and voice are locked into it server-side).
  final String token;

  /// Provider model id.
  final String model;
}

/// Callbacks from the live call.
class LiveHandlers {
  /// Creates handlers.
  const LiveHandlers({
    required this.onAudio,
    required this.onInterrupted,
    required this.onUserText,
    required this.onAiText,
    required this.onTurnComplete,
    required this.onToolCall,
    required this.onClose,
    this.onGoAway,
  });

  /// 16-bit PCM at 24 kHz to play.
  final void Function(Uint8List pcm24k) onAudio;

  /// The caller talked over the assistant: drop queued audio.
  final void Function() onInterrupted;

  /// Transcript of what the caller said (pieces).
  final void Function(String text) onUserText;

  /// Transcript of what the assistant said (pieces).
  final void Function(String text) onAiText;

  /// The assistant finished a turn.
  final void Function() onTurnComplete;

  /// The model wants a tool run (knowledge search).
  final void Function(String id, String name, Map<String, dynamic> args)
      onToolCall;

  /// The connection closed (`normal` = closed on purpose).
  final void Function(bool normal) onClose;

  /// The provider will end the session soon.
  final void Function()? onGoAway;
}

/// A connected call.
abstract class LiveCall {
  /// Sends 16-bit PCM mic audio at 16 kHz.
  void sendAudio(Uint8List pcm16k);

  /// Sends a complete user turn as text (the opening greeting).
  void sendText(String text);

  /// Returns a tool's result.
  void sendToolResult(String id, String name, String result);

  /// The mic was muted.
  void endAudio();

  /// Hangs up.
  Future<void> close();
}

/// Connects to the provider in [session].
Future<LiveCall> connectLive(VoiceSession session, LiveHandlers h,
        {WebSocketConnector connector = _defaultConnector}) =>
    session.provider == 'openai'
        ? _connectOpenAi(session, h, connector)
        : _connectGemini(session, h, connector);

Map<String, dynamic>? _decode(dynamic data) {
  try {
    final text = data is String ? data : utf8.decode(data as List<int>);
    final v = jsonDecode(text);
    return v is Map<String, dynamic> ? v : null;
  } catch (_) {
    return null;
  }
}

class _SocketCall implements LiveCall {
  _SocketCall(this.ws, this.onAudioSend, this.onText, this.onTool, this.onEnd);
  final WebSocketChannel ws;
  final void Function(Uint8List) onAudioSend;
  final void Function(String) onText;
  final void Function(String, String, String) onTool;
  final void Function() onEnd;
  bool closed = false;

  @override
  void sendAudio(Uint8List pcm16k) => onAudioSend(pcm16k);
  @override
  void sendText(String text) => onText(text);
  @override
  void sendToolResult(String id, String name, String result) =>
      onTool(id, name, result);
  @override
  void endAudio() => onEnd();
  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    await ws.sink.close(1000);
  }
}

Future<LiveCall> _connectGemini(
    VoiceSession s, LiveHandlers h, WebSocketConnector connect) async {
  // Ephemeral tokens use the "Constrained" endpoint; the setup is locked into the token.
  final uri = Uri.parse('wss://generativelanguage.googleapis.com/ws/'
      'google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContentConstrained?access_token=${Uri.encodeComponent(s.token)}');
  final ws = connect(uri, null);
  await ws.ready;
  void send(Map<String, dynamic> m) {
    try {
      ws.sink.add(jsonEncode(m));
    } catch (_) {}
  }

  final setupDone = Completer<void>();
  var normalClose = false;
  late final _SocketCall call;
  ws.stream.listen(
    (data) {
      final m = _decode(data);
      if (m == null) return;
      if (m.containsKey('setupComplete') && !setupDone.isCompleted) {
        setupDone.complete();
      }
      final sc = m['serverContent'];
      if (sc is Map) {
        final turn = sc['modelTurn'];
        if (turn is Map && turn['parts'] is List) {
          for (final p in turn['parts'] as List) {
            if (p is! Map) continue;
            final inline = p['inlineData'];
            final d = inline is Map ? inline['data'] : null;
            if (d is String) h.onAudio(base64Decode(d));
          }
        }
        if (sc['interrupted'] == true) h.onInterrupted();
        final inT = (sc['inputTranscription'] as Map?)?['text'];
        if (inT is String && inT.isNotEmpty) h.onUserText(inT);
        final outT = (sc['outputTranscription'] as Map?)?['text'];
        if (outT is String && outT.isNotEmpty) h.onAiText(outT);
        if (sc['turnComplete'] == true) h.onTurnComplete();
      }
      final tc = m['toolCall'];
      if (tc is Map && tc['functionCalls'] is List) {
        for (final c in tc['functionCalls'] as List) {
          if (c is! Map) continue;
          h.onToolCall('${c['id'] ?? ''}', '${c['name'] ?? ''}',
              (c['args'] as Map?)?.cast<String, dynamic>() ?? {});
        }
      }
      if (m.containsKey('goAway')) h.onGoAway?.call();
    },
    onDone: () {
      if (!setupDone.isCompleted) {
        setupDone.completeError(StateError("Couldn't connect the call."));
      }
      normalClose = call.closed || ws.closeCode == 1000;
      h.onClose(normalClose);
    },
    onError: (_) {},
  );

  call = _SocketCall(
    ws,
    (pcm) => send({
      'realtimeInput': {
        'audio': {
          'data': base64Encode(pcm),
          'mimeType': 'audio/pcm;rate=16000'
        },
      },
    }),
    (text) => send({
      'clientContent': {
        'turns': [
          {
            'role': 'user',
            'parts': [
              {'text': text},
            ],
          },
        ],
        'turnComplete': true,
      },
    }),
    (id, name, result) => send({
      'toolResponse': {
        'functionResponses': [
          {
            'id': id,
            'name': name,
            'response': {'result': result},
          },
        ],
      },
    }),
    () => send({
      'realtimeInput': {'audioStreamEnd': true},
    }),
  );

  send({
    'setup': {
      'model': s.model.startsWith('models/') ? s.model : 'models/${s.model}',
      'generationConfig': {
        'responseModalities': ['AUDIO'],
      },
    },
  });
  await setupDone.future.timeout(const Duration(seconds: 15));
  return call;
}

/// 16 kHz → 24 kHz (×1.5) linear interpolation on 16-bit PCM, like the website.
Uint8List upsample16kTo24k(Uint8List pcm) {
  final input =
      pcm.buffer.asInt16List(pcm.offsetInBytes, pcm.lengthInBytes ~/ 2);
  final out = Int16List((input.length * 3) ~/ 2);
  for (var i = 0; i < out.length; i++) {
    final pos = (i * 2) / 3;
    final j = pos.floor();
    final a = j < input.length ? input[j] : 0;
    final b = j + 1 < input.length ? input[j + 1] : a;
    out[i] = (a + (b - a) * (pos - j)).round();
  }
  return out.buffer.asUint8List();
}

Future<LiveCall> _connectOpenAi(
    VoiceSession s, LiveHandlers h, WebSocketConnector connect) async {
  // The short-lived client secret goes in the subprotocol (works on every platform).
  final ws = connect(
    Uri.parse(
        'wss://api.openai.com/v1/realtime?model=${Uri.encodeComponent(s.model)}'),
    ['realtime', 'openai-insecure-api-key.${s.token}'],
  );
  await ws.ready.timeout(const Duration(seconds: 15));
  final toolNames = <String, String>{};
  void send(Map<String, dynamic> m) {
    try {
      ws.sink.add(jsonEncode(m));
    } catch (_) {}
  }

  late final _SocketCall call;
  ws.stream.listen(
    (data) {
      final ev = _decode(data);
      if (ev == null) return;
      switch (ev['type']) {
        case 'response.output_audio.delta':
        case 'response.audio.delta':
          if (ev['delta'] is String) {
            h.onAudio(base64Decode(ev['delta'] as String));
          }
        case 'response.output_audio_transcript.delta':
        case 'response.audio_transcript.delta':
          if (ev['delta'] is String) h.onAiText(ev['delta'] as String);
        case 'conversation.item.input_audio_transcription.completed':
          final t = ev['transcript'];
          if (t is String && t.trim().isNotEmpty) h.onUserText(t);
        case 'input_audio_buffer.speech_started':
          h.onInterrupted();
        case 'response.output_item.added':
          final item = ev['item'];
          if (item is Map &&
              item['type'] == 'function_call' &&
              item['call_id'] != null &&
              item['name'] != null) {
            toolNames['${item['call_id']}'] = '${item['name']}';
          }
        case 'response.function_call_arguments.done':
          final id = '${ev['call_id'] ?? ''}';
          Map<String, dynamic> args = {};
          try {
            args = (jsonDecode('${ev['arguments'] ?? '{}'}') as Map)
                .cast<String, dynamic>();
          } catch (_) {}
          h.onToolCall(id, '${ev['name'] ?? toolNames[id] ?? ''}', args);
        case 'response.done':
          h.onTurnComplete();
      }
    },
    onDone: () => h.onClose(call.closed || ws.closeCode == 1000),
    onError: (_) {},
  );

  call = _SocketCall(
    ws,
    (pcm) => send({
      'type': 'input_audio_buffer.append',
      'audio': base64Encode(upsample16kTo24k(pcm))
    }),
    (text) {
      send({
        'type': 'conversation.item.create',
        'item': {
          'type': 'message',
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': text},
          ],
        },
      });
      send({'type': 'response.create'});
    },
    (id, _, result) {
      send({
        'type': 'conversation.item.create',
        'item': {
          'type': 'function_call_output',
          'call_id': id,
          'output': jsonEncode({'result': result})
        },
      });
      send({'type': 'response.create'});
    },
    // Server-side voice activity detection handles pauses.
    () {},
  );
  return call;
}
