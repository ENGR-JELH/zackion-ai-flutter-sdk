import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zackion_ai/zackion_ai.dart';

import 'fake_server.dart';

ZackionChatController make(FakeServer s) => ZackionChatController(
    chatbotKey: 'good-key',
    client: ZackionClient(baseUrl: 'https://api.test', httpClient: s.client));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('offline start keeps the saved chat and settings', () async {
    final s = FakeServer(reply: 'We open at 9am.');
    final first = make(s);
    await first.init();
    await first.send('When do you open?');

    // App restarts with no network.
    s.offline = true;
    final c = make(s);
    await c.init();
    expect(c.status, ZackionChatStatus.ready, reason: 'cached settings');
    expect(c.online, isFalse);
    expect(c.config!.headerTitle, 'Shop Assistant');
    expect(c.messages.map((m) => m.content),
        ['When do you open?', 'We open at 9am.']);

    // Sending offline: the message stays, with a retry hint.
    await c.send('Are you open on Sunday?');
    expect(
        c.messages[c.messages.length - 2].content, 'Are you open on Sunday?');
    expect(c.messages.last.error, isTrue);
    expect(c.messages.last.content, contains('offline'));

    // Back online: retry sends it and the reply arrives.
    s.offline = false;
    await c.retryLast();
    expect(c.online, isTrue);
    expect(c.messages.map((m) => m.content).toList().sublist(2),
        ['Are you open on Sunday?', 'We open at 9am.']);
    expect(c.messages.any((m) => m.error), isFalse);
  });

  test('first start offline (nothing cached) shows a connection error',
      () async {
    final s = FakeServer()..offline = true;
    final c = make(s);
    await c.init();
    expect(c.status, ZackionChatStatus.error);
    expect(c.error, contains('Could not connect'));
  });

  test('a real server answer (bad key) is not hidden by the cache', () async {
    final s = FakeServer();
    await make(s).init(); // caches good-key only
    final c = ZackionChatController(
        chatbotKey: 'nope',
        client:
            ZackionClient(baseUrl: 'https://api.test', httpClient: s.client));
    await c.init();
    expect(c.status, ZackionChatStatus.error);
  });

  testWidgets('offline banner and tap to retry', (t) async {
    final s = FakeServer();
    await t.runAsync(() async {
      final warm = make(s);
      await warm.init();
    });
    s.offline = true;
    final c = make(s);
    await t.pumpWidget(
        MaterialApp(home: Scaffold(body: ZackionChatView(controller: c))));
    await t.runAsync(() async {
      await c.init();
      await c.send('hello');
    });
    await t.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('zackion_offline_banner')), findsOneWidget);
    expect(find.textContaining('Tap to try again', findRichText: true),
        findsOneWidget);

    s.offline = false;
    await t.tap(find.textContaining('Tap to try again', findRichText: true));
    await t.runAsync(() async {
      while (c.sending || c.messages.isEmpty || c.messages.last.error) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('zackion_offline_banner')), findsNothing);
    expect(find.textContaining('Hello! How can I help?', findRichText: true),
        findsOneWidget);
  });
}
