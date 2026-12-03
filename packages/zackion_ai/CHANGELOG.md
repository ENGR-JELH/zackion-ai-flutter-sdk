## 0.1.2

- Homepage now points to the Flutter guide: https://zackion-ai.com/flutter
- Repository link points to the `main` branch.

## 0.1.1

- Shorter pub.dev description; repository and issue tracker links.
- Standard Dart formatting.

## 0.1.0

- First release.
- Uses the dashboard's separate **mobile app** style (`?platform=mobile`). The Mobile SDK is a plan feature, with a clear message when it isn't included.
- Place the chat anywhere: your own button (`ZackionChat.open` / `ZackionChat.show`), the ready-made button, a custom bubble (`builder`), globally on every screen (`ZackionAI.builder`) with hide rules (`hideOnRoutes`, `ZackionChatHidden`), or inside a page (`ZackionChat.view`).
- Works offline: the saved conversation and the last settings stay available, with tap-to-retry for unsent messages.
- Voice calls through the companion package `zackion_ai_voice` (`ZackionAI.init(voice: ZackionVoice())`).
- `ZackionAI.init(chatbotKey: …)` in `main()`: set the key once; widgets need no key.
- Follows the dashboard's Style settings like the website: bubble and send icons (same 48 icons and emoji), size, gradient angle, button and chat-window glow, all 9 button animations (off with reduce motion), online dot, and the website's "auto" theme formulas.
- `ZackionChatOverlay`: places the button from the dashboard's position and offsets.
- Test keys on the chat controls (`zackion_send_button`, …).
- `ZackionChatButton`, `ZackionChat.open`, `ZackionChat.view` and `ZackionChatView`: a ready-made chat in your chatbot's colors.
- Replies stream in as they are written. Encrypted plans are supported.
- Suggested questions from the welcome message and from replies.
- In-chat appointment booking (service → day → time → details).
- Live hand-off to a team member, with an unread badge.
- Lead capture, character limit, light/dark/auto theme.
- The conversation is remembered on the device (7 days).
- `ZackionChatController` and `ZackionClient` for custom UIs.
