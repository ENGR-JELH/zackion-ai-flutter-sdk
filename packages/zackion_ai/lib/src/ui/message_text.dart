import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Called when the visitor taps a link in a reply.
typedef ZackionLinkTap = void Function(Uri url);

/// Renders the small subset of Markdown the AI uses: paragraphs, `-`/`1.`
/// lists, `#` headings, **bold**, *italic*, `code` and [links](https://…).
class ZackionMessageText extends StatefulWidget {
  /// Creates the text.
  const ZackionMessageText(this.text,
      {super.key, required this.style, this.linkColor, this.onLinkTap});

  /// Markdown text.
  final String text;

  /// Base style.
  final TextStyle style;

  /// Link color (defaults to the text color, underlined).
  final Color? linkColor;

  /// Opens links. Without it, links show as underlined text.
  final ZackionLinkTap? onLinkTap;

  @override
  State<ZackionMessageText> createState() => _ZackionMessageTextState();
}

class _ZackionMessageTextState extends State<ZackionMessageText> {
  final _recognizers = <TapGestureRecognizer>[];

  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  static final _inline = RegExp(
      r'\*\*(.+?)\*\*|__(.+?)__|`([^`]+)`|\[([^\]]+)\]\((https?://[^\s)]+)\)|(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?!\w)|(https?://[^\s<>()]+[^\s<>().,!?;:])');

  List<InlineSpan> _spans(String s, TextStyle base) {
    final out = <InlineSpan>[];
    var i = 0;
    for (final m in _inline.allMatches(s)) {
      if (m.start > i) out.add(TextSpan(text: s.substring(i, m.start)));
      if (m.group(1) != null || m.group(2) != null) {
        out.add(TextSpan(
            text: m.group(1) ?? m.group(2),
            style: const TextStyle(fontWeight: FontWeight.w700)));
      } else if (m.group(3) != null) {
        out.add(TextSpan(
          text: m.group(3),
          style: TextStyle(
              fontFamily: 'monospace',
              fontSize: (base.fontSize ?? 14) * 0.92,
              backgroundColor: base.color?.withValues(alpha: 0.08)),
        ));
      } else if (m.group(4) != null || m.group(7) != null) {
        final label = m.group(4) ?? m.group(7)!;
        final url = Uri.tryParse(m.group(5) ?? m.group(7)!);
        TapGestureRecognizer? rec;
        if (url != null && widget.onLinkTap != null) {
          rec = TapGestureRecognizer()..onTap = () => widget.onLinkTap!(url);
          _recognizers.add(rec);
        }
        out.add(TextSpan(
          text: label,
          recognizer: rec,
          style: TextStyle(
              color: widget.linkColor ?? base.color,
              decoration: TextDecoration.underline,
              fontWeight: FontWeight.w600),
        ));
      } else if (m.group(6) != null) {
        out.add(TextSpan(
            text: m.group(6),
            style: const TextStyle(fontStyle: FontStyle.italic)));
      }
      i = m.end;
    }
    if (i < s.length) out.add(TextSpan(text: s.substring(i)));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final base = widget.style;
    final blocks = <Widget>[];
    final lines = widget.text.replaceAll('\r\n', '\n').split('\n');
    final para = <String>[];

    void flush() {
      if (para.isEmpty) return;
      blocks.add(Text.rich(
          TextSpan(style: base, children: _spans(para.join('\n'), base))));
      para.clear();
    }

    for (final raw in lines) {
      final line = raw.trimRight();
      final bullet = RegExp(r'^\s*[-*•]\s+(.*)$').firstMatch(line);
      final numbered = RegExp(r'^\s*(\d+)[.)]\s+(.*)$').firstMatch(line);
      final heading = RegExp(r'^\s*#{1,6}\s+(.*)$').firstMatch(line);
      if (line.trim().isEmpty) {
        flush();
      } else if (bullet != null || numbered != null) {
        flush();
        final marker = bullet != null ? '•' : '${numbered!.group(1)}.';
        final body = bullet?.group(1) ?? numbered!.group(2)!;
        blocks.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 18, child: Text(marker, style: base)),
          Expanded(
              child: Text.rich(
                  TextSpan(style: base, children: _spans(body, base)))),
        ]));
      } else if (heading != null) {
        flush();
        blocks.add(Text.rich(TextSpan(
            style: base.copyWith(fontWeight: FontWeight.w700),
            children: _spans(heading.group(1)!, base))));
      } else {
        para.add(line);
      }
    }
    flush();

    if (blocks.length == 1) return blocks.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < blocks.length; i++)
          Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 4), child: blocks[i]),
      ],
    );
  }
}
