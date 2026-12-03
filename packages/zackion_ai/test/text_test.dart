import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:zackion_ai/src/config.dart';
import 'package:zackion_ai/src/text.dart';

void main() {
  group('parseWelcome', () {
    test('splits suggestions from the welcome text', () {
      final w = parseWelcome(
          'Hi there! {"suggestions": ["Prices?", "Opening hours"]}');
      expect(w.text, 'Hi there!');
      expect(w.suggestions, ['Prices?', 'Opening hours']);
    });
    test('plain welcome has no suggestions', () {
      expect(parseWelcome('Hello').suggestions, isEmpty);
    });
  });

  group('parseSuggestions', () {
    test('reads the list after a heading', () {
      const reply =
          'We open at 9am.\n\nYou might also ask:\n- Do you deliver?\n- Where are you located?\n- Can I pay by GCash?';
      expect(parseSuggestions(reply),
          ['Do you deliver?', 'Where are you located?', 'Can I pay by GCash?']);
      expect(stripSuggestions(reply), 'We open at 9am.');
    });
    test('keeps an earlier list in the answer', () {
      const reply =
          "Here's our menu:\n\n- Latte — ₱160\n- Cheesecake — ₱180\n\nYou might also ask:\n- Do you have vegan options?\n- Can I book a table?";
      expect(stripSuggestions(reply),
          "Here's our menu:\n\n- Latte — ₱160\n- Cheesecake — ₱180");
    });
    test('falls back to a trailing bullet list, max 3', () {
      expect(
          parseSuggestions(
              'Sure.\n- one item\n- two item\n- three item\n- four item'),
          hasLength(3));
    });
    test('skips long suggestions', () {
      expect(parseSuggestions('Ok\n- ${'x' * 60}'), isEmpty);
    });
  });

  test('stripTokens removes control tokens', () {
    expect(stripTokens('Let me open the form.\n[[BOOKING]]'),
        'Let me open the form.');
    expect(stripTokens('Connecting you. [[HANDOFF]]'), 'Connecting you.');
  });

  test('parseColor', () {
    expect(parseColor('#074eb9'), const Color(0xFF074EB9));
    expect(parseColor('#fff'), const Color(0xFFFFFFFF));
    expect(parseColor('#07 4eb9'), isNull);
    expect(parseColor('blue'), isNull);
    expect(parseColor(null), isNull);
  });

  test('config parses embed-config JSON with defaults', () {
    final c = ZackionChatConfig.fromJson({
      'id': 'bot_1',
      'name': 'Shop',
      'themeColor': '#112233',
      'headerBgStyle': 'solid',
      'headerBgSolid': '#445566',
      'bookingEnabled': true,
      'chatWidgetCharLimit': 300,
    });
    expect(c.id, 'bot_1');
    expect(c.headerGradient, isFalse);
    expect(c.headerFrom, const Color(0xFF445566));
    expect(c.bubbleFrom, const Color(0xFF112233));
    expect(c.bookingEnabled, isTrue);
    expect(c.handoffEnabled, isFalse);
    expect(c.charLimit, 300);
    expect(c.welcomeMessage, isNotEmpty);
  });
}
