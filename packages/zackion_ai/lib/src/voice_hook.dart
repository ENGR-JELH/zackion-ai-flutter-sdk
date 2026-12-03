import 'package:flutter/widgets.dart';

import 'controller.dart';

/// Voice calls plug into the chat through this interface, so the core
/// `zackion_ai` package needs no microphone or audio plugins. The
/// `zackion_ai_voice` package implements it:
///
/// ```dart
/// ZackionAI.init(chatbotKey: '...', voice: ZackionVoice());
/// ```
abstract class ZackionVoiceCalls {
  /// Base constructor for voice plug-ins.
  const ZackionVoiceCalls();

  /// Starts a voice call with [chat]'s chatbot (shows the call screen).
  Future<void> startCall(BuildContext context, ZackionChatController chat);
}
