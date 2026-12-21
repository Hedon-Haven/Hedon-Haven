import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:logger/logger.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '/services/http_manager.dart';
import '/ui/utils/handle_desktop_events.dart'
    show DesktopShortcut, PlayerShortcut;
import '/ui/utils/navigator_path_observer.dart';
import 'custom_logger.dart';

// Re-export so that screens importing global_vars can use the enum directly
export '/ui/utils/handle_desktop_events.dart' show DesktopShortcut;

// Make these late-initialized to allow mocking them in tests
late SharedPreferencesAsync sharedStorage;
late Logger logger;
late PackageInfo packageInfo;

late http.Client client;
// Generic user agent + hint headers from a Windows Chrome Browser
Map<String, String> defaultHttpHeaders = {
  "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
      "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Safari/537.36",
  // Only request image formats Flutter can decode
  "accept": 'text/html,application/xhtml+xml,application/xml;q=0.9,'
      'image/webp,image/apng,*/*;q=0.8,application/signed-exchange;v=b3;q=0.7',
  "accept-language": 'en-US,en;q=0.9',
  "priority": 'u=0, i',
  "sec-ch-ua":
      '"Google Chrome";v="149", "Chromium";v="149", "Not)A;Brand";v="24"',
  "sec-ch-ua-mobile": '?0',
  "sec-ch-ua-platform": '"Windows"',
  "sec-fetch-dest": 'document',
  "sec-fetch-mode": 'navigate',
  "sec-fetch-site": 'none',
  "sec-fetch-user": '?1',
  "upgrade-insecure-requests": '1'
};

late StreamController<void> reloadVideoListEvent;
late StreamController<int> pluginUpdatesAvailableEvent;
late StreamController<void> devOptionsChangedEvent;

/// Fired by the global desktop key handler in handle_desktop_events.dart
late StreamController<DesktopShortcut> desktopShortcutEvent;

/// Fired by the same handler for player keys. Has a listener only while a player exists
late StreamController<PlayerShortcut> playerShortcutEvent;

/// Global visual app reload. MUST be set from initGlobalSetState, NOT from the main initGlobalVars()
late void Function() globalSetState;

/// This stores the global setting of whether the app preview should be hidden
final ValueNotifier<bool> hidePreview = ValueNotifier(true);

// Make this bool a global var, -> user only sees the warning once per session
bool thirdPartyPluginWarningShown = false;

late NavigatorPathObserver navigatorPathObserver;

// Each initialization is a separate function to allow mocking only some parts
// of the app
Future<void> initGlobalVars() async {
  await initSharedStorage();
  await initLogger();
  await initPackageInfo();
  await initHttpClient();
  await initEvents();
  await initNavigatorPathObserver();
}

// This function is not called by the main initGlobalVars as it has to be set
// from the UI part of main, not the startup part
Future<void> initGlobalSetState(void Function() function) async {
  globalSetState = function;
}

Future<void> initSharedStorage() async {
  sharedStorage = SharedPreferencesAsync();
}

Future<void> initLogger() async {
  logger = Logger(
    printer: BetterSimplePrinter(),
    filter: VariableFilter(),
  );
}

Future<void> initPackageInfo() async {
  packageInfo = await PackageInfo.fromPlatform();
}

Future<void> initHttpClient() async {
  logger.i("Initializing http client");
  String? proxy = await sharedStorage.getString("privacy_proxy_address");
  logger.i("Using proxy: ${proxy?.isEmpty ?? true ? "None" : proxy}");
  client = await getHttpClient(proxy);
  overrideDartIoHttpClient(proxy);
}

Future<void> initEvents() async {
  logger.i("Initializing stream controllers");
  desktopShortcutEvent = StreamController<DesktopShortcut>.broadcast();
  playerShortcutEvent = StreamController<PlayerShortcut>.broadcast();
  reloadVideoListEvent = StreamController<void>.broadcast();
  pluginUpdatesAvailableEvent = StreamController<int>.broadcast();
  devOptionsChangedEvent = StreamController<void>.broadcast();
}

Future<void> initNavigatorPathObserver() async {
  navigatorPathObserver = NavigatorPathObserver();
}
