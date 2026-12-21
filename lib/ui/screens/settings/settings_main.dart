import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '/ui/utils/navigator_path_observer.dart';
import '/ui/utils/screen_size.dart';
import '/utils/global_vars.dart';
import 'settings_about.dart';
import 'settings_appearance.dart';
import 'settings_comments.dart';
import 'settings_developer.dart';
import 'settings_history.dart';
import 'settings_media.dart';
import 'settings_plugins/settings_plugins.dart';
import 'settings_privacy.dart';

typedef SettingsEntry = ({
  String route,
  String title,
  String subtitle,
  IconData icon,
  Widget page
});

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool showPluginsBadge = false;

  // An observer can only be attached to one navigator -> new one for every pane navigator
  var paneObserver =
      NavigatorPathObserver(parent: navigatorPathObserver, anchor: "settings");

  late var selected = pages.first;
  final pages = <SettingsEntry>[
    (
      route: "/settings_plugins_list",
      title: "Plugins",
      subtitle: "Enable/disable plugins, set plugin options",
      icon: Icons.extension,
      page: const PluginsScreen()
    ),
    (
      route: "/settings_appearance",
      title: "Appearance",
      subtitle: "Default theme, enable homepage, play previews",
      icon: Icons.palette,
      page: const AppearanceScreen()
    ),
    (
      route: "/settings_media",
      title: "Media",
      subtitle: "Resolution, seek duration, player behavior",
      icon: Icons.headphones,
      page: const MediaScreen()
    ),
    (
      route: "/settings_comments",
      title: "Comments",
      subtitle: "Filters, show hidden/spam comments",
      icon: Icons.comment,
      page: const CommentsScreen()
    ),
    (
      route: "/settings_history",
      title: "History",
      subtitle: "Watch & Search history",
      icon: Icons.history,
      page: const HistoryScreen()
    ),
    (
      route: "/settings_privacy",
      title: "Privacy",
      subtitle: "Hide app preview, Keyboard incognito mode",
      icon: Icons.lock,
      page: const PrivacyScreen()
    ),
    (
      route: "/settings_about",
      title: "About",
      subtitle: "About application",
      icon: Icons.info,
      page: AboutScreen()
    ),
    (
      route: "/settings_developer",
      title: "Developer options",
      subtitle: "Dev/debug options",
      icon: Icons.data_object,
      page: const DeveloperScreen()
    ),
  ];

  @override
  void initState() {
    super.initState();

    // Enable badge when plugin update check finishes and updates are available
    pluginUpdatesAvailableEvent.stream.listen((value) =>
        context.mounted ? setState(() => showPluginsBadge = value != 0) : null);

    // Show/hide dev options entry when toggled in About
    devOptionsChangedEvent.stream
        .listen((_) => context.mounted ? setState(() {}) : null);
  }

  @override
  Widget build(BuildContext context) {
    // TODO: Keep the open page (scroll position, input, nested routes) when switching between layouts
    if (context.screenSize == ScreenSize.compact) return buildListScaffold();

    // The list has its own app bar, so it lines up with the subpage app bars in the pane
    return Row(children: [
      // Equal split below 840 px, after that the list keeps its width and only the pane grows
      SizedBox(
          width: min(MediaQuery.of(context).size.width / 2, 420),
          child: buildListScaffold()),
      Expanded(
          child: Theme(
              data: Theme.of(context).copyWith(
                  scaffoldBackgroundColor:
                      Theme.of(context).colorScheme.surfaceContainerLow,
                  appBarTheme: AppBarTheme(
                      backgroundColor:
                          Theme.of(context).colorScheme.surfaceContainerLow)),
              // New key per selection -> fresh navigator, no back stack between categories
              child: Navigator(
                  key: ValueKey(selected.route),
                  observers: [paneObserver],
                  onGenerateRoute: (_) => MaterialPageRoute(
                      settings: RouteSettings(name: selected.route),
                      builder: (context) => selected.page))))
    ]);
  }

  Widget buildListScaffold() {
    return Scaffold(
        appBar: AppBar(
          iconTheme:
              IconThemeData(color: Theme.of(context).colorScheme.primary),
          title: Text("Settings",
              style: Theme.of(context).textTheme.headlineLarge),
        ),
        body: SafeArea(child: buildList()));
  }

  Widget buildList() {
    return Padding(
        padding: const EdgeInsets.all(8),
        child: FutureBuilder<bool?>(
            future: sharedStorage.getBool("general_enable_dev_options"),
            builder: (context, snapshot) => ListView(
                children: pages
                    .where((entry) =>
                        entry.route != "/settings_developer" ||
                        snapshot.data == true)
                    .map(buildTile)
                    .toList())));
  }

  Widget buildTile(SettingsEntry entry) {
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        // Own Material, so the tile color is painted inside the scrolled content and follows the overscroll stretch
        child: Material(
            type: MaterialType.transparency,
            child: ListTile(
              title: Text(entry.title),
              subtitle: Text(entry.subtitle),
              leading: Badge(
                  isLabelVisible: entry.route == "/settings_plugins_list" &&
                      showPluginsBadge,
                  smallSize: 12,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Icon(entry.icon)),
              selected:
                  context.screenSize != ScreenSize.compact && selected == entry,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              selectedTileColor:
                  Theme.of(context).colorScheme.secondaryContainer,
              selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
              onTap: () => context.screenSize != ScreenSize.compact
                  ? setState(() {
                      if (entry == selected) return;
                      selected = entry;
                      paneObserver = NavigatorPathObserver(
                          parent: navigatorPathObserver, anchor: "settings");
                    })
                  : Navigator.push(
                      context,
                      MaterialPageRoute(
                          settings: RouteSettings(name: entry.route),
                          builder: (context) => entry.page)),
            )));
  }
}
