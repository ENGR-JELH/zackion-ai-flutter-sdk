import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zackion_ai/zackion_ai.dart';

import 'fake_server.dart';

const base = 'https://api.test';

void useFake(FakeServer s) => ZackionChat.debugSetController(
    'good-key',
    base,
    ZackionChatController(
        chatbotKey: 'good-key',
        client: ZackionClient(baseUrl: base, httpClient: s.client),
        persist: false));

Future<void> settle(WidgetTester t) async {
  await t.runAsync(() => ZackionChat.controller('good-key', base).init());
  await t.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('your own button opens the chat', (t) async {
    useFake(FakeServer());
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
                onPressed: () => ZackionChat.open(context,
                    chatbotKey: 'good-key', baseUrl: base),
                child: const Text('Need help?')),
          ),
        ),
      ),
    ));
    await settle(t);
    await t.tap(find.text('Need help?'));
    await t.pumpAndSettle();
    expect(find.byType(ZackionChatView), findsOneWidget);
    expect(find.text('Shop Assistant'), findsOneWidget);
  });

  testWidgets('custom bubble via builder still gets open() and unread',
      (t) async {
    useFake(FakeServer());
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        floatingActionButton: ZackionChatButton(
          chatbotKey: 'good-key',
          baseUrl: base,
          builder: (context, chat) => FloatingActionButton.extended(
              onPressed: chat.open, label: Text('Ask us (${chat.unread})')),
        ),
      ),
    ));
    await settle(t);
    expect(find.text('Ask us (0)'), findsOneWidget);
    await t.tap(find.text('Ask us (0)'));
    await t.pumpAndSettle();
    expect(find.byType(ZackionChatView), findsOneWidget);
  });

  testWidgets(
      'global: MaterialApp.builder shows the button on every screen, hides where asked',
      (t) async {
    useFake(FakeServer());
    final navKey = GlobalKey<NavigatorState>();
    ZackionAI.init(chatbotKey: 'good-key', baseUrl: base, navigatorKey: navKey);
    await t.pumpWidget(MaterialApp(
      navigatorKey: navKey,
      navigatorObservers: [ZackionAI.navigatorObserver],
      builder: ZackionAI.builder,
      routes: {
        '/': (_) => const Scaffold(body: Text('Home')),
        '/login': (_) => const Scaffold(body: Text('Login')),
        '/video': (_) =>
            const ZackionChatHidden(child: Scaffold(body: Text('Video'))),
      },
    ));
    await settle(t);
    final button = find.byKey(const ValueKey('zackion_chat_button'));
    expect(button, findsOneWidget, reason: 'on the home screen');

    navKey.currentState!.pushNamed('/video');
    await t.pumpAndSettle();
    expect(find.text('Video'), findsOneWidget);
    expect(button, findsNothing, reason: 'ZackionChatHidden screen');

    navKey.currentState!.pop();
    await t.pumpAndSettle();
    expect(button, findsOneWidget, reason: 'back on home');

    // Tap the global button (above the navigator) → chat opens through the key.
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.byType(ZackionChatView), findsOneWidget);
    expect(button, findsNothing, reason: 'hidden while the chat is open');
    navKey.currentState!.pop();
    await t.pumpAndSettle();

    // Open from anywhere without a context.
    ZackionChat.show();
    await t.pumpAndSettle();
    expect(find.byType(ZackionChatView), findsOneWidget);
  });

  testWidgets('hideOnRoutes by route name', (t) async {
    useFake(FakeServer());
    final navKey = GlobalKey<NavigatorState>();
    final observer = ZackionAI.navigatorObserver;
    await t.pumpWidget(MaterialApp(
      navigatorKey: navKey,
      navigatorObservers: [observer],
      builder: (context, child) => ZackionChatOverlay(
          chatbotKey: 'good-key',
          baseUrl: base,
          navigatorKey: navKey,
          hideOnRoutes: const {'/login'},
          child: child!),
      routes: {
        '/': (_) => const Scaffold(body: Text('Home')),
        '/login': (_) => const Scaffold(body: Text('Login'))
      },
    ));
    await settle(t);
    navKey.currentState!.pushNamed('/login');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('zackion_chat_button')), findsNothing);
  });

  test('asks for the mobile style and marks chat requests as mobile', () async {
    final s = FakeServer();
    final c = ZackionChatController(
        chatbotKey: 'good-key',
        client: ZackionClient(baseUrl: base, httpClient: s.client),
        persist: false);
    await c.init();
    await c.send('hi');
    expect(s.requests.first.url.queryParameters['platform'], 'mobile');
    expect((s.chatBodies.single as Map)['message'], 'hi');
    expect(s.rawChatBodies.single['client'], 'mobile-sdk');
  });

  test('plan without the Mobile SDK shows a clear message', () async {
    final s = FakeServer()..style = {'mobileEnabled': false};
    final c = ZackionChatController(
        chatbotKey: 'good-key',
        client: ZackionClient(baseUrl: base, httpClient: s.client),
        persist: false);
    await c.init();
    expect(c.status, ZackionChatStatus.error);
    expect(c.error, contains("isn't included in this chatbot's plan"));
  });
}
