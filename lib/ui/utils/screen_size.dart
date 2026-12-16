import 'package:flutter/widgets.dart';

/// The only place that decides which layout class the window falls into.
/// Based on logical px of the window, not the platform or the physical screen.
enum ScreenSize {
  /// Phones (also in landscape)
  compact,

  /// Tablets, foldables and small desktop windows
  medium,

  /// Large tablets and desktop windows
  expanded;

  static ScreenSize of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Shortest side is rotation-independent -> a phone in landscape stays compact
    // Same rule Android uses to tell phones from tablets
    if (size.shortestSide < 600) return compact;
    // Material 3 "large" window class
    if (size.width < 1200) return medium;
    return expanded;
  }
}

/// Usage (rebuilds automatically on resize, call it inside build):
/// ```dart
/// switch (context.screenSize) {
///   ScreenSize.compact => buildCompact(),
///   ScreenSize.medium => buildMedium(),
///   ScreenSize.expanded => buildExpanded(),
/// }
/// ```
extension ScreenSizeContext on BuildContext {
  ScreenSize get screenSize => ScreenSize.of(this);
}
