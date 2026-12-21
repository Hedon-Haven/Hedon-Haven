import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:fvp/fvp.dart' as fvp;
import 'package:material_ui/material_ui.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:rhttp/rhttp.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:widgets_easier_privacy_guard/widgets_easier_privacy_guard.dart';

import '/services/analytics_manager.dart';
import '/services/bug_report_manager.dart';
import '/services/database_manager.dart';
import '/services/external_link_manager.dart';
import '/services/icon_manager.dart';
import '/services/plugin_manager.dart';
import '/services/shared_prefs_manager.dart';
import '/services/update_manager.dart';
import '/ui/screens/bug_report/bug_report.dart';
import '/ui/screens/fake_apps/fake_reminders.dart';
import '/ui/screens/fake_apps/fake_settings.dart';
import '/ui/screens/home.dart';
import '/ui/screens/library.dart';
import '/ui/screens/onboarding/onboarding_welcome.dart';
import '/ui/screens/settings/settings_main.dart';
import '/ui/utils/handle_desktop_events.dart';
import '/ui/utils/screen_size.dart';
import '/ui/utils/toast_notification.dart';
import '/ui/utils/update_dialog.dart';
import '/ui/widgets/alert_dialog.dart';
import '/utils/global_vars.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Rhttp.init();
  fvp.registerWith(
    options: {
      // fix audio cracking when seeking on Android
      if (Platform.isAndroid) "player": {"audio.renderer": "AudioTrack"}
    },
  );
  await initGlobalVars();
  logger.i("Initializing app v${packageInfo.version}");
  await setDefaultSettings();
  sendUsagePing();
  await initDb();
  await PluginManager.init();
  // Icons are not critical to startup -> don't await
  downloadPluginIcons();
  await processArgs();
  if (!kDebugMode) setupErrorHandling();
  logger.i("Starting flutter app process");
  runApp(const ViewerApp());
}

Future<void> processArgs() async {
  logger.i("Processing args");

  const skipOnboarding =
      bool.fromEnvironment("SKIP_ONBOARDING", defaultValue: false);
  if (skipOnboarding) {
    logger.w("Skipping onboarding");
    await sharedStorage.setBool("general_onboarding_completed", true);
  }
  const resetSettings =
      bool.fromEnvironment("RESET_SETTINGS", defaultValue: false);
  if (resetSettings) {
    logger.w("Resetting settings");
    setDefaultSettings(true);
  }

  logger.i("Finished processing args");
}

/// Set up backup error handling to avoid the flutter red screen of death
void setupErrorHandling() {
  bool bugReportOpen = false;

  // Push BugReportScreen, guarded against opening more than once at a time
  void openBugReportScreen(Object error, String stack) {
    final context = ViewerApp.navigatorKey.currentContext;
    if (context != null && !bugReportOpen) {
      bugReportOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.push(
          context,
          MaterialPageRoute(
            settings: const RouteSettings(name: "/bug-report-emergency"),
            builder: (context) => BugReportScreen(
              unexpectedError: true,
              bugReportsList: [
                BugReport(
                    navigatorPath: navigatorPathObserver.currentPath,
                    error: error,
                    stackTrace: stack)
              ],
              submissionType: SubmissionType.userApproved,
            ),
          ),
        ).then((_) => bugReportOpen = false);
      });
    }
  }

  // Replace the default red error screen with a minimal placeholder,
  // since ErrorWidget.builder has no BuildContext to navigate with
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return const Center(child: Text("Broken Widget"));
  };

  // Catch errors thrown by the framework (build/layout/paint)
  FlutterError.onError = (FlutterErrorDetails details) {
    logger.f("FlutterError: ${details.exceptionAsString()}");
    FlutterError.presentError(details);
    // Skip non-fatal render/layout warnings (e.g. overflow) — don't crash-report these
    if (details.library == "rendering library") return;
    openBugReportScreen(details.exception, details.stack.toString());
  };

  // Catch async errors not caught by FlutterError (e.g. inside Futures)
  PlatformDispatcher.instance.onError = (error, stack) {
    logger.f("Uncaught error: $error\n$stack");
    openBugReportScreen(error, stack.toString());
    return true;
  };
}

class ViewerApp extends StatefulWidget {
  const ViewerApp({super.key});

  // Static so it's reachable from main() before any state exists
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  @override
  ViewerAppState createState() => ViewerAppState();

  static ViewerAppState? of(BuildContext context) =>
      context.findAncestorStateOfType<ViewerAppState>();
}

class ViewerAppState extends State<ViewerApp> {
  // This is required to show the update dialog in the correct context
  final GlobalKey<NavigatorState> materialAppKey = ViewerApp.navigatorKey;

  late final KeyEventCallback escapeHandler;

  /// Whether the app should stop showing a fake screen
  bool concealApp = true;
  bool updateAvailable = false;
  bool showSettingsBadge = false;
  UpdateManager updateManager = UpdateManager();

  Future<bool> onboardingCompleted = sharedStorage
      .getBool("general_onboarding_completed")
      .then((value) => value ?? false);
  Future<String> appearanceType = sharedStorage
      .getString("appearance_launcher_appearance")
      .then((value) => value ?? "Hedon Haven");
  Future<ThemeMode> themeMode = getThemeMode();

  /// Tracks the hash of the currently hovered drop
  bool hoveringWithLink = false;
  int _selectedIndex = 0;
  static List<Widget> screenList = <Widget>[
    const HomeScreen(),
    //const SubscriptionsScreen(),
    const LibraryScreen(),
    const SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();

    initGlobalSetState(setStateMain);

    // Preview is hidden by default until the stored setting is loaded
    sharedStorage
        .getBool("privacy_hide_app_preview")
        .then((value) => hidePreview.value = value!);

    // Add global key handling for desktop
    HardwareKeyboard.instance.addHandler(
        escapeHandler = (event) => handleDesktopEvents(event, materialAppKey));

    // Enable badge when plugin update check finishes and updates are available
    pluginUpdatesAvailableEvent.stream
        .listen((value) => setState(() => showSettingsBadge = value != 0));

    if (Platform.isAndroid || Platform.isIOS) {
      // Listen to URL sharing coming from outside the app while app is in memory.
      ReceiveSharingIntent.instance
          .getMediaStream()
          .listen((value) => handleSharedLink(value), onError: (e) {
        logger.e("Failed to process shared item: $e");
        showToastViaOverlay("Failed to process shared item: $e",
            materialAppKey.currentState!.overlay!, 5);
      });

      // Get the media sharing coming from outside the app while the app is closed.
      ReceiveSharingIntent.instance
          .getInitialMedia()
          .then((value) => handleSharedLink(value), onError: (e) {
        logger.e("Failed to process shared item: $e");
        showToastViaOverlay("Failed to process shared item: $e",
            materialAppKey.currentState!.overlay!, 5);
      });
    }

    performUpdate();

    // Show update warning on OS that don't have update support yet
    if (!Platform.isAndroid) {
      // Wait for the context to be available
      Timer.periodic(const Duration(milliseconds: 100), (timer) {
        if (materialAppKey.currentContext != null) {
          timer.cancel();
          showDialog(
              context: materialAppKey.currentContext!,
              builder: (BuildContext context) => ThemedDialog(
                  title: "Updates unsupported!",
                  primaryText: "Close",
                  onPrimary: () => Navigator.pop(context),
                  secondaryText: "Open https://hedon-haven.top/download.html",
                  onSecondary: () => launchUrl(
                      Uri.parse("https://hedon-haven.top/download.html")),
                  content: Text(
                      "Updates are not yet supported on this OS "
                      "(${Platform.operatingSystem}). Please check the official "
                      "downloads page for updates.",
                      style: Theme.of(context).textTheme.bodyLarge,
                      textAlign: TextAlign.center)));
        }
      });
    }

    // sync initial tab with navigator observer
    navigatorPathObserver.routeStack
      ..clear()
      ..add(["home", "library", "settings"][_selectedIndex]);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(escapeHandler);
    super.dispose();
  }

  Future<void> performUpdate() async {
    try {
      // Start getting update first, then wait for context to be available
      updateAvailable = await updateManager.updateAvailable();
      if (updateAvailable) {
        // Wait for the context to be available
        Timer.periodic(const Duration(milliseconds: 100), (timer) {
          if (materialAppKey.currentContext != null) {
            timer.cancel();
            showUpdateDialog(updateManager, materialAppKey.currentContext!);
          }
        });
      }
    } catch (e, stacktrace) {
      logger.e("Error checking for app update (waiting for context + 1 second "
          "before displaying to user): $e\n$stacktrace");
      // Wait for the context to be available
      Timer.periodic(const Duration(milliseconds: 100), (timer) async {
        if (materialAppKey.currentState?.overlay != null) {
          timer.cancel();
          // wait a bit more to make sure the message appears
          await Future.delayed(const Duration(seconds: 1));
          showToastViaOverlay("Error checking for app update: $e",
              materialAppKey.currentState!.overlay!, 5);
        }
      });
    }
  }

  void parentStopConcealing() {
    setState(() => concealApp = false);
  }

  void setStateMain() {
    logger.w("Global setState called");

    // reload ui vars to force a true reload
    onboardingCompleted = sharedStorage
        .getBool("general_onboarding_completed")
        .then((value) => value ?? false);
    appearanceType = sharedStorage
        .getString("appearance_launcher_appearance")
        .then((value) => value ?? "Hedon Haven");
    themeMode = getThemeMode();

    // Set current screen to home
    _selectedIndex = 0;

    // Clear navigation stack
    materialAppKey.currentState?.popUntil((route) => route.isFirst);

    setState(() {});
  }

  Future<void> handleDroppedLink(DropDoneDetails details) async {
    // Only accept http and https links, wherever the uri came from
    void openIfValid(Uri? uri) {
      if (uri != null && (uri.scheme == "https" || uri.scheme == "http")) {
        logger.i("Received dropped link: $uri");
        try {
          handleExternalLink(uri, materialAppKey.currentState!.context);
        } catch (e, st) {
          logger.e("Error handling dropped link: $e\n$st");
          showToastViaOverlay("Error handling dropped link: $e",
              materialAppKey.currentState!.overlay!, 5);
        }
      } else {
        logger.w("Dropped non-http/https link");
        showToastViaOverlay("Dropped non-http/https link",
            materialAppKey.currentState!.overlay!, 5);
      }
    }

    // Dropped links are delivered as the path of a file item
    openIfValid(Uri.tryParse(details.files.firstOrNull?.path ?? ""));
  }

  Future<void> handleSharedLink(
      List<SharedMediaFile> sharedMediaFileList) async {
    for (var item in sharedMediaFileList) {
      try {
        Uri parsedUri = Uri.parse(item.path);
        if (parsedUri.scheme == "http" || parsedUri.scheme == "https") {
          logger.i("Received shared link: ${parsedUri.toString()}");
          try {
            await handleExternalLink(
                parsedUri, materialAppKey.currentState!.context);
          } catch (e, st) {
            logger.e("Failed to handle shared link: $e\n$st");
            showToastViaOverlay("Failed to handle shared link: $e",
                materialAppKey.currentState!.overlay!, 5);
          }
        }
      } catch (e, st) {
        logger.e("Failed to parse shared link into Uri: $e\n$st");
        showToastViaOverlay("Failed to parse shared link into Uri: $e",
            materialAppKey.currentState!.overlay!, 5);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
        builder: (ColorScheme? lightColorScheme, ColorScheme? darkColorScheme) {
      return FutureBuilder<ThemeMode?>(
          future: themeMode,
          builder: (context, snapshot) {
            final isMobilePlatform = Platform.isAndroid || Platform.isIOS;
            return MaterialApp(
                title: "Hedon Haven",
                theme: ThemeData(
                  // Disable ripple effect on non-mobile OS
                  splashFactory: isMobilePlatform
                      ? InkRipple.splashFactory
                      : NoSplash.splashFactory,
                  // Try to use system colors first and fallback to Green
                  colorScheme: lightColorScheme ??
                      ColorScheme.fromSwatch(primarySwatch: Colors.green),
                ),
                darkTheme: ThemeData(
                  // Disable ripple effect on non-mobile OS
                  splashFactory: isMobilePlatform
                      ? InkRipple.splashFactory
                      : NoSplash.splashFactory,
                  colorScheme: darkColorScheme ??
                      ColorScheme.fromSwatch(
                          primarySwatch: Colors.green,
                          brightness: Brightness.dark),
                ),
                themeMode: snapshot.data ?? ThemeMode.system,
                navigatorKey: materialAppKey,
                navigatorObservers: [navigatorPathObserver],
                /*
                /// Overlay a debug button over the entire app
                builder: (context, child) {
                  return Stack(children: [
                    child!,
                    Positioned(
                      bottom: 20,
                      right: 20,
                      child: FloatingActionButton(
                        mini: true,
                        onPressed: () {
                          // Debug action here
                          throw Exception("Test error from debug button");
                        },
                        child: const Icon(Icons.bug_report),
                      ),
                    ),
                  ]);
                },
                */
                builder: (context, child) => ValueListenableBuilder<bool>(
                    valueListenable: hidePreview,
                    builder: (context, hide, _) => PrivacyGuard(
                        enabled: hide,
                        // FLAG_SECURE hides the recents preview on every Android version
                        preventScreenshot: Platform.isAndroid,
                        overlayBuilder: (_) =>
                            const ColoredBox(color: Colors.black),
                        child: child!)),
                home: DropTarget(
                  onDragEntered: (details) =>
                      setState(() => hoveringWithLink = true),
                  onDragExited: (details) =>
                      setState(() => hoveringWithLink = false),
                  onDragDone: (details) {
                    setState(() => hoveringWithLink = false);
                    handleDroppedLink(details);
                  },
                  child: FutureBuilder<bool?>(
                      future: onboardingCompleted,
                      builder: (context, snapshotParent) {
                        // Don't show anything until the future is done
                        if (snapshotParent.connectionState ==
                            ConnectionState.waiting) {
                          return const SizedBox();
                        }
                        return !snapshotParent.data!
                            ? WelcomeScreen()
                            : FutureBuilder<String?>(
                                future: appearanceType,
                                builder: (context, snapshot) {
                                  // Don't show anything until the future is done
                                  if (snapshot.connectionState ==
                                      ConnectionState.waiting) {
                                    return const SizedBox();
                                  }
                                  if (!concealApp) {
                                    logger.i(
                                        "App concealing was disabled, loading default app");
                                    return buildRealApp();
                                  }
                                  switch (snapshot.data!) {
                                    case "GSM Settings":
                                      return FakeSettingsScreen(
                                          parentStopConcealing:
                                              parentStopConcealing);
                                    case "Reminders":
                                      return FakeRemindersScreen(
                                          parentStopConcealing:
                                              parentStopConcealing);
                                    default:
                                      return buildRealApp();
                                  }
                                });
                      }),
                ));
          });
    });
  }

  Widget buildRealApp() {
    // This State's context is above MaterialApp and has no MediaQuery
    return Builder(builder: (context) {
      final size = context.screenSize;
      final destinations = <({IconData icon, IconData selected, String label})>[
        (icon: Icons.home_outlined, selected: Icons.home, label: "Home"),
        // (
        //   icon: Icons.subscriptions_outlined,
        //   selected: Icons.subscriptions,
        //   label: "Subscriptions"
        // ),
        (
          icon: Icons.video_library_outlined,
          selected: Icons.video_library,
          label: "Library"
        ),
        (
          icon: Icons.settings_outlined,
          selected: Icons.settings,
          label: "Settings"
        ),
      ];
      final icons = [
        for (final (i, d) in destinations.indexed)
          Badge(
              isLabelVisible: d.label == "Settings" && showSettingsBadge,
              smallSize: 10,
              alignment: AlignmentDirectional.centerEnd,
              child: Icon(i == _selectedIndex ? d.selected : d.icon))
      ];
      void onSelected(int index) => setState(() {
            _selectedIndex = index;
            // Update navigator path observer root
            navigatorPathObserver.routeStack
              ..clear()
              ..add(["home", "library", "settings"][index]);
          });
      final body = ClipRect(
        child: Stack(children: [
          ...screenList.asMap().entries.map((entry) {
            final selected = entry.key == _selectedIndex;
            // Hidden screens stay alive (keep their state), but must not react
            // to taps, focus or screen readers, or keep animating.
            // TickerMode must be below AnimatedOpacity, or it would freeze the fade
            return IgnorePointer(
              ignoring: !selected,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                opacity: selected ? 1 : 0,
                child: ExcludeFocus(
                  excluding: !selected,
                  child: ExcludeSemantics(
                    excluding: !selected,
                    child: TickerMode(enabled: selected, child: entry.value),
                  ),
                ),
              ),
            );
          }),
          if (hoveringWithLink) ...[
            Positioned.fill(
              // Fixes wrong colorScheme being used (wrong context)
              child: Builder(
                  builder: (context) => Container(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      child: Padding(
                          padding: EdgeInsets.all(100),
                          child: Container(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  spacing: 50,
                                  children: [
                                    Text("Drop to open",
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineLarge!
                                            .copyWith(
                                                fontWeight: FontWeight.bold,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurface)),
                                    Icon(Icons.open_in_browser, size: 70)
                                  ]))))),
            ),
          ]
        ]),
      );

      if (size == ScreenSize.compact) {
        return Scaffold(
            bottomNavigationBar: NavigationBar(
                destinations: [
                  for (final (i, d) in destinations.indexed)
                    NavigationDestination(icon: icons[i], label: d.label)
                ],
                selectedIndex: _selectedIndex,
                onDestinationSelected: onSelected),
            body: body);
      }

      return Scaffold(
          body: Row(children: [
        size == ScreenSize.large
            ? SizedBox(
                width: 280,
                child: Material(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: SafeArea(
                        child: ListView(
                            padding: const EdgeInsets.all(12),
                            children: [
                          for (final (i, d) in destinations.indexed)
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 3),
                                child: ListTile(
                                    leading: icons[i],
                                    title: Text(d.label),
                                    selected: i == _selectedIndex,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                    selectedTileColor: Theme.of(context)
                                        .colorScheme
                                        .secondaryContainer,
                                    selectedColor: Theme.of(context)
                                        .colorScheme
                                        .onSecondaryContainer,
                                    onTap: () => onSelected(i)))
                        ]))))
            :
            // The color is outside SafeArea, so it also fills the insets
            Material(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: SafeArea(
                    child: NavigationRail(
                        backgroundColor: Colors.transparent,
                        indicatorShape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        // Centered is easier to reach when holding a foldable/tablet
                        groupAlignment: 0,
                        labelType: NavigationRailLabelType.all,
                        destinations: [
                          for (final (i, d) in destinations.indexed)
                            NavigationRailDestination(
                                icon: icons[i], label: Text(d.label))
                        ],
                        selectedIndex: _selectedIndex,
                        onDestinationSelected: onSelected))),
        Expanded(child: body),
      ]));
    });
  }
}
