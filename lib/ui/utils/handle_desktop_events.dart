import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '/utils/global_vars.dart';

/// Actions triggered by desktop keyboard shortcuts
enum DesktopShortcut { refresh, search }

/// Actions triggered by desktop keyboard shortcuts while a video player exists
enum PlayerShortcut { playPause, seekBack, seekForward, fullscreen }

/// Returns true if the event was handled
bool handleDesktopEvents(
    KeyEvent event, GlobalKey<NavigatorState> navigatorKey) {
  if (event is! KeyDownEvent) return false;

  switch (event.logicalKey) {
    case LogicalKeyboardKey.escape:
      navigatorKey.currentState?.maybePop();
      return true;

    // Ctrl + R
    case LogicalKeyboardKey.keyR
        when HardwareKeyboard.instance.isControlPressed:
      desktopShortcutEvent.add(DesktopShortcut.refresh);
      return true;

    // Ctrl + F
    case LogicalKeyboardKey.keyF
        when HardwareKeyboard.instance.isControlPressed:
      desktopShortcutEvent.add(DesktopShortcut.search);
      return true;

    case LogicalKeyboardKey.space:
    case LogicalKeyboardKey.arrowLeft:
    case LogicalKeyboardKey.arrowRight:
    case LogicalKeyboardKey.keyF:
      // Only claim the keys while a player exists and nothing is being typed
      if (!playerShortcutEvent.hasListener ||
          FocusManager.instance.primaryFocus?.context
                  ?.findAncestorWidgetOfExactType<EditableText>() !=
              null) {
        return false;
      }
      playerShortcutEvent.add(switch (event.logicalKey) {
        LogicalKeyboardKey.space => PlayerShortcut.playPause,
        LogicalKeyboardKey.arrowLeft => PlayerShortcut.seekBack,
        LogicalKeyboardKey.arrowRight => PlayerShortcut.seekForward,
        _ => PlayerShortcut.fullscreen
      });
      return true;

    default:
      return false;
  }
}
