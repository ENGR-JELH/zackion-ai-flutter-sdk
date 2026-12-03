import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'crypto.dart';
import 'models.dart';

/// Default Zackion AI server.
const zackionDefaultBaseUrl = 'https://zackion-ai.com';

/// Sent as `client` with chat requests, so the server applies the Mobile SDK plan feature.
const zackionClientId = 'mobile-sdk';

/// An error from the Zackion AI API, with a message safe to show the visitor.
class ZackionException implements Exception {
  /// Creates an exception.
  const ZackionException(this.message, {this.statusCode});

  /// What went wrong, in plain words.
  final String message;

  /// HTTP status, when the server answered.
  final int? statusCode;

  @override
  String toString() => 'ZackionException($statusCode): $message';
}

/// Low-level client for the public Zackion AI chat API.
///
/// Most apps use `ZackionChatController` or the ready-made widgets instead.
/// Use this directly to build a completely custom chat UI.
///
/// No custom headers are sent, so the same code works on Flutter web (CORS).
class ZackionClient {
  /// Creates a client. Pass [httpClient] to customise networking (or in tests).
  ZackionClient(
      {String baseUrl = zackionDefaultBaseUrl,
      http.Client? httpClient,
      this.timeout = const Duration(seconds: 30)})
      : baseUrl = baseUrl.endsWith('/')
            ? baseUrl.substring(0, baseUrl.length - 1)
            : baseUrl,
        _http = httpClient ?? http.Client(),
        _ownsHttp = httpClient == null;

  /// Server base URL, without a trailing slash.
  final String baseUrl;

  /// How long to wait for the server to start answering.
  final Duration timeout;

  final http.Client _http;
  final bool _ownsHttp;
  final _ciphers = <String, ZackionCipher>{};

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  static const _json = {'Content-Type': 'application/json'};

  ZackionCipher? _cipherFor(ZackionChatConfig c) {
    final key = c.encryptionKey;
    if (!c.encrypted || key == null || key.isEmpty) return null;
    return _ciphers.putIfAbsent(key, () => ZackionCipher(key));
  }

  /// Loads the chatbot's settings from its chatbot key (the `data-key` in the
  /// website embed snippet — copy it from Dashboard → Chatbots → Embed).
  Future<ZackionChatConfig> fetchConfig(String chatbotKey) async =>
      ZackionChatConfig.fromJson(await fetchConfigData(chatbotKey));

  /// The raw settings JSON behind [fetchConfig] (the chat caches it for offline use).
  Future<Map<String, dynamic>> fetchConfigData(String chatbotKey) async {
    // platform=mobile → the dashboard's mobile app style and the plan's Mobile SDK flag.
    final res = await _http
        .get(_uri('/api/embed-config/${Uri.encodeComponent(chatbotKey)}',
            {'platform': 'mobile'}))
        .timeout(timeout);
    final data = _decode(res.body);
    if (res.statusCode >= 400 || data == null) {
      throw ZackionException(
          _errorOf(data) ?? 'Could not load the chat. Please try again.',
          statusCode: res.statusCode);
    }
    if (data['notFound'] == true) {
      throw ZackionException(
          'No chatbot found for key "$chatbotKey". Copy the current key from your Zackion AI dashboard.',
          statusCode: 404);
    }
    if (data['id'] == null) {
      throw const ZackionException(
          'Could not load the chat. Please try again.');
    }
    return data;
  }

  /// Sends a visitor message and streams the AI's reply as it is written.
  ///
  /// Each [ZackionReplyUpdate.text] is the whole reply so far.
  Stream<ZackionReplyUpdate> sendMessage({
    required ZackionChatConfig config,
    required String message,
    required String visitorId,
    String? conversationId,
  }) async* {
    final cipher = _cipherFor(config);
    final req = http.Request('POST', _uri('/api/chat/${config.id}'))
      ..headers.addAll(_json);
    if (cipher != null) {
      final payload = await cipher.encryptJson({
        'message': message,
        'conversationId': conversationId,
        'visitorId': visitorId
      });
      req.body = jsonEncode({'message': payload, 'client': zackionClientId});
    } else {
      req.body = jsonEncode({
        'message': message,
        'conversationId': conversationId,
        'visitorId': visitorId,
        'stream': true,
        'client': zackionClientId
      });
    }

    final res = await _http.send(req).timeout(timeout);
    final cid = res.headers['x-conversation-id'];
    if (cid != null && cid.isNotEmpty) {
      yield ZackionReplyUpdate(conversationId: cid);
    }

    if (res.statusCode >= 400) {
      final data = _decode(await res.stream.bytesToString());
      throw ZackionException(
          _errorOf(data) ?? 'Sorry, I encountered an error. Please try again.',
          statusCode: res.statusCode);
    }

    final contentType = res.headers['content-type'] ?? '';
    if (contentType.contains('text/plain')) {
      if (cipher != null) {
        // Newline-delimited encrypted chunks: {text (whole reply so far), done, conversationId?}
        final lines =
            res.stream.transform(utf8.decoder).transform(const LineSplitter());
        await for (final line in lines) {
          if (line.trim().isEmpty) continue;
          final parsed = await cipher.decryptJson(line);
          if (parsed is! Map || parsed['text'] == null) continue;
          yield ZackionReplyUpdate(
            text: '${parsed['text']}',
            conversationId: parsed['conversationId'] as String?,
            done: parsed['done'] == true,
          );
        }
      } else {
        final buf = StringBuffer();
        await for (final chunk in res.stream.transform(utf8.decoder)) {
          buf.write(chunk);
          yield ZackionReplyUpdate(text: buf.toString());
        }
      }
      yield const ZackionReplyUpdate(done: true);
      return;
    }

    // JSON: { reply, conversationId } | { encrypted } | { reply: "", handoff: { status } }
    final data = _decode(await res.stream.bytesToString());
    if (data == null) {
      throw const ZackionException(
          'Sorry, I encountered an error. Please try again.');
    }
    if (data['encrypted'] is String && cipher != null) {
      final d = await cipher.decryptJson(data['encrypted'] as String);
      if (d is Map) {
        yield ZackionReplyUpdate(
            text: '${d['reply'] ?? ''}',
            conversationId: d['conversationId'] as String?,
            done: true);
        return;
      }
    }
    if (data['handoff'] is Map) {
      yield ZackionReplyUpdate(
        conversationId: data['conversationId'] as String?,
        handoff: ZackionHandoffStatus.parse((data['handoff'] as Map)['status']),
        done: true,
      );
      return;
    }
    if (data['reply'] is String) {
      yield ZackionReplyUpdate(
          text: data['reply'] as String,
          conversationId: data['conversationId'] as String?,
          done: true);
      return;
    }
    throw ZackionException(
        _errorOf(data) ?? 'Sorry, I encountered an error. Please try again.');
  }

  /// Asks for a team member to join (live hand-off via the owner's Telegram).
  Future<ZackionHandoffResult> requestHandoff(
      {required ZackionChatConfig config,
      required String visitorId,
      String? conversationId}) async {
    final res = await _http
        .post(_uri('/api/chat/${config.id}/handoff'),
            headers: _json,
            body: jsonEncode(
                {'conversationId': conversationId, 'visitorId': visitorId}))
        .timeout(timeout);
    final data = _decode(res.body);
    if (res.statusCode >= 400 || data == null) {
      throw ZackionException(
          _errorOf(data) ??
              "Sorry, I couldn't reach the team right now. Please try again in a moment.",
          statusCode: res.statusCode);
    }
    return ZackionHandoffResult(
      status: ZackionHandoffStatus.parse(data['status']),
      conversationId: data['conversationId'] as String?,
      notice: data['notice'] as String?,
    );
  }

  /// Hand-off status and team replies written after [after].
  Future<ZackionHandoffUpdate> pollHandoff({
    required ZackionChatConfig config,
    required String conversationId,
    required String visitorId,
    required DateTime after,
  }) async {
    final res = await _http
        .get(_uri('/api/chat/${config.id}/handoff', {
          'conversationId': conversationId,
          'visitorId': visitorId,
          'after': after.toUtc().toIso8601String()
        }))
        .timeout(timeout);
    final data = _decode(res.body);
    if (res.statusCode >= 400 || data == null) {
      throw ZackionException(_errorOf(data) ?? 'Could not check for replies.',
          statusCode: res.statusCode);
    }
    List raw = data['messages'] is List ? data['messages'] as List : const [];
    final cipher = _cipherFor(config);
    if (data['encryptedMessages'] is String && cipher != null) {
      final d = await cipher.decryptJson(data['encryptedMessages'] as String);
      if (d is List) raw = d;
    }
    return ZackionHandoffUpdate(
      status: ZackionHandoffStatus.parse(data['status']),
      notice: data['notice'] as String?,
      messages: [
        for (final m in raw)
          if (m is Map && m['content'] is String)
            (
              id: '${m['id'] ?? m['at'] ?? ''}',
              content: m['content'] as String,
              at: '${m['at'] ?? ''}'
            ),
      ],
    );
  }

  /// Services, timezone and open dates for the booking form.
  Future<ZackionBookingOptions> bookingOptions(ZackionChatConfig config) async {
    final res =
        await _http.get(_uri('/api/booking/${config.id}')).timeout(timeout);
    final data = _decode(res.body);
    if (res.statusCode == 404 || data?['enabled'] == false) {
      throw const ZackionException('Online booking is not available right now.',
          statusCode: 404);
    }
    if (res.statusCode >= 400 || data == null) {
      throw ZackionException(
          _errorOf(data) ?? 'Could not load booking. Please try again.',
          statusCode: res.statusCode);
    }
    return ZackionBookingOptions(
      timezone: '${data['timezone'] ?? 'UTC'}',
      services: [
        for (final s in (data['services'] as List? ?? const []))
          if (s is Map<String, dynamic>) ZackionBookingService.fromJson(s),
      ],
      dates: [for (final d in (data['dates'] as List? ?? const [])) '$d'],
    );
  }

  /// Open start times for [serviceId] on [date] (`YYYY-MM-DD`).
  Future<List<ZackionBookingSlot>> bookingSlots(ZackionChatConfig config,
      {required String serviceId, required String date}) async {
    final res = await _http
        .get(_uri('/api/booking/${config.id}/slots',
            {'serviceId': serviceId, 'date': date}))
        .timeout(timeout);
    final data = _decode(res.body);
    if (res.statusCode >= 400 || data == null) {
      throw ZackionException(
          _errorOf(data) ?? 'Could not load times. Please try again.',
          statusCode: res.statusCode);
    }
    return [
      for (final s in (data['slots'] as List? ?? const []))
        if (s is Map)
          ZackionBookingSlot(start: '${s['start']}', label: '${s['label']}'),
    ];
  }

  /// Books [slot]. The server re-checks the time, so it can still fail with
  /// "that time was just taken" (409).
  Future<ZackionBooking> createBooking(
    ZackionChatConfig config, {
    required String serviceId,
    required ZackionBookingSlot slot,
    required ZackionVisitorDetails visitor,
    String? conversationId,
  }) async {
    final res = await _http
        .post(
          _uri('/api/booking/${config.id}'),
          headers: _json,
          body: jsonEncode({
            'serviceId': serviceId,
            'start': slot.start,
            'name': visitor.name,
            'email': visitor.email,
            if (visitor.phone != null && visitor.phone!.trim().isNotEmpty)
              'phone': visitor.phone,
            if (visitor.notes != null && visitor.notes!.trim().isNotEmpty)
              'notes': visitor.notes,
            if (conversationId != null) 'conversationId': conversationId,
          }),
        )
        .timeout(timeout);
    final data = _decode(res.body);
    final b = data?['booking'];
    if (res.statusCode >= 400 || b is! Map) {
      throw ZackionException(
          _errorOf(data) ?? 'Could not book. Please try again.',
          statusCode: res.statusCode);
    }
    return ZackionBooking(
        id: '${b['id']}',
        serviceName: '${b['serviceName']}',
        when: '${b['when']}',
        email: '${b['email']}');
  }

  /// Asks the server to pick up contact details from the conversation (for
  /// chatbots with lead capture on). Best-effort: errors are ignored.
  Future<void> captureLead(
      ZackionChatConfig config, String conversationId) async {
    try {
      await _http
          .post(_uri('/api/leads/capture'),
              headers: _json,
              body: jsonEncode(
                  {'chatbotId': config.id, 'conversationId': conversationId}))
          .timeout(timeout);
    } catch (_) {
      // Non-critical.
    }
  }

  /// Closes the underlying HTTP client if this client created it.
  void close() {
    if (_ownsHttp) _http.close();
  }

  static Map<String, dynamic>? _decode(String body) {
    try {
      final v = jsonDecode(body);
      return v is Map<String, dynamic> ? v : null;
    } catch (_) {
      return null;
    }
  }

  static String? _errorOf(Map<String, dynamic>? data) {
    final e = data?['error'];
    return e is String && e.isNotEmpty ? e : null;
  }
}
