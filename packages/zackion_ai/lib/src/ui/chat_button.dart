import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../config.dart';
import '../controller.dart';
import 'message_text.dart';
import 'placement.dart';
import 'theme.dart';
import 'zackion_chat.dart';
import 'zackion_icon.dart';

/// What a custom chat button gets from [ZackionChatButton.builder] and
/// [ZackionChatOverlay.buttonBuilder].
class ZackionChatLauncher {
  /// Creates the launcher state.
  const ZackionChatLauncher(
      {required this.open,
      required this.unread,
      required this.online,
      this.config});

  /// Opens the chat. Call it from your button's `onPressed`.
  final VoidCallback open;

  /// Team replies that arrived while the chat was closed (for a badge).
  final int unread;

  /// False after a network error.
  final bool online;

  /// The chatbot's mobile style from the dashboard (null while loading), if
  /// you want to reuse its colors or icon.
  final ZackionChatConfig? config;
}

/// Builds your own chat button. Call `chat.open` when it's pressed.
typedef ZackionChatButtonBuilder = Widget Function(
    BuildContext context, ZackionChatLauncher chat);

/// The round chat button, styled from the dashboard like the website's: icon,
/// colors and gradient angle, glow, animation and the "online" dot. It also
/// shows a badge when the team replies while the chat is closed.
///
/// Use it as `Scaffold.floatingActionButton`, anywhere in a layout, or let
/// [ZackionChatOverlay] place it where the dashboard's position says.
class ZackionChatButton extends StatefulWidget {
  /// Creates the button.
  const ZackionChatButton({
    super.key,
    this.chatbotKey,
    this.baseUrl,
    this.fullScreen = false,
    this.onLinkTap,
    this.onPressed,
    this.icon,
    this.size = 56,
    this.tooltip = 'Chat with us',
    this.builder,
  });

  /// Draw your own button instead (any widget). It still opens the shared
  /// chat and gets the unread count:
  ///
  /// ```dart
  /// ZackionChatButton(builder: (context, chat) => FilledButton(onPressed: chat.open, child: Text('Help (${chat.unread})')))
  /// ```
  final ZackionChatButtonBuilder? builder;

  /// Chatbot key. Defaults to the one passed to `ZackionAI.init`.
  final String? chatbotKey;

  /// Zackion AI server. Defaults to `ZackionAI.baseUrl`.
  final String? baseUrl;

  /// Open as a full-screen page instead of a bottom sheet.
  final bool fullScreen;

  /// Opens links in replies (e.g. with `url_launcher`).
  final ZackionLinkTap? onLinkTap;

  /// Replaces the default action (opening the chat).
  final VoidCallback? onPressed;

  /// Overrides the dashboard's chat button icon.
  final IconData? icon;

  /// Button diameter (the website uses 56).
  final double size;

  /// Accessibility label and long-press hint.
  final String tooltip;

  @override
  State<ZackionChatButton> createState() => _ZackionChatButtonState();
}

class _ZackionChatButtonState extends State<ZackionChatButton> {
  late ZackionChatController _c =
      ZackionChat.controller(widget.chatbotKey, widget.baseUrl);

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
  }

  @override
  void didUpdateWidget(ZackionChatButton old) {
    super.didUpdateWidget(old);
    if (old.chatbotKey != widget.chatbotKey || old.baseUrl != widget.baseUrl) {
      _c.removeListener(_changed);
      _c = ZackionChat.controller(widget.chatbotKey, widget.baseUrl)
        ..addListener(_changed);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _open() {
    if (widget.onPressed != null) {
      widget.onPressed!();
    } else {
      ZackionChat.open(context,
          chatbotKey: widget.chatbotKey,
          baseUrl: widget.baseUrl,
          fullScreen: widget.fullScreen,
          onLinkTap: widget.onLinkTap);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _c.config;
    if (widget.builder != null) {
      return widget.builder!(
          context,
          ZackionChatLauncher(
              open: _open, unread: _c.unread, online: _c.online, config: cfg));
    }
    final k = cfg == null ? null : ZackionChatColors.of(cfg);
    final primary = Theme.of(context).colorScheme.primary;
    final bg = k?.button ?? LinearGradient(colors: [primary, primary]);
    final unread = _c.unread;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final animation =
        reduceMotion || cfg == null ? 'none' : cfg.bubbleAnimation;
    final glowOn = cfg?.glowEnabled ?? false;
    final baseShadow = glowOn
        ? glowShadows(k!.glow, cfg!.glowSize)
        : const [
            BoxShadow(
                color: Color(0x33000000), blurRadius: 20, offset: Offset(0, 4))
          ];

    Widget icon = widget.icon != null
        ? Icon(widget.icon, color: Colors.white, size: widget.size * 0.43)
        : ZackionIcon(cfg?.bubbleIcon ?? 'message-circle',
            size: widget.size * 0.43);

    Widget button = _AnimatedButton(
      animation: animation,
      size: widget.size,
      gradient: bg,
      shadows: baseShadow,
      glowColor: k?.glow ?? primary,
      glowSize: cfg?.glowSize ?? 20,
      icon: icon,
      onTap: _open,
    );

    final showDot = (cfg?.showAiStatus ?? false) && unread == 0;
    // No Tooltip above the app's navigator (ZackionChatOverlay in MaterialApp.builder has no Overlay).
    final hasOverlay = Overlay.maybeOf(context) != null;
    final result = Semantics(
      button: true,
      label: unread > 0 ? '${widget.tooltip}, $unread new' : widget.tooltip,
      child: Stack(clipBehavior: Clip.none, children: [
        button,
        if (showDot)
          Positioned(
            right: 2,
            top: 2,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: _c.online
                    ? const Color(0xFF4ADE80)
                    : const Color(0xFFF87171),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
        if (unread > 0)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: const Color(0xFFEF4444),
                  borderRadius: BorderRadius.circular(10)),
              child: Text('$unread',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700)),
            ),
          ),
      ]),
    );
    return hasOverlay
        ? Tooltip(message: widget.tooltip, child: result)
        : result;
  }
}

/// The website's button animations (`chationBtnPulse`, `chationRipple`, …).
class _AnimatedButton extends StatefulWidget {
  const _AnimatedButton({
    required this.animation,
    required this.size,
    required this.gradient,
    required this.shadows,
    required this.glowColor,
    required this.glowSize,
    required this.icon,
    required this.onTap,
  });

  final String animation;
  final double size;
  final Gradient gradient;
  final List<BoxShadow> shadows;
  final Color glowColor;
  final double glowSize;
  final Widget icon;
  final VoidCallback onTap;

  @override
  State<_AnimatedButton> createState() => _AnimatedButtonState();
}

class _AnimatedButtonState extends State<_AnimatedButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this);

  static Duration _duration(String a) => switch (a) {
        'breathing' || 'shimmer' => const Duration(seconds: 3),
        'ripple' || 'ring-spin' => const Duration(milliseconds: 1500),
        'cyber-dots' => const Duration(milliseconds: 1600),
        _ => const Duration(seconds: 2),
      };

  void _sync() {
    if (widget.animation == 'none') {
      _a.stop();
      _a.value = 0;
    } else {
      _a.duration = _duration(widget.animation);
      if (!_a.isAnimating) _a.repeat();
    }
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_AnimatedButton old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation) _sync();
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  /// 0 → 1 → 0 over one cycle (CSS `0%, 100% { a } 50% { b }` with ease-in-out).
  double get _wave => Curves.easeInOut.transform(1 - (2 * _a.value - 1).abs());

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _a,
      builder: (context, _) {
        final anim = widget.animation;
        final t = _a.value;
        var shadows = widget.shadows;
        if (anim == 'glow-pulse') {
          shadows = [
            ...shadows,
            BoxShadow(
                color: widget.glowColor.withValues(alpha: _wave),
                blurRadius: widget.glowSize * 2 + 10),
          ];
        }

        Widget content = widget.icon;
        switch (anim) {
          case 'cyber-dots':
            content = Container(
              width: widget.size * 0.79,
              height: widget.size * 0.79,
              decoration: const BoxDecoration(
                  color: Color(0x40000000), shape: BoxShape.circle),
              child:
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  _CyberDot(phase: (t - i * 0.2 / 1.6) % 1.0),
                ],
              ]),
            );
          case 'ripple':
            content = Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  widget.icon,
                  Transform.scale(
                    scale: 0.8 + t,
                    child: Opacity(
                      opacity: 0.6 * (1 - t),
                      child: Container(
                        width: widget.size * 0.43,
                        height: widget.size * 0.43,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.6),
                                width: 2)),
                      ),
                    ),
                  ),
                ]);
          case 'ring-spin':
            content = Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  widget.icon,
                  Transform.rotate(
                    angle: t * 2 * math.pi,
                    child: SizedBox.square(
                        dimension: widget.size * 0.43 + 8,
                        child: const CustomPaint(painter: _RingPainter())),
                  ),
                ]);
        }

        Widget body = Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
              gradient: widget.gradient,
              shape: BoxShape.circle,
              boxShadow: shadows),
          child: ClipOval(
            child: Stack(fit: StackFit.expand, children: [
              Center(child: content),
              if (anim == 'shimmer')
                IgnorePointer(
                  child: FractionalTranslation(
                    translation: Offset(-2 + 4 * t, 0),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          Color(0x00FFFFFF),
                          Color(0x4DFFFFFF),
                          Color(0x00FFFFFF)
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        );

        body = Material(
          type: MaterialType.transparency,
          child: InkWell(
              customBorder: const CircleBorder(),
              onTap: widget.onTap,
              child: body),
        );

        switch (anim) {
          case 'pulse':
            return Transform.scale(scale: 1 + 0.08 * _wave, child: body);
          case 'breathing':
            return Transform.scale(scale: 1 + 0.04 * _wave, child: body);
          case 'bounce':
            return Transform.translate(
                offset: Offset(0, -8 * _wave), child: body);
          case 'wiggle':
            // 0% 0°, 25% -5°, 75% 5°, 100% 0°
            final deg = t < 0.25
                ? -5 * (t / 0.25)
                : (t < 0.75
                    ? -5 + 10 * ((t - 0.25) / 0.5)
                    : 5 * (1 - (t - 0.75) / 0.25));
            return Transform.rotate(angle: deg * math.pi / 180, child: body);
        }
        return body;
      },
    );
  }
}

class _CyberDot extends StatelessWidget {
  const _CyberDot({required this.phase});
  final double phase;

  @override
  Widget build(BuildContext context) {
    // 0%, 60%, 100% { opacity .3; scale .6 }  30% { opacity 1; scale 1 }
    final p = phase < 0.3
        ? phase / 0.3
        : (phase < 0.6 ? 1 - (phase - 0.3) / 0.3 : 0.0);
    return Opacity(
      opacity: 0.3 + 0.7 * p,
      child: Transform.scale(
        scale: 0.6 + 0.4 * p,
        child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
                color: Colors.white, shape: BoxShape.circle)),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    // A circle with the top quarter missing (CSS border-top-color: transparent).
    canvas.drawArc(
        Offset.zero & size, -math.pi / 4, 1.5 * math.pi, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => false;
}

/// Puts a [ZackionChatButton] over [child] where the dashboard's **Position**
/// and **Offset** settings say (bottom-right, 24 px … by default), like the
/// website widget. The button hides while the chat is open.
///
/// ```dart
/// // One screen:
/// Scaffold(body: ZackionChatOverlay(child: MyHomeBody()));
///
/// // Every screen: wrap the app and pass your navigator key.
/// final navKey = GlobalKey<NavigatorState>();
/// MaterialApp(
///   navigatorKey: navKey,
///   builder: (context, child) => ZackionChatOverlay(navigatorKey: navKey, child: child!),
/// );
/// ```
class ZackionChatOverlay extends StatefulWidget {
  /// Creates the overlay.
  const ZackionChatOverlay({
    super.key,
    required this.child,
    this.chatbotKey,
    this.baseUrl,
    this.navigatorKey,
    this.fullScreen = false,
    this.onLinkTap,
    this.buttonBuilder,
    this.hideOnRoutes = const {},
  });

  /// Use your own button widget instead of the dashboard-styled one. It is
  /// still placed at the dashboard's position.
  final ZackionChatButtonBuilder? buttonBuilder;

  /// Route names where the button hides, e.g. `{'/login', '/checkout'}`.
  /// Needs `navigatorObservers: [ZackionAI.navigatorObserver]`. You can also
  /// wrap a screen in [ZackionChatHidden].
  final Set<String> hideOnRoutes;

  /// Your screen or app.
  final Widget child;

  /// Chatbot key. Defaults to the one passed to `ZackionAI.init`.
  final String? chatbotKey;

  /// Zackion AI server. Defaults to `ZackionAI.baseUrl`.
  final String? baseUrl;

  /// Needed when the overlay wraps the whole app (`MaterialApp.builder`),
  /// which sits above the app's navigator. Defaults to the key passed to
  /// `ZackionAI.init`.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Open as a full-screen page instead of a bottom sheet.
  final bool fullScreen;

  /// Opens links in replies.
  final ZackionLinkTap? onLinkTap;

  @override
  State<ZackionChatOverlay> createState() => _ZackionChatOverlayState();
}

class _ZackionChatOverlayState extends State<ZackionChatOverlay> {
  late ZackionChatController _c =
      ZackionChat.controller(widget.chatbotKey, widget.baseUrl);
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    ZackionAI.navigatorObserver.current.addListener(_changed);
    zackionHiddenRoutes.addListener(_changed);
  }

  @override
  void didUpdateWidget(ZackionChatOverlay old) {
    super.didUpdateWidget(old);
    if (old.chatbotKey != widget.chatbotKey || old.baseUrl != widget.baseUrl) {
      _c.removeListener(_changed);
      _c = ZackionChat.controller(widget.chatbotKey, widget.baseUrl)
        ..addListener(_changed);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    ZackionAI.navigatorObserver.current.removeListener(_changed);
    zackionHiddenRoutes.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    // Route changes can arrive mid-build; rebuild after the frame then.
    if (WidgetsBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => mounted ? setState(() {}) : null);
    } else {
      setState(() {});
    }
  }

  bool get _hiddenHere {
    final route = ZackionAI.navigatorObserver.current.value;
    if (route == null) return false;
    return widget.hideOnRoutes.contains(route.settings.name) ||
        zackionHiddenRoutes.value.contains(route);
  }

  Future<void> _openChat() async {
    final ctx =
        (widget.navigatorKey ?? ZackionAI.navigatorKey)?.currentContext ??
            context;
    if (Navigator.maybeOf(ctx) == null) {
      throw StateError(
          'ZackionChatOverlay is above your navigator. Pass the app\'s navigatorKey to ZackionAI.init(navigatorKey: ...) '
          'and MaterialApp(navigatorKey: ...).');
    }
    setState(() => _open = true);
    try {
      await ZackionChat.open(ctx,
          chatbotKey: widget.chatbotKey,
          baseUrl: widget.baseUrl,
          fullScreen: widget.fullScreen,
          onLinkTap: widget.onLinkTap);
    } finally {
      if (mounted) setState(() => _open = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _c.config ?? const ZackionChatConfig(id: '', name: '');
    final pad = MediaQuery.paddingOf(context);
    final left = cfg.bubblePosition.contains('left');
    final top = cfg.bubblePosition.contains('top');
    return Stack(children: [
      widget.child,
      if (!_open && !_hiddenHere)
        Positioned(
          left: left ? cfg.offsetX + pad.left : null,
          right: left ? null : cfg.offsetX + pad.right,
          top: top ? cfg.offsetY + pad.top : null,
          bottom: top ? null : cfg.offsetY + pad.bottom,
          child: ZackionChatButton(
            key: const ValueKey('zackion_chat_button'),
            chatbotKey: widget.chatbotKey,
            baseUrl: widget.baseUrl,
            onPressed: _openChat,
            builder: widget.buttonBuilder,
          ),
        ),
    ]);
  }
}
