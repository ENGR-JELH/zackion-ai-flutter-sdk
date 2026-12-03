import 'package:flutter/widgets.dart';

/// Tracks the top route so the global chat button can hide on chosen screens.
/// Add it with `navigatorObservers: [ZackionAI.navigatorObserver]` (or
/// `GoRouter(observers: [...])`).
class ZackionRouteObserver extends NavigatorObserver {
  /// Creates the observer. Use the shared `ZackionAI.navigatorObserver`.
  ZackionRouteObserver();

  /// The route on top of the app's navigator (null until the first push).
  final ValueNotifier<Route<dynamic>?> current = ValueNotifier(null);

  void _set(Route<dynamic>? r) {
    // Popups (dialogs, sheets, menus) don't count as a new screen.
    if (r is PopupRoute) return;
    current.value = r;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PopupRoute) current.value = previousRoute;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (identical(current.value, route)) current.value = previousRoute;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _set(newRoute);
}

/// Screens wrapped in [ZackionChatHidden], by their route.
final zackionHiddenRoutes =
    ValueNotifier<Set<Route<dynamic>>>(<Route<dynamic>>{});

/// Hides the global chat button (`ZackionAI.builder` / `ZackionChatOverlay`)
/// while this screen is the one on top, for example a login, checkout or
/// video screen.
///
/// ```dart
/// return ZackionChatHidden(child: Scaffold(...));
/// ```
class ZackionChatHidden extends StatefulWidget {
  /// Wraps a screen.
  const ZackionChatHidden({super.key, required this.child});

  /// The screen.
  final Widget child;

  @override
  State<ZackionChatHidden> createState() => _ZackionChatHiddenState();
}

class _ZackionChatHiddenState extends State<ZackionChatHidden> {
  Route<dynamic>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = ModalRoute.of(context);
    if (r == _route) return;
    _remove();
    _route = r;
    if (r != null) {
      // After the frame: the overlay may be rebuilding right now.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _route == r) {
          zackionHiddenRoutes.value = {...zackionHiddenRoutes.value, r};
        }
      });
    }
  }

  void _remove() {
    final r = _route;
    if (r != null && zackionHiddenRoutes.value.contains(r)) {
      zackionHiddenRoutes.value = {...zackionHiddenRoutes.value}..remove(r);
    }
  }

  @override
  void dispose() {
    _remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
