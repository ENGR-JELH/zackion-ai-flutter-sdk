import 'package:flutter/material.dart';
import 'package:zackion_ai/zackion_ai.dart';
import 'package:zackion_ai_voice/zackion_ai_voice.dart';

/// Run with your chatbot key (Dashboard → Chatbots → your bot → Embed):
///
///   flutter run --dart-define=ZACKION_KEY=your_chatbot_key
///
/// Voice calls need the chatbot's Voice tab switched on, and the microphone
/// permission in Info.plist / AndroidManifest.xml (see the package README).
const chatbotKey = String.fromEnvironment('ZACKION_KEY');

void main() {
  if (chatbotKey.isNotEmpty) {
    // `voice:` adds the call button to the chat header.
    ZackionAI.init(chatbotKey: chatbotKey, voice: ZackionVoice());
  }
  runApp(const VoiceExampleApp());
}

/// Example app: a chat button, and a "Call us" button that starts a call.
class VoiceExampleApp extends StatelessWidget {
  /// Creates the app.
  const VoiceExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zackion AI voice example',
      theme: ThemeData(colorSchemeSeed: const Color(0xFF074EB9)),
      home: Scaffold(
        appBar: AppBar(title: const Text('My Shop')),
        body: Center(
          child: chatbotKey.isEmpty
              ? const Text(
                  'Run with --dart-define=ZACKION_KEY=your_chatbot_key')
              : Builder(
                  builder: (context) => FilledButton.icon(
                    icon: const Icon(Icons.call),
                    label: const Text('Call us'),
                    onPressed: () => ZackionVoice.call(context),
                  ),
                ),
        ),
        floatingActionButton:
            chatbotKey.isEmpty ? null : const ZackionChatButton(),
      ),
    );
  }
}
