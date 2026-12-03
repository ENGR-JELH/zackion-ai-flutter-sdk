import 'package:flutter/material.dart';

import '../client.dart';
import '../controller.dart';
import '../voice_hook.dart';
import 'chat_view.dart';
import 'chat_button.dart';
import 'message_text.dart';
import 'placement.dart';
import 'theme.dart';

/// App-wide setup. Call once in `main()` with the chatbot key from your
/// Zackion AI dashboard (Chatbots → your chatbot → Embed → Flutter):
///
/// ```dart
/// void main() {
///   ZackionAI.init(chatbotKey: 'YOUR_CHATBOT_KEY');
///   runApp(const MyApp());
/// }
/// ```
///
/// After that, the widgets need no key: `const ZackionChatButton()`.
abstract final class ZackionAI {
  static String? _chatbotKey;
  static String _baseUrl = zackionDefaultBaseUrl;
  static GlobalKey<NavigatorState>? _navigatorKey;

  /// Watches screen changes for [ZackionChatHidden] and `hideOnRoutes`.
  static final ZackionRouteObserver navigatorObserver = ZackionRouteObserver();

  /// Sets the default chatbot and starts loading its settings in the
  /// background, so the chat opens instantly in the right colors.
  ///
  /// Pass the app's [navigatorKey] to show the chat button on every screen
  /// with [builder], or to open the chat without a `BuildContext`
  /// ([ZackionChat.show]).
  ///
  /// Pass [voice] (`ZackionVoice()` from `zackion_ai_voice`) to show the call
  /// button when the chatbot has voice calls on.
  static void init({
    required String chatbotKey,
    String baseUrl = zackionDefaultBaseUrl,
    GlobalKey<NavigatorState>? navigatorKey,
    ZackionVoiceCalls? voice,
  }) {
    if (chatbotKey.trim().isEmpty) {
      throw ArgumentError.value(chatbotKey, 'chatbotKey', 'must not be empty');
    }
    WidgetsFlutterBinding.ensureInitialized();
    _chatbotKey = chatbotKey.trim();
    _baseUrl = baseUrl;
    _navigatorKey = navigatorKey ?? _navigatorKey;
    ZackionAI.voice = voice ?? ZackionAI.voice;
    ZackionChat.controller();
  }

  /// Voice calls (`ZackionVoice()` from `zackion_ai_voice`), or null when not
  /// added. Set it here or pass `voice:` to [init].
  static ZackionVoiceCalls? voice;

  /// The navigator key passed to [init], if any.
  static GlobalKey<NavigatorState>? get navigatorKey => _navigatorKey;

  /// Shows the chat button on **every screen**. Use as `MaterialApp.builder`
  /// (or `MaterialApp.router(builder: ...)`), with a navigator key in [init]:
  ///
  /// ```dart
  /// final navKey = GlobalKey<NavigatorState>();
  /// ZackionAI.init(chatbotKey: '...', navigatorKey: navKey);
  /// MaterialApp(navigatorKey: navKey, builder: ZackionAI.builder, ...);
  /// ```
  static Widget builder(BuildContext context, Widget? child) =>
      ZackionChatOverlay(child: child ?? const SizedBox.shrink());

  /// The key passed to [init], or null.
  static String? get chatbotKey => _chatbotKey;

  /// The server passed to [init] (default `https://zackion-ai.com`).
  static String get baseUrl => _baseUrl;

  static ({String key, String baseUrl}) _resolve(
      String? chatbotKey, String? baseUrl) {
    final key = chatbotKey ?? _chatbotKey;
    if (key == null || key.isEmpty) {
      throw StateError(
          'No Zackion AI chatbot key. Call ZackionAI.init(chatbotKey: ...) in main(), or pass chatbotKey.');
    }
    return (key: key, baseUrl: baseUrl ?? _baseUrl);
  }
}

/// One-line entry points for the Zackion AI chat. [chatbotKey] defaults to
/// the one passed to [ZackionAI.init].
///
/// ```dart
/// // Open the chat from any button:
/// ZackionChat.open(context);
/// ```
abstract final class ZackionChat {
  static final _controllers = <String, ZackionChatController>{};

  /// The shared controller for [chatbotKey] (created on first use), so the
  /// conversation survives closing and reopening the chat.
  static ZackionChatController controller(
      [String? chatbotKey, String? baseUrl]) {
    final r = ZackionAI._resolve(chatbotKey, baseUrl);
    return _controllers.putIfAbsent(
        '${r.baseUrl}|${r.key}',
        () => ZackionChatController(chatbotKey: r.key, baseUrl: r.baseUrl)
          ..init());
  }

  /// Replaces the shared controller for a key (tests only).
  @visibleForTesting
  static void debugSetController(String chatbotKey, String baseUrl,
          ZackionChatController controller) =>
      _controllers['$baseUrl|$chatbotKey'] = controller;

  /// Opens the chat without a `BuildContext` (from a service, a
  /// notification tap, …). Needs `ZackionAI.init(navigatorKey: ...)`.
  static Future<void> show(
      {String? chatbotKey,
      String? baseUrl,
      bool fullScreen = false,
      ZackionLinkTap? onLinkTap}) {
    final ctx = ZackionAI._navigatorKey?.currentContext;
    if (ctx == null) {
      throw StateError(
          'ZackionChat.show needs ZackionAI.init(navigatorKey: ...) and that key on your MaterialApp.');
    }
    return open(ctx,
        chatbotKey: chatbotKey,
        baseUrl: baseUrl,
        fullScreen: fullScreen,
        onLinkTap: onLinkTap);
  }

  /// Opens the chat as a bottom sheet (or a full-screen page with
  /// [fullScreen]). Completes when the visitor closes it.
  static Future<void> open(
    BuildContext context, {
    String? chatbotKey,
    String? baseUrl,
    bool fullScreen = false,
    ZackionLinkTap? onLinkTap,
  }) {
    final c = controller(chatbotKey, baseUrl);
    if (fullScreen) {
      return Navigator.of(context).push<void>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (ctx) => Scaffold(
          body: SafeArea(
              child: ZackionChatView(
                  controller: c,
                  onLinkTap: onLinkTap,
                  onClose: () => Navigator.of(ctx).pop())),
        ),
      ));
    }
    final cfg = c.config;
    // Dashboard "size": small / medium / large chat window.
    final height =
        switch (cfg?.size) { 'small' => 0.75, 'large' => 1.0, _ => 0.9 };
    final glow = cfg != null && cfg.chatGlowEnabled
        ? glowShadows(ZackionChatColors.of(cfg).chatGlow, cfg.chatGlowSize)
        : null;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: FractionallySizedBox(
          heightFactor: MediaQuery.viewInsetsOf(ctx).bottom > 0 ? 1 : height,
          child: DecoratedBox(
            decoration: BoxDecoration(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
                boxShadow: glow),
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
              child: ZackionChatView(
                  controller: c,
                  onLinkTap: onLinkTap,
                  onClose: () => Navigator.of(ctx).pop()),
            ),
          ),
        ),
      ),
    );
  }

  /// The chat as a widget, using the shared controller for [chatbotKey].
  static Widget view(
          {Key? key,
          String? chatbotKey,
          String? baseUrl,
          ZackionLinkTap? onLinkTap,
          bool showHeader = true}) =>
      ZackionChatView(
          key: key,
          controller: controller(chatbotKey, baseUrl),
          onLinkTap: onLinkTap,
          showHeader: showHeader);
}
