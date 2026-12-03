import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:zackion_ai/zackion_ai.dart';
import 'package:zackion_ai_voice/src/live.dart';
import 'package:zackion_ai_voice/zackion_ai_voice.dart';

/// In-memory WebSocket: what the app sends lands in [sent]; [serverSend] pushes to the app.
class FakeSocket with StreamChannelMixin<dynamic> implements WebSocketChannel {
  FakeSocket(this.uri, this.protocols, {this.onSend});
  final Uri uri;
  final Iterable<String>? protocols;
  final void Function(FakeSocket s, Map<String, dynamic> m)? onSend;
  final sent = <Map<String, dynamic>>[];
  final _in = StreamController<dynamic>();
  int? _closeCode;

  void serverSend(Map<String, dynamic> m) => _in.add(jsonEncode(m));
  void serverClose([int code = 1000]) {
    _closeCode = code;
    _in.close();
  }

  @override
  Stream<dynamic> get stream => _in.stream;
  @override
  late final WebSocketSink sink = _Sink(this);
  @override
  Future<void> get ready => Future.value();
  @override
  int? get closeCode => _closeCode;
  @override
  String? get closeReason => null;
  @override
  String? get protocol => protocols?.first;
}

class _Sink implements WebSocketSink {
  _Sink(this.s);
  final FakeSocket s;
  @override
  void add(dynamic data) {
    final m = jsonDecode(data as String) as Map<String, dynamic>;
    s.sent.add(m);
    s.onSend?.call(s, m);
  }

  @override
  Future close([int? closeCode, String? closeReason]) async {
    if (!s._in.isClosed) s.serverClose(closeCode ?? 1000);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future addStream(Stream stream) async {}
  @override
  Future get done => Future.value();
}

class FakeMic implements VoiceMic {
  bool allow = true, started = false, stopped = false, muted = false;
  void Function(Uint8List)? onChunk;
  @override
  Future<bool> requestPermission() async => allow;
  @override
  Future<void> start(void Function(Uint8List pcm16k) cb) async {
    started = true;
    onChunk = cb;
  }

  @override
  Future<void> setMuted(bool m) async => muted = m;
  @override
  Future<void> stop() async => stopped = true;
}

class FakePlayer implements VoicePlayer {
  final played = <Uint8List>[];
  int interrupts = 0;
  bool closed = false;
  @override
  Future<void> setup() async {}
  @override
  void play(Uint8List pcm24k) => played.add(pcm24k);
  @override
  Future<void> interrupt() async => interrupts++;
  @override
  Future<void> close() async => closed = true;
}

const callId = '11111111-2222-3333-4444-555555555555';

class Server {
  Server({this.tokenStatus = 200, this.provider = 'gemini'});
  final int tokenStatus;
  final String provider;
  final posts = <String, Map<String, dynamic>>{};

  late final http.Client client = MockClient((req) async {
    final p = req.url.path;
    if (p.startsWith('/api/embed-config/')) {
      return http.Response(
          jsonEncode({
            'id': 'bot_1',
            'name': 'Shop',
            'headerTitle': 'Shop',
            'voiceCallEnabled': true,
            'voiceTitle': 'Ava'
          }),
          200);
    }
    if (req.method == 'POST') {
      posts[p.split('/').last] = jsonDecode(req.body) as Map<String, dynamic>;
    }
    if (p.endsWith('/token')) {
      return tokenStatus == 200
          ? http.Response(
              jsonEncode({
                'provider': provider,
                'token': 'tok_123',
                'model': 'gemini-live-x',
                'callId': callId,
                'maxSeconds': 600
              }),
              200)
          : http.Response(
              jsonEncode(
                  {'error': "Voice calls aren't available for this chatbot."}),
              tokenStatus);
    }
    if (p.endsWith('/tool')) {
      return http.Response(jsonEncode({'result': 'We open at 9am.'}), 200);
    }
    return http.Response(jsonEncode({'ok': true}), 200);
  });
}

Future<ZackionChatController> chatFor(Server s) async {
  final c = ZackionChatController(
      chatbotKey: 'k',
      client: ZackionClient(baseUrl: 'https://api.test', httpClient: s.client),
      persist: false);
  await c.init();
  return c;
}

Future<void> flush() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Gemini Live protocol', () {
    test('setup, audio, transcripts, tool call, sends', () async {
      late FakeSocket sock;
      final audio = <Uint8List>[],
          user = <String>[],
          ai = <String>[],
          tools = <String>[];
      final live = await connectLive(
        const VoiceSession(
            provider: 'gemini', token: 'tok', model: 'gemini-live-x'),
        LiveHandlers(
          onAudio: audio.add,
          onInterrupted: () {},
          onUserText: user.add,
          onAiText: ai.add,
          onTurnComplete: () {},
          onToolCall: (id, name, args) =>
              tools.add('$id:$name:${args['query']}'),
          onClose: (_) {},
        ),
        connector: (uri, protocols) =>
            sock = FakeSocket(uri, protocols, onSend: (s, m) {
          if (m.containsKey('setup')) {
            scheduleMicrotask(() => s.serverSend({'setupComplete': {}}));
          }
        }),
      );
      expect(sock.uri.path, contains('BidiGenerateContentConstrained'));
      expect(sock.uri.queryParameters['access_token'], 'tok');
      expect(sock.sent.first['setup']['model'], 'models/gemini-live-x');

      sock.serverSend({
        'serverContent': {
          'modelTurn': {
            'parts': [
              {
                'inlineData': {
                  'data': base64Encode([1, 0, 2, 0]),
                  'mimeType': 'audio/pcm;rate=24000'
                },
              },
            ],
          },
          'inputTranscription': {'text': 'When do'},
          'outputTranscription': {'text': 'Hello'},
        },
      });
      sock.serverSend({
        'toolCall': {
          'functionCalls': [
            {
              'id': 'c1',
              'name': 'search_knowledge',
              'args': {'query': 'hours'},
            },
          ],
        },
      });
      await flush();
      expect(audio.single, [1, 0, 2, 0]);
      expect(user, ['When do']);
      expect(ai, ['Hello']);
      expect(tools, ['c1:search_knowledge:hours']);

      live.sendAudio(Uint8List.fromList([5, 0]));
      live.sendToolResult('c1', 'search_knowledge', 'We open at 9am.');
      live.sendText('(greet)');
      expect(sock.sent[1]['realtimeInput']['audio']['mimeType'],
          'audio/pcm;rate=16000');
      expect(
          sock.sent[2]['toolResponse']['functionResponses'][0]['response']
              ['result'],
          'We open at 9am.');
      expect(sock.sent[3]['clientContent']['turns'][0]['parts'][0]['text'],
          '(greet)');
    });
  });

  group('OpenAI Realtime protocol', () {
    test('subprotocol auth, audio, tool names, upsampled mic', () async {
      late FakeSocket sock;
      final audio = <Uint8List>[], tools = <String>[];
      final live = await connectLive(
        const VoiceSession(
            provider: 'openai', token: 'sec', model: 'gpt-realtime'),
        LiveHandlers(
          onAudio: audio.add,
          onInterrupted: () {},
          onUserText: (_) {},
          onAiText: (_) {},
          onTurnComplete: () {},
          onToolCall: (id, name, args) => tools.add('$id:$name'),
          onClose: (_) {},
        ),
        connector: (uri, protocols) => sock = FakeSocket(uri, protocols),
      );
      expect(sock.protocols, ['realtime', 'openai-insecure-api-key.sec']);
      sock.serverSend({
        'type': 'response.output_audio.delta',
        'delta': base64Encode([9, 0])
      });
      sock.serverSend({
        'type': 'response.output_item.added',
        'item': {
          'type': 'function_call',
          'call_id': 'x1',
          'name': 'search_knowledge'
        },
      });
      sock.serverSend({
        'type': 'response.function_call_arguments.done',
        'call_id': 'x1',
        'arguments': '{"query":"hours"}'
      });
      await flush();
      expect(audio.single, [9, 0]);
      expect(tools, ['x1:search_knowledge']);

      live.sendAudio(Uint8List(320)); // 160 samples @16k
      final appended = base64Decode(sock.sent.first['audio'] as String);
      expect(appended.length, 480, reason: '240 samples @24k');
    });
  });

  group('call flow', () {
    test(
        'token → greeting → transcript → tool → hang up reports usage and summary',
        () async {
      final server = Server();
      final chat = await chatFor(server);
      final mic = FakeMic(), player = FakePlayer();
      late FakeSocket sock;
      final call = ZackionVoiceCall(chat,
          httpClient: server.client,
          mic: mic,
          player: player, connector: (uri, protocols) {
        return sock = FakeSocket(uri, protocols, onSend: (s, m) {
          if (m.containsKey('setup')) {
            scheduleMicrotask(() => s.serverSend({'setupComplete': {}}));
          }
        });
      });
      await call.start();
      expect(server.posts['token'], {'client': 'mobile-sdk'});
      expect(call.phase, VoiceCallPhase.live);
      expect(mic.started, isTrue);
      expect(sock.sent.last['clientContent']['turns'][0]['parts'][0]['text'],
          contains('Greet them'));

      sock.serverSend({
        'serverContent': {
          'inputTranscription': {'text': 'When do you open?'},
        },
      });
      sock.serverSend({
        'serverContent': {
          'outputTranscription': {'text': 'Let me check.'},
          'turnComplete': true,
        },
      });
      sock.serverSend({
        'toolCall': {
          'functionCalls': [
            {
              'id': 'c1',
              'name': 'search_knowledge',
              'args': {'query': 'hours'},
            },
          ],
        },
      });
      await flush();
      expect(call.lines.map((l) => '${l.role}:${l.text}'),
          ['user:When do you open?', 'ai:Let me check.']);
      expect(server.posts['tool'], {
        'callId': callId,
        'name': 'search_knowledge',
        'args': {'query': 'hours'},
      });
      expect(
          sock.sent.last['toolResponse']['functionResponses'][0]['response']
              ['result'],
          'We open at 9am.');

      // Mic chunks reach the provider; mute stops them and tells Gemini.
      mic.onChunk!(Uint8List.fromList([1, 0]));
      expect(sock.sent.last['realtimeInput']['audio'], isNotNull);
      await call.toggleMute();
      expect(mic.muted, isTrue);
      expect(sock.sent.last['realtimeInput']['audioStreamEnd'], isTrue);

      await call.end();
      expect(call.phase, VoiceCallPhase.ended);
      expect(server.posts['usage']!['callId'], callId);
      expect(server.posts['summary']!['transcript'], [
        {'role': 'user', 'text': 'When do you open?'},
        {'role': 'ai', 'text': 'Let me check.'},
      ]);
      expect(mic.stopped && player.closed, isTrue);
    });

    test('server refusal and blocked mic show clear messages', () async {
      final refused = ZackionVoiceCall(await chatFor(Server(tokenStatus: 403)),
          httpClient: Server(tokenStatus: 403).client,
          mic: FakeMic(),
          player: FakePlayer(),
          connector: (u, p) => FakeSocket(u, p));
      await refused.start();
      expect(refused.phase, VoiceCallPhase.error);
      expect(refused.note, contains("aren't available"));

      final noMic = ZackionVoiceCall(await chatFor(Server()),
          httpClient: Server().client,
          mic: FakeMic()..allow = false,
          player: FakePlayer());
      await noMic.start();
      expect(noMic.phase, VoiceCallPhase.error);
      expect(noMic.note, contains('Microphone access was blocked'));
    });
  });

  testWidgets(
      'call button appears in the chat header only with voice added and on',
      (t) async {
    final server = Server();
    final chat = ZackionChatController(
        chatbotKey: 'k',
        client: ZackionClient(
            baseUrl: 'https://api.test', httpClient: server.client),
        persist: false);
    await t.pumpWidget(
        MaterialApp(home: Scaffold(body: ZackionChatView(controller: chat))));
    await t.runAsync(chat.init);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('zackion_call_button')), findsNothing,
        reason: 'voice package not added');

    ZackionAI.voice = ZackionVoice();
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ZackionChatView(key: UniqueKey(), controller: chat))));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('zackion_call_button')), findsOneWidget);
    ZackionAI.voice = null;
  });
}
