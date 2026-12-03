/// Voice calls for the `zackion_ai` Flutter chat.
///
/// ```dart
/// void main() {
///   ZackionAI.init(chatbotKey: 'YOUR_CHATBOT_KEY', voice: ZackionVoice());
///   runApp(const MyApp());
/// }
/// ```
///
/// The chat header then shows a call button whenever the chatbot has voice
/// calls on (dashboard → Voice tab) and the plan includes them.
library;

import 'package:flutter/material.dart';
import 'package:zackion_ai/zackion_ai.dart';

import 'src/call.dart';
import 'src/call_screen.dart';

export 'src/audio.dart'
    show PcmVoicePlayer, RecordVoiceMic, VoiceMic, VoicePlayer;
export 'src/call.dart' show VoiceCallPhase, VoiceLine, ZackionVoiceCall;
export 'src/call_screen.dart' show ZackionVoiceCallScreen;

/// Adds voice calls to the chat. Pass it to `ZackionAI.init(voice: ...)`.
class ZackionVoice implements ZackionVoiceCalls {
  /// Creates the plug-in.
  ZackionVoice();

  @override
  Future<void> startCall(BuildContext context, ZackionChatController chat) =>
      Navigator.of(context).push<void>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ZackionVoiceCallScreen(call: ZackionVoiceCall(chat)),
      ));

  /// Starts a call from your own button (no chat open needed).
  static Future<void> call(BuildContext context,
          {String? chatbotKey, String? baseUrl}) =>
      ZackionVoice()
          .startCall(context, ZackionChat.controller(chatbotKey, baseUrl));
}
