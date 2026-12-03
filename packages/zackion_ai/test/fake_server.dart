import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zackion_ai/src/crypto.dart';

const testKey =
    '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff';

/// A stand-in for the Zackion AI API with the same response shapes.
class FakeServer {
  FakeServer(
      {this.encrypted = false,
      this.booking = false,
      this.handoff = false,
      this.reply = 'Hello! How can I help?'});

  bool encrypted;
  bool booking;
  bool handoff;
  String reply;

  /// When set, the next chat message is answered as "handed off".
  bool handedOff = false;
  String handoffStatus = 'none';
  final List<Map<String, dynamic>> teamMessages = [];
  final List<http.BaseRequest> requests = [];
  final List<dynamic> chatBodies = [];

  /// Chat request bodies as sent (before decryption).
  final List<Map<String, dynamic>> rawChatBodies = [];
  final List<Map<String, dynamic>> bookings = [];
  int chatStatus = 200;

  /// Simulates no network: every request fails without an answer.
  bool offline = false;

  late final http.Client client = MockClient.streaming(_handle);

  /// Extra embed-config fields (dashboard style settings) for a test.
  Map<String, dynamic> style = {};

  Map<String, dynamic> get config => {
        ...style,
        'id': 'bot_123',
        'name': 'Test Shop',
        'welcomeMessage': 'Hi! {"suggestions": ["Prices?", "Hours?"]}',
        'themeColor': '#074eb9',
        'headerTitle': 'Shop Assistant',
        'encrypted': encrypted,
        if (encrypted) 'encryptionKey': testKey,
        'bookingEnabled': booking,
        'handoffEnabled': handoff,
        'chatWidgetCharLimit': 0,
      };

  Future<http.StreamedResponse> _handle(
      http.BaseRequest req, http.ByteStream body) async {
    requests.add(req);
    if (offline) throw http.ClientException('Failed host lookup', req.url);
    final path = req.url.path;
    final raw = await body.bytesToString();
    final json = raw.isEmpty ? null : jsonDecode(raw);
    final cipher = ZackionCipher(testKey);

    http.StreamedResponse jsonRes(Object data, [int status = 200]) =>
        http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(data))), status,
            headers: {'content-type': 'application/json'});

    if (path == '/api/embed-config/good-key') return jsonRes(config);
    if (path.startsWith('/api/embed-config/')) {
      return jsonRes({'notFound': true, 'embedType': 'iframe'});
    }

    if (path == '/api/chat/bot_123' && req.method == 'POST') {
      rawChatBodies.add(Map<String, dynamic>.from(json));
      chatBodies.add(encrypted
          ? await cipher.decryptJson((json as Map)['message'] as String)
          : json);
      if (chatStatus != 200) {
        return jsonRes({
          'error': 'You are sending messages too quickly. Please wait a moment.'
        }, chatStatus);
      }
      if (handedOff) {
        return jsonRes({
          'reply': '',
          'handoff': {'status': handoffStatus},
          'conversationId': 'conv_abcdef'
        });
      }
      if (encrypted) {
        // Newline-delimited encrypted chunks with the whole text so far.
        final half = reply.substring(0, reply.length ~/ 2);
        final lines = [
          await cipher.encryptJson({'text': half, 'done': false}),
          await cipher.encryptJson(
              {'text': reply, 'done': true, 'conversationId': 'conv_abcdef'}),
        ];
        return http.StreamedResponse(
            Stream.fromIterable(lines.map((l) => utf8.encode('$l\n'))), 200,
            headers: {'content-type': 'text/plain; charset=utf-8'});
      }
      final words = reply.split(' ');
      return http.StreamedResponse(
        Stream.fromIterable([
          for (var i = 0; i < words.length; i++)
            utf8.encode(i == 0 ? words[i] : ' ${words[i]}')
        ]),
        200,
        headers: {
          'content-type': 'text/plain; charset=utf-8',
          'x-conversation-id': 'conv_abcdef'
        },
      );
    }

    if (path == '/api/chat/bot_123/handoff') {
      if (req.method == 'POST') {
        handoffStatus = 'requested';
        return jsonRes({
          'conversationId': 'conv_abcdef',
          'status': 'requested',
          'notice': "I've asked a team member to join."
        });
      }
      final msgs = List.of(teamMessages);
      teamMessages.clear();
      if (encrypted && msgs.isNotEmpty) {
        return jsonRes({
          'status': handoffStatus,
          'notice': null,
          'messages': [],
          'encryptedMessages': await cipher.encryptJson(msgs)
        });
      }
      return jsonRes({
        'status': handoffStatus,
        'notice': handoffStatus == 'none'
            ? 'The team member has left the chat.'
            : null,
        'messages': msgs
      });
    }

    if (path == '/api/booking/bot_123') {
      if (!booking) return jsonRes({'enabled': false}, 404);
      if (req.method == 'GET') {
        return jsonRes({
          'enabled': true,
          'timezone': 'Asia/Manila',
          'services': [
            {
              'id': 'svc_1',
              'name': 'Haircut',
              'durationMin': 30,
              'priceLabel': '₱300'
            },
          ],
          'dates': ['2026-12-08', '2026-12-09'],
        });
      }
      final b = json as Map<String, dynamic>;
      bookings.add(b);
      return jsonRes({
        'ok': true,
        'booking': {
          'id': 'bk_1',
          'serviceName': 'Haircut',
          'when': 'Tue, Dec 8, 10:00 AM',
          'email': b['email']
        },
      }, 201);
    }
    if (path == '/api/booking/bot_123/slots') {
      return jsonRes({
        'slots': [
          {'start': '2026-12-08T02:00:00.000Z', 'label': '10:00 AM'},
          {'start': '2026-12-08T02:30:00.000Z', 'label': '10:30 AM'},
        ],
      });
    }
    if (path == '/api/leads/capture') return jsonRes({'ok': true});
    return jsonRes({'error': 'Not found'}, 404);
  }
}
