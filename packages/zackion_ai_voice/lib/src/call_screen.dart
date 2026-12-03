import 'package:flutter/material.dart';
import 'package:zackion_ai/zackion_ai.dart';

import 'call.dart';

/// Full-screen voice call in the chatbot's mobile style: avatar that pulses
/// while the assistant talks, live transcript, mute and hang-up.
class ZackionVoiceCallScreen extends StatefulWidget {
  /// Creates the screen for [call] (started automatically).
  const ZackionVoiceCallScreen({super.key, required this.call});

  /// The call to show.
  final ZackionVoiceCall call;

  @override
  State<ZackionVoiceCallScreen> createState() => _ZackionVoiceCallScreenState();
}

class _ZackionVoiceCallScreenState extends State<ZackionVoiceCallScreen> {
  final _scroll = ScrollController();

  ZackionVoiceCall get _call => widget.call;

  @override
  void initState() {
    super.initState();
    _call.addListener(_changed);
    _call.start();
  }

  @override
  void dispose() {
    _call.removeListener(_changed);
    _call.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  String _clock(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final cfg = _call.chat.config;
    final k = cfg == null ? null : ZackionChatColors.of(cfg);
    final title = cfg?.voiceTitle ?? cfg?.headerTitle ?? 'Assistant';
    final fg = k?.headerText ?? Colors.white;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final level = reduceMotion ? 0.0 : _call.aiLevel;
    final status = switch (_call.phase) {
      VoiceCallPhase.connecting => 'Calling…',
      VoiceCallPhase.live => _call.muted
          ? 'Muted · ${_clock(_call.elapsed)}'
          : _clock(_call.elapsed),
      VoiceCallPhase.ended => _call.note.isEmpty ? 'Call ended' : _call.note,
      VoiceCallPhase.error => _call.note,
    };
    final done = _call.phase == VoiceCallPhase.ended ||
        _call.phase == VoiceCallPhase.error;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) => _call.end(),
      child: Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
              gradient: k?.header ??
                  const LinearGradient(
                      colors: [Color(0xFF074EB9), Color(0xFF06B6D4)])),
          child: SafeArea(
            child: Column(children: [
              Align(
                alignment: Alignment.topLeft,
                child: IconButton(
                  key: const ValueKey('zackion_call_back'),
                  tooltip: 'Back to chat',
                  icon: Icon(Icons.arrow_back, color: fg),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
              const SizedBox(height: 12),
              AnimatedScale(
                duration: const Duration(milliseconds: 120),
                scale: 1 + level * 0.12,
                child: Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: fg.withValues(alpha: 0.16),
                    boxShadow: [
                      BoxShadow(
                          color: fg.withValues(alpha: 0.10 + level * 0.3),
                          blurRadius: 24 + level * 30)
                    ],
                  ),
                  child: Center(
                      child: ZackionIcon(cfg?.bubbleIcon ?? 'message-circle',
                          size: 48, color: fg)),
                ),
              ),
              const SizedBox(height: 16),
              Text(title,
                  style: TextStyle(
                      color: fg, fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Semantics(
                liveRegion: true,
                child: Text(status,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: fg.withValues(alpha: 0.85), fontSize: 14)),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                      color: fg.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16)),
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(14),
                    itemCount: _call.lines.length,
                    itemBuilder: (_, i) {
                      final l = _call.lines[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text.rich(TextSpan(children: [
                          TextSpan(
                              text: l.role == 'user' ? 'You: ' : '$title: ',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          TextSpan(text: l.text.trim()),
                        ])),
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: done
                    ? FilledButton(
                        key: const ValueKey('zackion_call_close'),
                        style: FilledButton.styleFrom(
                            backgroundColor: fg,
                            foregroundColor: k?.accent ?? Colors.black),
                        onPressed: () => Navigator.of(context).maybePop(),
                        child: const Text('Back to chat'),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                            _RoundButton(
                              key: const ValueKey('zackion_call_mute'),
                              label: _call.muted ? 'Unmute' : 'Mute',
                              icon: _call.muted
                                  ? Icons.mic_off_rounded
                                  : Icons.mic_rounded,
                              color: fg.withValues(alpha: 0.2),
                              iconColor: fg,
                              onTap: _call.phase == VoiceCallPhase.live
                                  ? _call.toggleMute
                                  : null,
                            ),
                            const SizedBox(width: 32),
                            _RoundButton(
                              key: const ValueKey('zackion_call_end'),
                              label: 'End call',
                              icon: Icons.call_end_rounded,
                              color: const Color(0xFFEF4444),
                              iconColor: Colors.white,
                              onTap: () => _call.end(),
                            ),
                          ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton(
      {super.key,
      required this.label,
      required this.icon,
      required this.color,
      required this.iconColor,
      this.onTap});
  final String label;
  final IconData icon;
  final Color color;
  final Color iconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: color,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
              dimension: 64, child: Icon(icon, color: iconColor, size: 28)),
        ),
      ),
    );
  }
}
