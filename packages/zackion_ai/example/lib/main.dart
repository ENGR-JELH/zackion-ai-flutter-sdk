import 'package:flutter/material.dart';
import 'package:zackion_ai/zackion_ai.dart';

/// Run with your chatbot key (Dashboard → Chatbots → your bot → Embed):
///
///   flutter run --dart-define=ZACKION_KEY=your_chatbot_key
const chatbotKey = String.fromEnvironment('ZACKION_KEY');

/// Optional: point at a local Zackion AI dev server, e.g. http://localhost:3000
const baseUrl = String.fromEnvironment(
  'ZACKION_BASE_URL',
  defaultValue: zackionDefaultBaseUrl,
);

void main() {
  // Set the key once. Every Zackion widget below uses it.
  if (chatbotKey.isNotEmpty) {
    ZackionAI.init(chatbotKey: chatbotKey, baseUrl: baseUrl);
  }
  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zackion AI example',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF074EB9),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF074EB9),
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    if (chatbotKey.isEmpty) {
      return const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Run with your chatbot key:\n\nflutter run --dart-define=ZACKION_KEY=your_chatbot_key',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('My Shop')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Three ways to show the chat:',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            icon: const Icon(Icons.chat),
            label: const Text('Open chat (bottom sheet)'),
            onPressed: () => ZackionChat.open(context),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.fullscreen),
            label: const Text('Open chat (full screen)'),
            onPressed: () => ZackionChat.open(context, fullScreen: true),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.tab),
            label: const Text('Chat inside a page'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Support')),
                  body: ZackionChat.view(showHeader: false),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('…or tap the round button below.'),
        ],
      ),
      floatingActionButton: const ZackionChatButton(),
    );
  }
}
