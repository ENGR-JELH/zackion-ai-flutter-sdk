import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zackion_ai/zackion_ai.dart';

import 'fake_server.dart';

ZackionChatController make(FakeServer s,
        {String key = 'good-key', bool persist = true}) =>
    ZackionChatController(
      chatbotKey: key,
      client: ZackionClient(baseUrl: 'https://api.test', httpClient: s.client),
      persist: persist,
      handoffPollInterval: const Duration(milliseconds: 20),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('loads config and shows welcome suggestions', () async {
    final c = make(FakeServer());
    await c.init();
    expect(c.status, ZackionChatStatus.ready);
    expect(c.config!.headerTitle, 'Shop Assistant');
    expect(c.welcomeText, 'Hi!');
    expect(c.suggestions, ['Prices?', 'Hours?']);
  });

  test('unknown key shows a clear error', () async {
    final c = make(FakeServer(), key: 'nope');
    await c.init();
    expect(c.status, ZackionChatStatus.error);
    expect(c.error, contains('No chatbot found'));
  });

  test('streams a plain reply and remembers the conversation', () async {
    final s = FakeServer(reply: 'We open at 9am every day.');
    final c = make(s);
    await c.init();
    final seen = <String>[];
    c.addListener(() {
      if (c.messages.isNotEmpty) seen.add(c.messages.last.content);
    });
    await c.send('  When do you open?  ');

    expect(c.messages.map((m) => m.content),
        ['When do you open?', 'We open at 9am every day.']);
    expect(c.conversationId, 'conv_abcdef');
    expect(
        seen.where((t) =>
            t.isNotEmpty &&
            t != 'We open at 9am every day.' &&
            t != 'When do you open?'),
        isNotEmpty,
        reason: 'reply should arrive in pieces');
    final body = s.chatBodies.single as Map;
    expect(body['message'], 'When do you open?');
    expect(body['stream'], true);
    expect(body['visitorId'], matches(r'^visitor_[a-z0-9]{12}$'));

    // A new controller (app restart) picks up the same chat and visitor.
    final again = make(s);
    await again.init();
    expect(again.messages, hasLength(2));
    expect(again.conversationId, 'conv_abcdef');
    expect(again.visitorId, c.visitorId);
    await again.send('Thanks');
    expect((s.chatBodies.last as Map)['conversationId'], 'conv_abcdef');
  });

  test('encrypted plans: request is encrypted, reply is decrypted', () async {
    final s = FakeServer(encrypted: true, reply: 'Secret hello there');
    final c = make(s);
    await c.init();
    await c.send('hi');
    expect(c.messages.last.content, 'Secret hello there');
    expect(c.conversationId, 'conv_abcdef');
    expect((s.chatBodies.single as Map)['message'], 'hi');
  });

  test('server errors show the server message', () async {
    final s = FakeServer()..chatStatus = 429;
    final c = make(s);
    await c.init();
    await c.send('hi');
    expect(c.messages.last.error, isTrue);
    expect(c.messages.last.content, contains('too quickly'));
    expect(c.sending, isFalse);
  });

  test('[[BOOKING]] marks the message that shows the booking form', () async {
    final c = make(FakeServer(
        booking: true, reply: 'Sure, pick a time below.\n[[BOOKING]]'));
    await c.init();
    await c.send('Can I book?');
    expect(c.bookingMessageIndex, 1);
    expect(c.displayTextAt(1), 'Sure, pick a time below.');
  });

  test('[[BOOKING]] is ignored when booking is off', () async {
    final c = make(FakeServer(reply: 'Ok [[BOOKING]]'));
    await c.init();
    await c.send('book');
    expect(c.bookingMessageIndex, -1);
  });

  test('[[HANDOFF]] brings in a person; team replies are polled in', () async {
    final s =
        FakeServer(handoff: true, reply: 'Let me get someone. [[HANDOFF]]');
    final c = make(s);
    await c.init();
    await c.send('I want a human');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(c.handoff, ZackionHandoffStatus.requested);
    expect(c.messages.last.content, contains('team member'));

    s.handoffStatus = 'active';
    s.teamMessages.add({
      'id': 'm1',
      'content': 'Hi, this is the team!',
      'at': DateTime.now().toUtc().toIso8601String()
    });
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(c.handoff, ZackionHandoffStatus.active);
    final team = c.messages.where((m) => m.human).toList();
    expect(team.map((m) => m.content), ['Hi, this is the team!']);
    expect(c.unread, 1, reason: 'no chat view is open');

    // During the hand-off the visitor's messages go to the team, not the AI.
    s.handedOff = true;
    await c.send('Thanks!');
    expect(c.messages.last.content, 'Thanks!');

    // Team ends the chat.
    s.handoffStatus = 'none';
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(c.handoff, ZackionHandoffStatus.none);
    expect(c.messages.last.content, contains('left the chat'));
    c.dispose();
  });

  test('Talk to a person is offered only with hand-off on', () async {
    final off = make(FakeServer(), persist: false);
    await off.init();
    await off.send('hi');
    expect(off.canRequestHandoff, isFalse);

    final on = make(FakeServer(handoff: true), persist: false);
    await on.init();
    expect(on.canRequestHandoff, isFalse,
        reason: 'not before the first message');
    await on.send('hi');
    expect(on.canRequestHandoff, isTrue);
  });

  test('reset clears the chat', () async {
    final c = make(FakeServer());
    await c.init();
    await c.send('hi');
    await c.reset();
    expect(c.messages, isEmpty);
    expect(c.conversationId, isNull);
  });

  test('custom visitorId is used', () async {
    final s = FakeServer();
    final c = ZackionChatController(
      chatbotKey: 'good-key',
      client: ZackionClient(baseUrl: 'https://api.test', httpClient: s.client),
      visitorId: 'user_42abc',
    );
    await c.init();
    await c.send('hi');
    expect((s.chatBodies.single as Map)['visitorId'], 'user_42abc');
  });

  test('booking API: options, slots, create', () async {
    final s = FakeServer(booking: true);
    final client =
        ZackionClient(baseUrl: 'https://api.test', httpClient: s.client);
    final cfg = await client.fetchConfig('good-key');
    final o = await client.bookingOptions(cfg);
    expect(o.services.single.name, 'Haircut');
    final slots =
        await client.bookingSlots(cfg, serviceId: 'svc_1', date: o.dates.first);
    expect(slots.first.label, '10:00 AM');
    final b = await client.createBooking(cfg,
        serviceId: 'svc_1',
        slot: slots.first,
        visitor: const ZackionVisitorDetails(
            name: 'Test Visitor', email: 'visitor@example.com', phone: ''));
    expect(b.when, contains('Dec 8'));
    expect(s.bookings.single.containsKey('phone'), isFalse,
        reason: 'empty phone is not sent');
    expect(s.bookings.single['start'], '2026-12-08T02:00:00.000Z');
  });
}
