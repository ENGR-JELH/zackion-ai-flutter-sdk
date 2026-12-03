import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config.dart';

/// Colors for the chat, worked out from the chatbot's dashboard settings with
/// the same formulas as the website widget (`ChatWidget.tsx`), so both match.
@immutable
class ZackionChatColors {
  /// Creates colors.
  const ZackionChatColors({
    required this.dark,
    required this.background,
    required this.text,
    required this.mutedText,
    required this.border,
    required this.aiBubble,
    required this.userBubble,
    required this.userText,
    required this.button,
    required this.header,
    required this.headerText,
    required this.accent,
    required this.glow,
    required this.chatGlow,
  });

  /// Whether the dark palette is used.
  final bool dark;

  /// Chat background.
  final Color background;

  /// Main text.
  final Color text;

  /// Secondary text (footer, hints).
  final Color mutedText;

  /// Dividers and outlines.
  final Color border;

  /// AI message background.
  final Color aiBubble;

  /// Visitor message background.
  final Gradient userBubble;

  /// Visitor message, send icon and chat button icon color.
  final Color userText;

  /// Chat button and send button background.
  final Gradient button;

  /// Header background.
  final Gradient header;

  /// Header text and icons.
  final Color headerText;

  /// Accent for chips and form buttons.
  final Color accent;

  /// Chat button glow color (when glow is on).
  final Color glow;

  /// Chat window glow color (when chat glow is on).
  final Color chatGlow;

  /// Resolves colors from [config]. Like the website, `auto` picks light or
  /// dark from the accent color and tints the surfaces with it.
  factory ZackionChatColors.of(ZackionChatConfig config) {
    final accent = config.bubbleFrom;
    final isAuto = config.themeMode == 'auto';
    final dark =
        config.themeMode == 'dark' || (isAuto && hexLuminance(accent) < 0.45);
    Color pick(int darkHex, int lightHex, double weight) {
      final base = Color(dark ? darkHex : lightHex);
      return isAuto ? mixColor(base, accent, weight) : base;
    }

    final header = config.headerGradient
        ? cssLinearGradient(
            config.headerAngle, config.headerFrom, config.headerTo)
        : LinearGradient(colors: [config.headerFrom, config.headerFrom]);
    final button = config.bubbleGradient
        ? cssLinearGradient(
            config.bubbleAngle, config.bubbleFrom, config.bubbleTo)
        : LinearGradient(colors: [config.bubbleFrom, config.bubbleFrom]);
    final userFrom = config.bubbleGradient
        ? mixColor(config.bubbleFrom, Colors.white, dark ? 0.18 : 0.1)
        : config.bubbleFrom;
    return ZackionChatColors(
      dark: dark,
      background:
          pick(0xFF0F172A, 0xFFFFFFFF, isAuto ? (dark ? 0.15 : 0.06) : 0),
      text: dark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
      mutedText: dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
      border: pick(0xFF334155, 0xFFE5E7EB, 0.12),
      aiBubble: pick(0xFF1E293B, 0xFFEEF2FF, dark ? 0.18 : 0.20),
      userBubble: config.bubbleGradient
          ? cssLinearGradient(config.bubbleAngle, userFrom, config.bubbleTo)
          : LinearGradient(colors: [config.bubbleFrom, config.bubbleFrom]),
      userText: contrastOn(config.bubbleFrom),
      button: button,
      header: header,
      headerText: contrastOn(config.headerFrom),
      accent: config.themeColor,
      glow: config.glowColor ?? config.bubbleFrom,
      chatGlow: config.chatGlowColor ?? config.bubbleFrom,
    );
  }
}

/// The website's `hexLuminance` (0.2126 R + 0.7152 G + 0.0722 B, no gamma).
double hexLuminance(Color c) => 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;

/// The website's `mixColor(base, overlay, weight)`.
Color mixColor(Color base, Color overlay, double weight) =>
    Color.lerp(base, overlay, weight)!.withValues(alpha: 1);

/// Dark text on light colors, white on dark (website threshold 0.55).
Color contrastOn(Color c) =>
    hexLuminance(c) > 0.55 ? const Color(0xFF0F172A) : Colors.white;

/// A CSS `linear-gradient(<deg>deg, from, to)` as a Flutter gradient.
LinearGradient cssLinearGradient(double degrees, Color from, Color to) {
  final r = degrees * math.pi / 180;
  final dx = math.sin(r), dy = -math.cos(r);
  return LinearGradient(
      begin: Alignment(-dx, -dy), end: Alignment(dx, dy), colors: [from, to]);
}

/// The website's glow: two soft shadows of [size] and 0.6 × [size].
List<BoxShadow> glowShadows(Color color, double size) => [
      BoxShadow(color: color, blurRadius: size),
      BoxShadow(color: color, blurRadius: size * 0.6),
    ];
