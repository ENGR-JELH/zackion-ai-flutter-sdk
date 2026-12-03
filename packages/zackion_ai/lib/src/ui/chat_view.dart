import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controller.dart';
import '../models.dart';
import 'booking_card.dart';
import 'message_text.dart';
import 'theme.dart';
import 'zackion_chat.dart';
import 'zackion_icon.dart';

/// The full chat UI (header, messages, suggestions, booking, message box).
///
/// Put it anywhere — a page, a tab, a bottom sheet. Pass either a
/// [controller] or use `ZackionChat.view(chatbotKey: …)`, which shares one
/// controller per chatbot key.
class ZackionChatView extends StatefulWidget {
  /// Creates the chat view.
  const ZackionChatView({
    super.key,
    required this.controller,
    this.onClose,
    this.onLinkTap,
    this.showHeader = true,
  });

  /// The conversation to show.
  final ZackionChatController controller;

  /// Shows a close button in the header when set.
  final VoidCallback? onClose;

  /// Opens links in replies (e.g. with `url_launcher`).
  final ZackionLinkTap? onLinkTap;

  /// Hide the header to use your own app bar.
  final bool showHeader;

  @override
  State<ZackionChatView> createState() => _ZackionChatViewState();
}

class _ZackionChatViewState extends State<ZackionChatView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  int _lastCount = 0;
  String _lastTail = '';

  ZackionChatController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _c.attachView();
    _c.init();
    _input.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(ZackionChatView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller
        ..removeListener(_changed)
        ..detachView();
      widget.controller
        ..addListener(_changed)
        ..attachView()
        ..init();
    }
  }

  @override
  void dispose() {
    _c
      ..removeListener(_changed)
      ..detachView();
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    final msgs = _c.messages;
    final tail = msgs.isEmpty ? '' : msgs.last.content;
    final grew = msgs.length != _lastCount || tail.length != _lastTail.length;
    _lastCount = msgs.length;
    _lastTail = tail;
    setState(() {});
    if (grew) _scrollToEnd();
  }

  void _scrollToEnd({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final pos = _scroll.position;
      // Follow new text only if the visitor hasn't scrolled up to read.
      if (force || pos.maxScrollExtent - pos.pixels < 160) {
        _scroll.jumpTo(pos.maxScrollExtent);
      }
    });
  }

  void _send([String? text]) {
    final t = (text ?? _input.text).trim();
    if (t.isEmpty || _c.sending) return;
    if (text == null) _input.clear();
    _c.send(t);
    _scrollToEnd(force: true);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _c.config;
    if (cfg == null) {
      return Material(
        color: Theme.of(context).colorScheme.surface,
        child: Column(children: [
          if (widget.showHeader && widget.onClose != null)
            Align(
                alignment: Alignment.topRight,
                child: IconButton(
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close),
                    tooltip: 'Close')),
          Expanded(
            child: Center(
              child: _c.status == ZackionChatStatus.error
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.wifi_off_rounded, size: 36),
                        const SizedBox(height: 12),
                        Text(_c.error ?? 'Could not load the chat.',
                            textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                            key: const ValueKey('zackion_retry_button'),
                            onPressed: _c.retry,
                            child: const Text('Try again')),
                      ]),
                    )
                  : const CircularProgressIndicator(),
            ),
          ),
        ]),
      );
    }

    final k = ZackionChatColors.of(cfg);
    final msgs = _c.messages;
    final bookingAt = _c.bookingMessageIndex;
    final typing = _c.sending &&
        (msgs.isEmpty || msgs.last.isUser || msgs.last.content.isEmpty);
    final welcome = _c.welcomeText;
    final suggestions = _c.suggestions;
    final rightUser = cfg.messageAlignment != 'left';

    final items = <Widget>[
      if (welcome.isNotEmpty)
        _Bubble(
            colors: k,
            user: false,
            rightUser: rightUser,
            child: _text(welcome, k, false)),
      for (var i = 0; i < msgs.length; i++)
        if (msgs[i].content.isNotEmpty ||
            !(i == msgs.length - 1 && _c.sending)) ...[
          _Bubble(
            colors: k,
            user: msgs[i].isUser,
            rightUser: rightUser,
            human: msgs[i].human,
            error: msgs[i].error,
            onTap: msgs[i].error && i == msgs.length - 1 && !_c.sending
                ? _c.retryLast
                : null,
            copyText: msgs[i].displayText,
            child: _text(_c.displayTextAt(i), k, msgs[i].isUser),
          ),
          if (i == bookingAt)
            ZackionBookingCard(
                key: ValueKey('booking-$i'), controller: _c, colors: k),
        ],
      if (typing)
        _Bubble(
            colors: k,
            user: false,
            rightUser: rightUser,
            child: _TypingDots(color: k.mutedText)),
    ];

    final scaler = MediaQuery.textScalerOf(context);
    return MediaQuery(
      // Dashboard "size" scales the text like the website (0.85 / 1 / 1.15).
      data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scaler.scale(14) / 14 * cfg.fontScale)),
      child: Material(
        color: k.background,
        child: Column(children: [
          if (widget.showHeader) _header(cfg.headerTitle, cfg.showAiStatus, k),
          if (_c.handoff != ZackionHandoffStatus.none)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              color: k.aiBubble,
              child: Text(
                _c.handoff == ZackionHandoffStatus.requested
                    ? '⏳ Waiting for a team member…'
                    : "🟢 You're chatting with a team member",
                style: TextStyle(
                    color: k.text, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          if (!_c.online)
            Container(
              key: const ValueKey('zackion_offline_banner'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              color: const Color(0xFFFEF3C7),
              child: const Text(
                "You're offline. Your chat is saved on this device.",
                style: TextStyle(
                    color: Color(0xFF92400E),
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              itemCount: items.length,
              itemBuilder: (_, i) => items[i],
            ),
          ),
          if (suggestions.isNotEmpty || _c.canRequestHandoff)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                children: [
                  for (var i = 0; i < suggestions.length; i++)
                    _Chip(
                        tapKey: ValueKey('zackion_suggestion_$i'),
                        label: suggestions[i],
                        colors: k,
                        onTap: () => _send(suggestions[i])),
                  if (_c.canRequestHandoff)
                    _Chip(
                        tapKey: const ValueKey('zackion_handoff_button'),
                        label: '🙋 Talk to a person',
                        colors: k,
                        onTap: _c.requestHandoff),
                ],
              ),
            ),
          _composer(cfg.inputPlaceholder, cfg.charLimit, k),
          if (cfg.showBranding)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('Powered by Zackion AI',
                  style: TextStyle(color: k.mutedText, fontSize: 10.5)),
            ),
        ]),
      ),
    );
  }

  Widget _text(String text, ZackionChatColors k, bool user) =>
      ZackionMessageText(
        text,
        style: TextStyle(
            color: user ? k.userText : k.text, fontSize: 14, height: 1.45),
        linkColor: user ? k.userText : k.accent,
        onLinkTap: widget.onLinkTap,
      );

  Widget _header(String title, bool showStatus, ZackionChatColors k) {
    final fg = k.headerText;
    return Container(
      decoration: BoxDecoration(gradient: k.header),
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      child: Row(children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: fg.withValues(alpha: 0.18),
          child: ZackionIcon(_c.config?.bubbleIcon ?? 'message-circle',
              size: 19, color: fg),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: fg, fontWeight: FontWeight.w700, fontSize: 15)),
                if (showStatus)
                  Row(children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                          color: _c.online
                              ? const Color(0xFF22C55E)
                              : const Color(0xFFF59E0B),
                          shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Text(_c.online ? 'Online' : 'Reconnecting…',
                        style: TextStyle(
                            color: fg.withValues(alpha: 0.85), fontSize: 11.5)),
                  ]),
              ]),
        ),
        if ((_c.config?.voiceCallEnabled ?? false) && ZackionAI.voice != null)
          IconButton(
            key: const ValueKey('zackion_call_button'),
            tooltip: 'Call',
            icon: Icon(Icons.call_rounded, color: fg),
            onPressed: () => ZackionAI.voice!.startCall(context, _c),
          ),
        PopupMenuButton<String>(
          key: const ValueKey('zackion_menu_button'),
          icon: Icon(Icons.more_vert, color: fg),
          tooltip: 'More',
          onSelected: (v) {
            if (v == 'person') _c.requestHandoff();
            if (v == 'new') _c.reset();
          },
          itemBuilder: (_) => [
            if (_c.canRequestHandoff)
              const PopupMenuItem(
                  key: ValueKey('zackion_menu_handoff'),
                  value: 'person',
                  child: Text('Talk to a person')),
            const PopupMenuItem(
                key: ValueKey('zackion_menu_new_chat'),
                value: 'new',
                child: Text('Start a new chat')),
          ],
        ),
        if (widget.onClose != null)
          IconButton(
              key: const ValueKey('zackion_close_button'),
              onPressed: widget.onClose,
              icon: Icon(Icons.close, color: fg),
              tooltip: 'Close'),
      ]),
    );
  }

  Widget _composer(String placeholder, int limit, ZackionChatColors k) {
    final canSend = _input.text.trim().isNotEmpty &&
        !_c.sending &&
        (limit <= 0 || _input.text.length <= limit);
    return Container(
      decoration:
          BoxDecoration(border: Border(top: BorderSide(color: k.border))),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: TextField(
            key: const ValueKey('zackion_message_input'),
            controller: _input,
            focusNode: _focus,
            minLines: 1,
            maxLines: 5,
            maxLength: limit > 0 ? limit : null,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            style: TextStyle(color: k.text, fontSize: 14),
            cursorColor: k.accent,
            decoration: InputDecoration(
              hintText: placeholder,
              hintStyle: TextStyle(color: k.mutedText),
              isDense: true,
              counterText: '',
              filled: true,
              fillColor: k.aiBubble,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Semantics(
          button: true,
          label: 'Send',
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: canSend ? 1 : 0.45,
            child: InkResponse(
              key: const ValueKey('zackion_send_button'),
              onTap: canSend ? _send : null,
              radius: 24,
              child: Container(
                width: 40,
                height: 40,
                decoration:
                    BoxDecoration(gradient: k.button, shape: BoxShape.circle),
                child: Center(
                    child: ZackionIcon(_c.config?.sendIcon ?? 'send',
                        size: 18, color: k.userText)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.colors,
    required this.user,
    required this.rightUser,
    required this.child,
    this.human = false,
    this.error = false,
    this.copyText,
    this.onTap,
  });

  final ZackionChatColors colors;
  final bool user;
  final bool rightUser;
  final bool human;
  final bool error;
  final String? copyText;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final right = rightUser ? user : !user;
    const r = Radius.circular(16);
    const tail = Radius.circular(4);
    final bubble = Container(
      constraints:
          BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: user
            ? null
            : (error
                ? colors.aiBubble.withValues(alpha: 0.6)
                : colors.aiBubble),
        gradient: user ? colors.userBubble : null,
        borderRadius: BorderRadius.only(
            topLeft: r,
            topRight: r,
            bottomLeft: right ? r : tail,
            bottomRight: right ? tail : r),
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (human)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('👤 Team member',
                    style: TextStyle(
                        color: colors.mutedText,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700)),
              ),
            child,
          ]),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Align(
        alignment: right ? Alignment.centerRight : Alignment.centerLeft,
        child: copyText == null || copyText!.isEmpty
            ? bubble
            : GestureDetector(
                onTap: onTap,
                onLongPress: () {
                  Clipboard.setData(ClipboardData(text: copyText!));
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(
                          content: Text('Copied'),
                          duration: Duration(seconds: 1)));
                },
                child: bubble,
              ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(
      {this.tapKey,
      required this.label,
      required this.colors,
      required this.onTap});
  final Key? tapKey;
  final String label;
  final ZackionChatColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: colors.background,
        shape: StadiumBorder(
            side: BorderSide(color: colors.accent.withValues(alpha: 0.45))),
        child: InkWell(
          key: tapKey,
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(label,
                style: TextStyle(
                    color: colors.dark ? colors.text : colors.accent,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600)),
          ),
        ),
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots({required this.color});
  final Color color;

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void initState() {
    super.initState();
    // Respect "reduce motion": keep the dots still.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
        _a.repeat();
      }
    });
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Typing',
      child: AnimatedBuilder(
        animation: _a,
        builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              child: Opacity(
                opacity: 0.35 +
                    0.65 * (1 - ((_a.value * 3 - i) % 3).clamp(0.0, 1.0)),
                child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                        color: widget.color, shape: BoxShape.circle)),
              ),
            ),
        ]),
      ),
    );
  }
}
