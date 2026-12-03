import 'dart:convert';

/// The AI ends a reply with this to open the booking form.
const bookingToken = '[[BOOKING]]';

/// The AI ends a reply with this to bring in a person.
const handoffToken = '[[HANDOFF]]';

/// Removes the control tokens from a reply before it is shown.
String stripTokens(String text) =>
    text.split(bookingToken).join().split(handoffToken).join().trim();

/// Splits a welcome message like `Hi! {"suggestions": ["A", "B"]}` into text
/// and suggestion chips (same rule as the website widget).
({String text, List<String> suggestions}) parseWelcome(String welcome) {
  final m =
      RegExp(r'\{"suggestions":\s*\[.*\]\}', dotAll: true).firstMatch(welcome);
  if (m == null) return (text: welcome, suggestions: const []);
  try {
    final parsed = jsonDecode(m.group(0)!) as Map<String, dynamic>;
    final list = (parsed['suggestions'] as List).whereType<String>().toList();
    return (
      text: welcome.replaceFirst(m.group(0)!, '').trim(),
      suggestions: list
    );
  } catch (_) {
    return (text: welcome, suggestions: const []);
  }
}

final _heading =
    RegExp(r'questions|suggestions|ask|helpful|might', caseSensitive: false);

/// Follow-up questions the AI listed at the end of a reply (max 3, ≤ 50 chars).
/// Mirrors `parseSuggestions` in the website widget.
List<String> parseSuggestions(String text) {
  final lines =
      text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final results = <String>[];

  for (var i = 0; i < lines.length && results.isEmpty; i++) {
    final line = lines[i];
    if (_heading.hasMatch(line) &&
        !line.startsWith('-') &&
        !line.startsWith('*') &&
        !RegExp(r'^\d+\.').hasMatch(line)) {
      for (var j = i + 1; j < lines.length; j++) {
        final next =
            lines[j].replaceFirst(RegExp(r'^[-*\d]+\.?\s*'), '').trim();
        if (RegExp(r'^[-*\d]').hasMatch(lines[j]) && next.length > 5) {
          results.add(next);
        } else if (results.isNotEmpty) {
          break;
        }
      }
    }
  }

  void trailing(RegExp re) {
    if (results.isNotEmpty) return;
    for (var i = lines.length - 1; i >= 0; i--) {
      final m = re.firstMatch(lines[i]);
      if (m != null) {
        results.insert(0, m.group(1)!);
      } else if (results.isNotEmpty) {
        break;
      }
    }
  }

  trailing(RegExp(r'^[-*]\s+(.+)$'));
  trailing(RegExp(r'^\d+[.)]\s+(.+)$'));
  return results.take(3).where((q) => q.length <= 50).toList();
}

/// Removes the trailing suggestion list from a reply (it is shown as chips).
String stripSuggestions(String text) {
  final lines = text.split('\n');
  var end = lines.length;
  bool isItem(String t) =>
      RegExp(r'^[-*]\s+').hasMatch(t) || RegExp(r'^\d+[.)]\s+').hasMatch(t);
  // 1. The trailing list itself.
  while (end > 0 &&
      (lines[end - 1].trim().isEmpty || isItem(lines[end - 1].trim()))) {
    end--;
  }
  // 2. At most one heading that introduces it ("You might also ask:"). Stop
  //    there so an earlier list in the answer (a menu, steps…) stays.
  if (end > 0) {
    final t = lines[end - 1].trim();
    if (RegExp(r'^(questions|suggestions|ask|helpful|might)',
                caseSensitive: false)
            .hasMatch(t) ||
        (_heading.hasMatch(t) && (t.endsWith(':') || t.endsWith('?')))) {
      end--;
    }
  }
  return lines.sublist(0, end).join('\n').trim();
}
