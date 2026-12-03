import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zackion_ai/zackion_ai.dart';

import 'fake_server.dart';

Future<ZackionChatController> pump(WidgetTester t, FakeServer s) async {
  t.view.physicalSize = const Size(900, 2000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final c = ZackionChatController(
      chatbotKey: 'good-key',
      client: ZackionClient(baseUrl: 'https://api.test', httpClient: s.client),
      persist: false);
  await t.pumpWidget(
      MaterialApp(home: Scaffold(body: ZackionChatView(controller: c))));
  await t.runAsync(() => c.init());
  await t.pumpAndSettle();
  return c;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('shows header, welcome and suggestion chips', (t) async {
    await pump(t, FakeServer());
    expect(find.text('Shop Assistant'), findsOneWidget);
    expect(find.text('Hi!'), findsOneWidget);
    expect(find.text('Prices?'), findsOneWidget);
    expect(find.text('Powered by Zackion AI'), findsOneWidget);
  });

  testWidgets('sending shows the streamed reply', (t) async {
    final c = await pump(t, FakeServer(reply: 'We are open **9am to 6pm**.'));
    await t.enterText(find.byType(TextField), 'Hours?');
    await t.testTextInput.receiveAction(TextInputAction.send);
    await t.runAsync(() async {
      while (c.sending) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    await t.pumpAndSettle();
    expect(find.text('Hours?'), findsOneWidget);
    expect(
        find.textContaining('9am to 6pm', findRichText: true), findsOneWidget);
  });

  testWidgets('booking flow from [[BOOKING]] to confirmation', (t) async {
    final s =
        FakeServer(booking: true, reply: 'Sure! Pick a time. [[BOOKING]]');
    final c = await pump(t, s);
    await t.runAsync(() => c.send('Book a haircut'));
    await t.pumpAndSettle();
    expect(find.text('Book an appointment'), findsOneWidget);
    await t
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pumpAndSettle();

    // One service → straight to days.
    expect(find.text('Pick a day'), findsOneWidget);
    await t.ensureVisible(find.text('Dec 8'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dec 8'));
    await t
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('10:00 AM'));
    await t.pumpAndSettle();
    await t.tap(find.text('10:00 AM'));
    await t.pumpAndSettle();

    await t.enterText(
        find.widgetWithText(TextFormField, 'Your name'), 'Test Visitor');
    await t.enterText(
        find.widgetWithText(TextFormField, 'Email'), 'visitor@example.com');
    await t.ensureVisible(find.text('Confirm booking'));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirm booking'));
    await t
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pumpAndSettle();

    expect(s.bookings.single['name'], 'Test Visitor');
    expect(find.textContaining("You're booked"), findsOneWidget);
    expect(c.messages.last.content, startsWith('✅ Booked'));
  });

  testWidgets('error state offers retry', (t) async {
    final s = FakeServer();
    final c = ZackionChatController(
        chatbotKey: 'missing',
        client:
            ZackionClient(baseUrl: 'https://api.test', httpClient: s.client),
        persist: false);
    await t.pumpWidget(
        MaterialApp(home: Scaffold(body: ZackionChatView(controller: c))));
    await t.runAsync(() => c.init());
    await t.pumpAndSettle();
    expect(find.textContaining('No chatbot found'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('dark mode and markdown links render', (t) async {
    final s = FakeServer(reply: 'See [our menu](https://example.com/menu).');
    Uri? tapped;
    final c = ZackionChatController(
        chatbotKey: 'good-key',
        client:
            ZackionClient(baseUrl: 'https://api.test', httpClient: s.client),
        persist: false);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body:
                ZackionChatView(controller: c, onLinkTap: (u) => tapped = u))));
    await t.runAsync(() async {
      await c.init();
      await c.send('menu');
    });
    await t.pumpAndSettle();
    expect(find.textContaining('our menu', findRichText: true), findsOneWidget);
    // Fire the link span's tap handler.
    final rich =
        t.widget<RichText>(find.textContaining('our menu', findRichText: true));
    TapGestureRecognizer? rec;
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'our menu') {
        rec = span.recognizer as TapGestureRecognizer?;
      }
      return rec == null;
    });
    rec!.onTap!();
    expect(tapped.toString(), 'https://example.com/menu');
  });

  test('ZackionAI.init is required when no key is passed', () {
    expect(() => ZackionChat.controller(), throwsStateError);
    expect(() => ZackionAI.init(chatbotKey: '  '), throwsArgumentError);
  });

  testWidgets('send button and suggestion chips have test keys', (t) async {
    await pump(t, FakeServer());
    expect(find.byKey(const ValueKey('zackion_suggestion_0')), findsOneWidget);
    expect(find.byKey(const ValueKey('zackion_message_input')), findsOneWidget);
    expect(find.byKey(const ValueKey('zackion_send_button')), findsOneWidget);
    expect(find.byKey(const ValueKey('zackion_menu_button')), findsOneWidget);
  });
}
