import 'package:material_ui/material_ui.dart';

import '/utils/global_vars.dart';

// Store the entire navigation path to include it in bug reports
class NavigatorPathObserver extends NavigatorObserver {
  NavigatorPathObserver({this.parent, this.anchor});

  /// Observer of the navigator this one is nested in (e.g. the settings pane)
  final NavigatorPathObserver? parent;

  /// Route name in the parent's stack that this nested navigator belongs to.
  /// Its routes are only part of the path while that route is in the parent's stack
  final String? anchor;
  final List<String> routeStack = [];
  final List<NavigatorPathObserver> children = [];

  String get currentPath {
    // Remove empty strings
    routeStack.removeWhere((element) => element.isEmpty);
    // Forget nested navigators that no longer exist
    children.removeWhere((child) => child.navigator == null);
    final fullStack = [
      for (final name in routeStack) ...[
        name,
        ...children
            .where((child) => child.anchor == name)
            .expand((child) => child.routeStack)
      ]
    ];
    logger.i("NAVPATH current path request: $fullStack");
    return "/${fullStack.join("/")}";
  }

  // Routes can be missing if the stack was reset, remove the most recent match
  void _removeLast(String name) {
    final index = routeStack.lastIndexOf(name);
    if (index != -1) routeStack.removeAt(index);
  }

  @override
  void didPush(Route route, Route? previousRoute) {
    logger.i("NAVPATH pushed route: ${route.settings.name}");
    if (parent?.children.contains(this) == false) parent!.children.add(this);
    // A nested navigator always starts empty. Drop entries left by a disposed one
    if (parent != null && previousRoute == null) routeStack.clear();
    routeStack.add(route.settings.name?.isNotEmpty == true
        ? route.settings.name!.replaceAll("/", "")
        : "unknown");
  }

  @override
  void didPop(Route route, Route? previousRoute) {
    logger.i("NAVPATH popped route: ${route.settings.name}");
    _removeLast(route.settings.name?.isNotEmpty == true
        ? route.settings.name!.replaceAll("/", "")
        : "unknown");
  }

  @override
  void didRemove(Route route, Route? previousRoute) {
    logger.i("NAVPATH removed route: ${route.settings.name}");
    _removeLast(route.settings.name?.isNotEmpty == true
        ? route.settings.name!.replaceAll("/", "")
        : "unknown");
  }

  @override
  void didReplace({Route? newRoute, Route? oldRoute}) {
    logger.i(
        "NAVPATH replaced route: ${oldRoute?.settings.name} with ${newRoute?.settings.name}");
    _removeLast(oldRoute?.settings.name?.isNotEmpty == true
        ? oldRoute!.settings.name!.replaceAll("/", "")
        : "unknown");
    routeStack.add(newRoute?.settings.name?.isNotEmpty == true
        ? newRoute!.settings.name!.replaceAll("/", "")
        : "unknown");
  }
}
