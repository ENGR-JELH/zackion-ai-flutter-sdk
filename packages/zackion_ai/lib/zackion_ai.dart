/// Zackion AI chat for Flutter.
///
/// Set your chatbot key once in `main()`:
///
/// ```dart
/// void main() {
///   ZackionAI.init(chatbotKey: 'YOUR_CHATBOT_KEY');
///   runApp(const MyApp());
/// }
///
/// // Any screen:
/// Scaffold(floatingActionButton: const ZackionChatButton());
/// ```
///
/// Or open it from anywhere with `ZackionChat.open(context)`, embed it with
/// `ZackionChat.view()`, or build your own UI on `ZackionChatController`.
library;

export 'src/client.dart'
    show
        ZackionClient,
        ZackionException,
        zackionClientId,
        zackionDefaultBaseUrl;
export 'src/config.dart' show ZackionChatConfig;
export 'src/controller.dart' show ZackionChatController, ZackionChatStatus;
export 'src/models.dart';
export 'src/voice_hook.dart' show ZackionVoiceCalls;
export 'src/ui/booking_card.dart' show ZackionBookingCard;
export 'src/ui/chat_button.dart'
    show
        ZackionChatButton,
        ZackionChatButtonBuilder,
        ZackionChatLauncher,
        ZackionChatOverlay;
export 'src/ui/placement.dart' show ZackionChatHidden, ZackionRouteObserver;
export 'src/ui/chat_view.dart' show ZackionChatView;
export 'src/ui/message_text.dart' show ZackionLinkTap, ZackionMessageText;
export 'src/ui/theme.dart' show ZackionChatColors;
export 'src/ui/zackion_icon.dart' show ZackionIcon;
export 'src/ui/zackion_chat.dart' show ZackionAI, ZackionChat;
