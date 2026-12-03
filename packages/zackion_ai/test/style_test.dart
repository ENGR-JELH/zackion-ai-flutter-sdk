import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zackion_ai/src/ui/theme.dart';
import 'package:zackion_ai/zackion_ai.dart';

import 'fake_server.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('reads every dashboard style field (with website defaults)', () {
    final c = ZackionChatConfig.fromJson({
      'id': 'b',
      'bubbleIcon': 'bot',
      'sendIcon': 'arrow-up',
      'size': 'large',
      'bubbleGradientAngle': 45,
      'bubblePosition': 'top-left',
      'offsetX': 10,
      'offsetY': 0, // 0 falls back to 24, like `Number(x) || 24`
      'glowEnabled': true,
      'glowColor': '#ff0000',
      'glowSize': 30,
      'chatGlowEnabled': true,
      'bubbleAnimation': 'pulse',
    });
    expect(c.bubbleIcon, 'bot');
    expect(c.sendIcon, 'arrow-up');
    expect(c.fontScale, 1.15);
    expect(c.bubbleAngle, 45);
    expect(c.bubblePosition, 'top-left');
    expect(c.offsetX, 10);
    expect(c.offsetY, 24);
    expect(c.glowEnabled, isTrue);
    expect(c.glowColor, const Color(0xFFFF0000));
    expect(c.glowSize, 30);
    expect(c.chatGlowEnabled, isTrue);
    expect(c.chatGlowSize, 24);
    expect(c.bubbleAnimation, 'pulse');

    final d = ZackionChatConfig.fromJson({'id': 'b'});
    expect([d.bubbleIcon, d.sendIcon, d.size, d.bubbleAnimation],
        ['message-circle', 'send', 'medium', 'none']);
    expect(d.fontScale, 1.0);
  });

  test('"auto" theme uses the website formulas', () {
    // Dark accent → dark palette, tinted 15% toward the accent (website: mixColor("#0f172a", accent, 0.15)).
    final k = ZackionChatColors.of(ZackionChatConfig.fromJson(
        {'id': 'b', 'themeMode': 'auto', 'bubbleFrom': '#074eb9'}));
    expect(k.dark, isTrue);
    expect(k.background.toARGB32(), 0xFF0E1F3F);
    // Light accent → light palette.
    final l = ZackionChatColors.of(ZackionChatConfig.fromJson(
        {'id': 'b', 'themeMode': 'auto', 'bubbleFrom': '#fde68a'}));
    expect(l.dark, isFalse);
    expect(contrastOn(const Color(0xFFFDE68A)), const Color(0xFF0F172A));
  });

  testWidgets('chat button uses the dashboard icon, glow and status dot',
      (t) async {
    final s = FakeServer()
      ..style = {
        'bubbleIcon': 'headphones',
        'glowEnabled': true,
        'glowSize': 30,
        'showAiStatus': true
      };
    await t.pumpWidget(
        MaterialApp(home: Scaffold(body: Center(child: _button(s)))));
    await t.runAsync(
        () => ZackionChat.controller('good-key', 'https://api.test').init());
    await t.pump();
    expect(
        find.byWidgetPredicate((w) => w is ZackionIcon && w.id == 'headphones'),
        findsOneWidget);
    final glow = t
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.boxShadow?.length == 2);
    expect(glow.first.boxShadow!.first.blurRadius, 30);
    expect(
        find.byWidgetPredicate(
            (w) => w is Container && w.constraints?.maxWidth == 12),
        findsOneWidget,
        reason: 'online dot');
  });

  testWidgets('animations run, and stop with reduce motion', (t) async {
    final s = FakeServer()..style = {'bubbleAnimation': 'pulse'};
    await t.pumpWidget(
        MaterialApp(home: Scaffold(body: Center(child: _button(s)))));
    await t.runAsync(
        () => ZackionChat.controller('good-key', 'https://api.test').init());
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(Transform), findsWidgets);
    expect(t.hasRunningAnimations, isTrue);

    await t.pumpWidget(MaterialApp(
      home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(body: Center(child: _button(s)))),
    ));
    await t.pump();
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('overlay puts the button where the dashboard says', (t) async {
    final s = FakeServer()
      ..style = {'bubblePosition': 'bottom-left', 'offsetX': 40, 'offsetY': 30};
    _client(s);
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: ZackionChatOverlay(
                chatbotKey: 'good-key',
                baseUrl: 'https://api.test',
                child: SizedBox.expand()))));
    await t.runAsync(
        () => ZackionChat.controller('good-key', 'https://api.test').init());
    await t.pump();
    final pos = t.widget<Positioned>(find
        .ancestor(
            of: find.byKey(const ValueKey('zackion_chat_button')),
            matching: find.byType(Positioned))
        .first);
    expect([pos.left, pos.bottom, pos.right, pos.top], [40, 30, null, null]);
  });
}

Widget _button(FakeServer s) {
  _client(s);
  return const ZackionChatButton(
      chatbotKey: 'good-key', baseUrl: 'https://api.test');
}

/// Points the shared controller for good-key at the fake server.
void _client(FakeServer s) {
  ZackionChat.debugSetController(
    'good-key',
    'https://api.test',
    ZackionChatController(
        chatbotKey: 'good-key',
        client:
            ZackionClient(baseUrl: 'https://api.test', httpClient: s.client),
        persist: false),
  );
}
