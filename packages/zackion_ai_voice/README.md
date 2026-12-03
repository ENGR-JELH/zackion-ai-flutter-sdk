# zackion_ai_voice

Voice calls for the [`zackion_ai`](https://pub.dev/packages/zackion_ai) Flutter chat. Your app users can talk to your Zackion AI chatbot by voice. It's the same call as the website widget: the same voice, the same knowledge, and the same plan minutes.

## Setup

```sh
flutter pub add zackion_ai zackion_ai_voice
```

```dart
import 'package:zackion_ai/zackion_ai.dart';
import 'package:zackion_ai_voice/zackion_ai_voice.dart';

void main() {
  ZackionAI.init(chatbotKey: 'YOUR_CHATBOT_KEY', voice: ZackionVoice());
  runApp(const MyApp());
}
```

The chat header shows a 📞 call button whenever the chatbot has voice calls on (Dashboard → your chatbot → **Voice**) and its plan includes voice and the Mobile SDK.

To start a call from your own button:

```dart
ElevatedButton(onPressed: () => ZackionVoice.call(context), child: const Text('Call us'));
```

## Microphone permission (required)

**iOS:** add this to `ios/Runner/Info.plist`:

```xml
<key>NSMicrophoneUsageDescription</key>
<string>So you can talk to our assistant by voice.</string>
```

**Android:** add these to `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
<uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/>
<uses-permission android:name="android.permission.INTERNET"/>
```

The app asks the user for the microphone the first time they call.

## How it works

1. The app asks Zackion AI for a single-use call token. The server checks the plan, minutes, simultaneous-call limit and call length.
2. The app connects directly to the voice provider configured in Zackion AI (Gemini Live or OpenAI Realtime). The prompt, voice and tools are locked into the token.
3. Knowledge-base lookups go through Zackion AI.
4. At hang-up the app reports the call length. If the owner has summaries on, it also sends the transcript, so the owner gets the call summary.

Echo cancellation is on, so the assistant's voice from the loudspeaker doesn't interrupt it. Calls work on Android and iOS; the web isn't supported yet.

## Why a separate package?

The core `zackion_ai` chat uses no microphone. Keeping voice separate means apps that only want text chat don't need microphone permissions, which Apple checks for.
