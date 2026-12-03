## 0.1.2

- Allows `record` 7 (Flutter 3.44+) as well as `record` 6, so apps on older Flutter keep working.
- Fix: a call ended while it was still connecting now reports its usage reliably.
- Homepage points to https://zackion-ai.com/flutter; repository link points to `main`.

## 0.1.1

- Example app (`example/`).
- Repository and issue tracker links; standard Dart formatting.
- Tested minimum dependency versions (`record` 6.1, `flutter_pcm_sound` 3.3). Stays on `record` 6 so apps on Flutter older than 3.44 can use it.

## 0.1.0

- First release: voice calls for `zackion_ai` (Gemini Live and OpenAI Realtime, chosen in Zackion AI).
- Call screen in the chatbot's mobile style, with a live transcript, mute and hang-up.
- Knowledge lookups, the plan's call length limit, and usage and summary reports, like the website.
- `ZackionVoice.call(context)` to start a call from your own button.
