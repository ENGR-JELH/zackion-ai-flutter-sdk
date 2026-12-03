# zackion_ai

Add your [Zackion AI](https://zackion-ai.com) chatbot to a Flutter app with one key.
It is the same chatbot as your website widget, with the same knowledge, colors and plan features. Your app gets a ready-made chat screen.

- Replies stream in as the AI writes them
- Suggested questions appear as tappable chips
- Visitors can book an appointment inside the chat (if your plan and chatbot have booking on)
- Visitors can hand the chat over to a person on your team, who answers from Telegram (if your plan has hand-off and Telegram is linked)
- Contact details are captured from the chat (if lead capture is on)
- Works on encrypted plans
- Uses your dashboard colors and title, with light, dark and auto themes
- The conversation is remembered between app launches
- Runs on Android, iOS and web

## 1. Get your chatbot key

In the Zackion AI dashboard, go to **Chatbots**, open your chatbot, then open **Embed**. Copy the **Embed Key**. It's the same value as `data-key` in the website snippet.

## 2. Install

```sh
flutter pub add zackion_ai
```

## 3. Set the key in `main.dart`

```dart
import 'package:flutter/material.dart';
import 'package:zackion_ai/zackion_ai.dart';

void main() {
  ZackionAI.init(chatbotKey: 'YOUR_CHATBOT_KEY');
  runApp(const MyApp());
}
```

`init` also loads the chat settings in the background, so the chat opens straight away in your colors.

## 4. Show the chat (anywhere you like)

### Your own button

```dart
ElevatedButton(
  onPressed: () => ZackionChat.open(context),          // bottom sheet
  child: const Text('Chat with us'),
);

ZackionChat.open(context, fullScreen: true);           // or full screen
ZackionChat.show();                                    // no context (needs navigatorKey in init)
```

### The ready-made chat button, on one screen

```dart
Scaffold(floatingActionButton: const ZackionChatButton());
```

It uses the dashboard's mobile style (icon, colors, glow, animation) and shows a badge when your team replies while the chat is closed.

### Your own bubble design, with the chat's state

```dart
ZackionChatButton(
  builder: (context, chat) => Badge(
    isLabelVisible: chat.unread > 0,
    label: Text('${chat.unread}'),
    child: FloatingActionButton(onPressed: chat.open, child: const Icon(Icons.support_agent)),
  ),
);
```

### On every screen (global)

```dart
final navKey = GlobalKey<NavigatorState>();

void main() {
  ZackionAI.init(chatbotKey: 'YOUR_CHATBOT_KEY', navigatorKey: navKey);
  runApp(MaterialApp(
    navigatorKey: navKey,
    navigatorObservers: [ZackionAI.navigatorObserver], // only needed to hide it on some screens
    builder: ZackionAI.builder,                       // the chat button floats over every screen
    home: const HomePage(),
  ));
}
```

It sits where the dashboard's mobile **Position** and **Offsets** say, and hides while the chat is open. To use your own bubble globally, use `builder: (context, child) => ZackionChatOverlay(buttonBuilder: …, child: child!)`. With go_router, use `MaterialApp.router(builder: ZackionAI.builder)` and `GoRouter(navigatorKey: navKey, observers: [ZackionAI.navigatorObserver])`.

To hide the global button on some screens:

```dart
ZackionChatOverlay(hideOnRoutes: {'/login', '/checkout'}, child: child!)  // by route name
return ZackionChatHidden(child: Scaffold(...));                           // or wrap a screen
```

### Inside a page, tab, drawer or dialog

```dart
Scaffold(appBar: AppBar(title: const Text('Support')), body: ZackionChat.view(showHeader: false));
```

The button, the sheet, the view and the global button all share one conversation.

## Voice calls

Add the companion package [`zackion_ai_voice`](https://pub.dev/packages/zackion_ai_voice) and pass `voice: ZackionVoice()` to `init`. A call button then appears in the chat header when the chatbot has voice calls on. It's a separate package so text-only apps don't need microphone permissions.

## Offline

The conversation and the last chat settings are saved on the device. With no internet, the chat still opens with its history and an "offline" note. A message that couldn't be sent shows "Tap to try again". Conversations are kept for 7 days. `persist: false` on a `ZackionChatController` turns this off.

## Open links in replies

Links in replies are underlined. To make them open, pass `onLinkTap`, for example with [`url_launcher`](https://pub.dev/packages/url_launcher):

```dart
ZackionChatButton(
  onLinkTap: (url) => launchUrl(url, mode: LaunchMode.externalApplication),
);
```

## Signed-in users

By default each device gets a random visitor id. If your app has accounts, pass your own id so one user's chats stay together. The id must be 6–80 letters, digits, `_` or `-`.

```dart
final chat = ZackionChatController(chatbotKey: 'YOUR_CHATBOT_KEY', visitorId: 'user_${user.id}');
ZackionChatView(controller: chat);
```

## Build your own UI

`ZackionChatController` is a `ChangeNotifier` that holds the conversation:

```dart
final chat = ZackionChatController(chatbotKey: 'YOUR_CHATBOT_KEY');
await chat.init();

chat.addListener(() {
  print(chat.messages.last.displayText); // the whole reply so far, while streaming
});
await chat.send('Do you open on Sundays?');

chat.suggestions;        // follow-up questions for chips
chat.bookingMessageIndex; // message that should show the booking form, or -1
chat.requestHandoff();   // bring in a person
chat.reset();            // start a new conversation
```

For the lowest level, `ZackionClient` exposes the HTTP API directly: `fetchConfig`, `sendMessage` (a stream), `bookingOptions`, `bookingSlots`, `createBooking`, `requestHandoff` and `pollHandoff`.

## Test keys

The SDK's controls have keys for widget tests, Maestro and Marionette: `zackion_message_input`, `zackion_send_button`, `zackion_suggestion_0`…, `zackion_handoff_button`, `zackion_menu_button`, `zackion_menu_new_chat`, `zackion_close_button`, `zackion_booking_confirm`, `zackion_retry_button`.

## Settings come from your dashboard

You don't style the chat in code. It reads your chatbot's **mobile app** style from Zackion AI (Dashboard → your chatbot → Style → **Mobile app**). That style is separate from the website widget's, so changing your website never changes the app; until you save a mobile style, it copies the website's. The Mobile SDK is a plan feature: without it, the chat shows a short "not included in this plan" message.

| Dashboard setting | In the app |
|---|---|
| Theme color, light / dark / **auto** | Same colors. "Auto" picks light or dark from your accent and tints the background, like the website |
| Header title, solid or gradient, colors, angle | Same |
| Bubble style, colors, **gradient angle** | Chat button, send button and visitor messages |
| **Bubble icon** and **send icon** | The same 48 icons (and emoji icons) as the dashboard |
| **Size** (small / medium / large) | Text scale 0.85 / 1 / 1.15, and a shorter or taller chat sheet |
| **Glow** and **chat window glow** (color, size) | Same soft glow |
| **Button animation** | All 9: pulse, bounce, wiggle, breathing, glow-pulse, shimmer, ripple, ring-spin, cyber-dots. They switch off when the phone's "reduce motion" setting is on |
| **Position** and **offsets** | When you use `ZackionChatOverlay` (below) |
| Online dot, "Powered by", message side, placeholder, welcome and suggestions, character limit | Same |

When you change a setting in the dashboard, the app picks it up the next time it starts.

**Website-only settings:** z-index, "chat above bubble" and embed type have no meaning inside an app, so the SDK ignores them. The voice call button isn't in the SDK yet.

### Let the dashboard place the button

```dart
// On one screen:
Scaffold(body: ZackionChatOverlay(child: MyHomeBody()));

// On every screen: wrap the app and pass your navigator key.
final navKey = GlobalKey<NavigatorState>();
MaterialApp(
  navigatorKey: navKey,
  builder: (context, child) => ZackionChatOverlay(navigatorKey: navKey, child: child!),
  home: const HomePage(),
);
```

The overlay puts the chat button in the dashboard's corner, at its offsets, inside the safe area, and hides it while the chat is open. If you'd rather place the button yourself, use `ZackionChatButton()`; its look still comes from the dashboard.

## Platform notes

- **Android:** your app needs internet permission. Flutter adds it to debug builds only, so for release builds add `<uses-permission android:name="android.permission.INTERNET"/>` to `android/app/src/main/AndroidManifest.xml`.
- **macOS:** turn on the `com.apple.security.network.client` entitlement.
- **Web:** your site's domain must be in the chatbot's **Allowed domains**, or the list must be empty. On some browsers replies arrive all at once instead of word by word.
- **Microphone:** only needed with `zackion_ai_voice` (see its README).
- **The chatbot key is public.** Anyone can read it from your app, just like the website snippet, and allowed domains don't apply to mobile apps. Don't put private information in your chatbot's knowledge.

## Troubleshooting

| You see | Fix |
|---|---|
| "No chatbot found for key …" | The key was rotated or mistyped. Copy it again from **Chatbots → Embed**. |
| "Could not connect…" | No internet, or (Android release builds) the INTERNET permission is missing. |
| "Unauthorized domain" (web only) | Add your site's domain under the chatbot's **Allowed domains**. |
| No booking form | Booking must be included in your plan, switched on for the chatbot, and have at least one active service. |
| No "Talk to a person" | Hand-off must be included in your plan, with Telegram linked and hand-off switched on in the Hand-off tab. |

## License

MIT
