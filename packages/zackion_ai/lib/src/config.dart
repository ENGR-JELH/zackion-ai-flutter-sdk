import 'dart:ui' show Color;

/// The chatbot's public settings, as saved in the Zackion AI dashboard.
///
/// Loaded from `GET /api/embed-config/<chatbotKey>` — the same endpoint the
/// website widget (`chatbot.js`) uses, so the app looks like the website chat.
class ZackionChatConfig {
  /// Creates a config. Most apps get one from [ZackionChatConfig.fromJson].
  const ZackionChatConfig({
    required this.id,
    required this.name,
    this.welcomeMessage = 'Hi! How can I help you today?',
    this.themeColor = const Color(0xFF074EB9),
    this.themeMode = 'light',
    this.headerTitle = 'Assistant',
    this.headerFrom = const Color(0xFF074EB9),
    this.headerTo = const Color(0xFF06B6D4),
    this.headerGradient = true,
    this.headerAngle = 90,
    this.bubbleFrom = const Color(0xFF074EB9),
    this.bubbleTo = const Color(0xFF06B6D4),
    this.bubbleGradient = true,
    this.inputPlaceholder = 'Type a message...',
    this.showBranding = true,
    this.showAiStatus = true,
    this.messageAlignment = 'right',
    this.encrypted = false,
    this.encryptionKey,
    this.leadCapture = false,
    this.bookingEnabled = false,
    this.handoffEnabled = false,
    this.charLimit = 0,
    this.bubbleAngle = 135,
    this.bubbleIcon = 'message-circle',
    this.sendIcon = 'send',
    this.size = 'medium',
    this.bubblePosition = 'bottom-right',
    this.offsetX = 24,
    this.offsetY = 24,
    this.glowEnabled = false,
    this.glowColor,
    this.glowSize = 20,
    this.chatGlowEnabled = false,
    this.chatGlowColor,
    this.chatGlowSize = 24,
    this.bubbleAnimation = 'none',
    this.mobileEnabled = true,
    this.voiceCallEnabled = false,
    this.voiceTitle,
  });

  /// The chatbot's internal id (used in API paths).
  final String id;

  /// The chatbot's name.
  final String name;

  /// First message shown before the visitor writes anything. May end with
  /// `{"suggestions": [...]}`, which becomes tappable chips.
  final String welcomeMessage;

  /// Main accent color.
  final Color themeColor;

  /// `light`, `dark` or `auto` (tinted with the accent color, like the website).
  final String themeMode;

  /// Title in the chat header.
  final String headerTitle;

  /// Header background (start of the gradient, or the solid color).
  final Color headerFrom;

  /// Header background gradient end.
  final Color headerTo;

  /// Whether the header uses a gradient (`headerFrom` → `headerTo`).
  final bool headerGradient;

  /// Header gradient angle in degrees (CSS convention: 90 = left to right).
  final double headerAngle;

  /// Visitor message / launcher button color (gradient start or solid).
  final Color bubbleFrom;

  /// Visitor message / launcher button gradient end.
  final Color bubbleTo;

  /// Whether visitor messages and the launcher use a gradient.
  final bool bubbleGradient;

  /// Placeholder text in the message box.
  final String inputPlaceholder;

  /// Shows "Powered by Zackion AI" under the message box.
  final bool showBranding;

  /// Shows the green "Online" dot in the header.
  final bool showAiStatus;

  /// `right` puts the visitor's messages on the right (default).
  final String messageAlignment;

  /// Whether the owner's plan encrypts chat messages.
  final bool encrypted;

  /// AES-256-GCM key (hex) for encrypted plans.
  final String? encryptionKey;

  /// Whether the server should look for contact details in the chat.
  final bool leadCapture;

  /// Appointment booking is on for this chatbot (plan + settings + a service).
  final bool bookingEnabled;

  /// Live hand-off to a person (via Telegram) is on for this chatbot.
  final bool handoffEnabled;

  /// Max characters per message (0 = no limit).
  final int charLimit;

  /// Gradient angle for the chat button and visitor messages (CSS degrees).
  final double bubbleAngle;

  /// Chat button (and header avatar) icon id, e.g. `message-circle`, `bot`, `emoji:💬`.
  final String bubbleIcon;

  /// Send button icon id, e.g. `send`, `arrow-up`.
  final String sendIcon;

  /// `small`, `medium` or `large`: scales the chat's text (0.85 / 1 / 1.15) and the sheet height.
  final String size;

  /// `bottom-right`, `bottom-left`, `top-right` or `top-left` (used by `ZackionChatOverlay`).
  final String bubblePosition;

  /// Distance of the chat button from the side edge (used by `ZackionChatOverlay`).
  final double offsetX;

  /// Distance of the chat button from the top/bottom edge (used by `ZackionChatOverlay`).
  final double offsetY;

  /// Glow around the chat button.
  final bool glowEnabled;

  /// Button glow color (defaults to the button color).
  final Color? glowColor;

  /// Button glow size in pixels.
  final double glowSize;

  /// Glow around the chat window.
  final bool chatGlowEnabled;

  /// Chat window glow color (defaults to the button color).
  final Color? chatGlowColor;

  /// Chat window glow size in pixels.
  final double chatGlowSize;

  /// Button animation: none, pulse, cyber-dots, ripple, bounce, wiggle,
  /// ring-spin, breathing, glow-pulse or shimmer.
  final String bubbleAnimation;

  /// False when the owner's plan doesn't include the Mobile SDK.
  final bool mobileEnabled;

  /// Voice calls are on for this chatbot and included in the plan.
  final bool voiceCallEnabled;

  /// Name shown on the call screen (dashboard → Voice tab), or null.
  final String? voiceTitle;

  /// Text scale for [size] (same as the website).
  double get fontScale =>
      size == 'small' ? 0.85 : (size == 'large' ? 1.15 : 1.0);

  /// Parses the `embed-config` response.
  factory ZackionChatConfig.fromJson(Map<String, dynamic> j) {
    final theme = parseColor(j['themeColor']) ?? const Color(0xFF074EB9);
    String str(String k, String fallback) {
      final v = j[k];
      return v is String && v.trim().isNotEmpty ? v : fallback;
    }

    bool flag(String k, bool fallback) {
      final v = j[k];
      return v is bool ? v : fallback;
    }

    final headerStyle = str('headerBgStyle', 'gradient');
    final headerSolid = parseColor(j['headerBgSolid']);
    return ZackionChatConfig(
      id: '${j['id']}',
      name: str('name', 'Assistant'),
      welcomeMessage: str('welcomeMessage', 'Hi! How can I help you today?'),
      themeColor: theme,
      themeMode: str('themeMode', 'light'),
      headerTitle: str('headerTitle', 'Assistant'),
      headerGradient: headerStyle == 'gradient',
      headerFrom: headerStyle == 'gradient'
          ? (parseColor(j['headerBgFrom']) ?? theme)
          : (headerSolid ?? theme),
      headerTo: parseColor(j['headerBgTo']) ?? const Color(0xFF06B6D4),
      headerAngle: _num(j['headerBgAngle']) ?? 90,
      bubbleGradient: str('bubbleStyle', 'gradient') == 'gradient',
      bubbleFrom: parseColor(j['bubbleFrom']) ?? theme,
      bubbleTo: parseColor(j['bubbleTo']) ?? const Color(0xFF06B6D4),
      inputPlaceholder: str('inputPlaceholder', 'Type a message...'),
      showBranding: flag('showBranding', true),
      showAiStatus: flag('showAiStatus', true),
      messageAlignment: str('messageAlignment', 'right'),
      encrypted: flag('encrypted', false),
      encryptionKey:
          j['encryptionKey'] is String ? j['encryptionKey'] as String : null,
      leadCapture: flag('leadCapture', false),
      bookingEnabled: flag('bookingEnabled', false),
      handoffEnabled: flag('handoffEnabled', false),
      charLimit: (_num(j['chatWidgetCharLimit']) ?? 0).toInt(),
      bubbleAngle: _pos(j['bubbleGradientAngle'] ?? j['bubbleAngle']) ?? 135,
      bubbleIcon: str('bubbleIcon', 'message-circle'),
      sendIcon: str('sendIcon', 'send'),
      size: str('size', 'medium'),
      bubblePosition: str('bubblePosition', 'bottom-right'),
      offsetX: _pos(j['offsetX']) ?? 24,
      offsetY: _pos(j['offsetY']) ?? 24,
      glowEnabled: flag('glowEnabled', false),
      glowColor: parseColor(j['glowColor']),
      glowSize: _pos(j['glowSize']) ?? 20,
      chatGlowEnabled: flag('chatGlowEnabled', false),
      chatGlowColor: parseColor(j['chatGlowColor']),
      chatGlowSize: _pos(j['chatGlowSize']) ?? 24,
      bubbleAnimation: str('bubbleAnimation', 'none'),
      mobileEnabled: flag('mobileEnabled', true),
      voiceCallEnabled: flag('voiceCallEnabled', false),
      voiceTitle: j['voiceTitle'] is String &&
              (j['voiceTitle'] as String).trim().isNotEmpty
          ? j['voiceTitle'] as String
          : null,
    );
  }

  /// Like the website's `Number(x) || default`: 0 and junk fall back.
  static double? _pos(Object? v) {
    final n = _num(v);
    return n == null || n == 0 || n.isNaN ? null : n;
  }

  static double? _num(Object? v) =>
      v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
}

/// Parses `#rgb`, `#rrggbb` or `#rrggbbaa`. Returns null for anything else.
Color? parseColor(Object? v) {
  if (v is! String) return null;
  var h = v.trim();
  if (!h.startsWith('#')) return null;
  h = h.substring(1);
  if (h.length == 3) h = h.split('').map((c) => '$c$c').join();
  if (h.length == 6) h = '${h}ff';
  if (h.length != 8) return null;
  final n = int.tryParse(h, radix: 16);
  if (n == null) return null;
  // #rrggbbaa → 0xAARRGGBB
  return Color(((n & 0xff) << 24) | (n >> 8));
}
