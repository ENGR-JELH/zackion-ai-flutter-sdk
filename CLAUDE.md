# zackion_ai (Flutter SDK)

## What this is
The `zackion_ai` package on pub.dev (publisher `zackion-ai.com`). Flutter developers paste a Zackion AI chatbot key and get the chat in their app. It is the mobile counterpart of the website widget (`../Zackion-AI/app/chatbot.js` + `components/chatbots/ChatWidget.tsx`).

## Stack
- Dart / Flutter package. Min Flutter 3.27 / Dart 3.6 (`Color.withValues`).
- Deps: `http`, `cryptography` (AES-GCM), `shared_preferences`, `flutter_svg` (dashboard icons). Keep the list short: every dep is a dep for every customer app.
- Flutter is not on PATH: use `~/fvm/versions/stable/bin` (3.38.x) or another fvm version.

## Commands
Run in `packages/zackion_ai` and `packages/zackion_ai_voice`:
- Install: `flutter pub get` (also in `packages/zackion_ai/example/`)
- Test: `flutter test`
- Lint: `flutter analyze` (must be clean; `public_member_api_docs` is on)
- Format: `dart format .` at the **default width** (pub.dev's score checks it). Then `dart fix --apply` for brace lints.
- Score: `pana --no-warning .` (aim for 160/160; voice stays on `record` 6 on purpose: v7 needs Flutter 3.44)
- Example: `cd packages/zackion_ai/example && flutter run --dart-define=ZACKION_KEY=<chatbot key>`
- Publish check: `flutter pub publish --dry-run`. **Only the owner publishes** (`flutter pub publish`). Never run it without explicit approval.

## Structure
- Paths below are inside `packages/zackion_ai/`.
- `lib/zackion_ai.dart` holds the public exports. Anything not exported is private API.
- `lib/src/client.dart` is the HTTP client for the public API.
- `lib/src/controller.dart` holds conversation state, hand-off polling and persistence.
- `lib/src/ui/` holds the widgets (chat view, booking card, button, theme, markdown-lite).
- `lib/src/ui/icon_data.dart` is **generated** by `python3 tool/gen_icons.py ../../../Zackion-AI/components/chatbots/BubbleIcon.tsx`. Re-run it when dashboard icons change.
- Styling copies `Zackion-AI/components/chatbots/ChatWidget.tsx`: `hexLuminance`, `mixColor`, the auto-theme weights and the keyframe timings. Change both together.
- `test/fake_server.dart` mimics the server responses. Update it whenever the server contract changes.

## Packages in this repo (monorepo)
- `packages/zackion_ai` is the text chat, with no mic plugins.
- `packages/zackion_ai_voice` is calls (`record`, `flutter_pcm_sound`, `web_socket_channel`). For local dev, `pubspec_overrides.yaml` points it at `../zackion_ai`.
- **Publish order:** `zackion_ai` first. Then move `packages/zackion_ai_voice/pubspec_overrides.yaml` aside (pub refuses to publish with it) and publish `zackion_ai_voice`.
- Voice is a Dart port of `Zackion-AI/lib/voice/live.ts` + `components/chatbots/VoiceCallPanel.tsx`. Change them together.

## Server contract (lives in ../Zackion-AI)
| SDK call | Server route |
|---|---|
| config | `GET /api/embed-config/[key]?platform=mobile`. Accepts the embed key or the id. Mobile returns the mobile style (`guardrails.mobileStyleConfig`, or the website style until saved; `lib/mobile/style.ts`), `mobileEnabled` (plan `featureMobileSdk`), `voiceCallEnabled`, `voiceTitle`, `bookingEnabled`, `handoffEnabled`, `chatWidgetCharLimit`. |
| chat | `POST /api/chat/[chatbotId]`. **Needs the id, not the key.** Plain: `{message, conversationId, visitorId, stream:true}` → `text/plain` stream + `X-Conversation-Id`. Encrypted: `{message: enc({...})}` → newline-delimited `enc({text (whole so far), done, conversationId})`. JSON fallbacks: `{reply}`, `{encrypted}`, `{reply:"", handoff:{status}}`. |
| hand-off | `POST/GET /api/chat/[chatbotId]/handoff` |
| voice | `POST /api/voice/[chatbotId]/token` `{client:"mobile-sdk"}` → `{provider, token, model, callId, maxSeconds}`, then `/tool`, `/usage`, `/summary` |

- Chat and voice-token requests carry `client: "mobile-sdk"` (in the body, outside encryption). The server returns 403 when the plan lacks the Mobile SDK.
| booking | `GET/POST /api/booking/[chatbotId]`, `GET /api/booking/[chatbotId]/slots` |
| leads | `POST /api/leads/capture` |

- Tokens: `[[BOOKING]]` (show the booking card) and `[[HANDOFF]]` (request a person). These mirror `lib/booking/core.ts` and `lib/handoff/core.ts`.
- Encryption is AES-256-GCM: base64(iv12 ‖ ciphertext ‖ tag16), with JSON inside. It must stay byte-compatible with `Zackion-AI/lib/crypto.ts`. `test/crypto_test.dart` holds a ciphertext the server made with a throwaway test key.

## Gotchas
- Send **no custom headers**. The chat route only allows `Content-Type, x-embed-origin` for CORS, so extra headers break Flutter web.
- Mobile apps send no `Origin`, so the chatbot's allowed-domain list doesn't apply to them (server behavior).
- `visitorId` must match `^[A-Za-z0-9_-]{6,80}$`, or hand-off rejects it.
- Change the server contract in both repos together, and bump the SDK version and CHANGELOG.
