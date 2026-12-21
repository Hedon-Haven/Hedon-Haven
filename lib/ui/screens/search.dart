import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '/services/database_manager.dart';
import '/services/loading_handler.dart';
import '/services/plugin_manager.dart';
import '/ui/screens/filters/filters.dart';
import '/ui/screens/results.dart';
import '/ui/screens/settings/settings_plugins/settings_plugins.dart';
import '/ui/utils/screen_size.dart';
import '/utils/global_vars.dart';
import '/utils/universal_formats.dart';

class SearchScreen extends StatefulWidget {
  UniversalSearchRequest previousSearch;

  /// Hide when opened from a screen that already has its own filter button
  final bool showFilterButton;

  SearchScreen(
      {super.key, required this.previousSearch, this.showFilterButton = true});

  /// Shows the search screen as an overlay instead of new page
  static Future<void> showOverlay(
      BuildContext context, UniversalSearchRequest previousSearch,
      {bool alignLeft = false, bool showFilterButton = true}) {
    final page = context.findRenderObject() as RenderBox;
    final pageRect = page.localToGlobal(Offset.zero) & page.size;
    return showGeneralDialog(
        context: context,
        barrierDismissible: true,
        barrierLabel: "Close search",
        barrierColor: Colors.transparent,
        routeSettings: RouteSettings(name: "/search_screen"),
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, animation, _) {
          final panelWidth = pageRect.width.clamp(0, 700).toDouble();
          final barHeight = kToolbarHeight + MediaQuery.paddingOf(context).top;
          final fullHeight = pageRect.height * 0.7;
          final curved =
              CurvedAnimation(parent: animation, curve: Curves.easeInOut);
          return Stack(children: [
            // Grows down from the app bar, like on compact
            AnimatedBuilder(
                animation: curved,
                child: Material(
                    elevation: 3,
                    clipBehavior: Clip.antiAlias,
                    shape: const RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.vertical(bottom: Radius.circular(28))),
                    child: SearchScreen(
                        previousSearch: previousSearch,
                        showFilterButton: showFilterButton)),
                builder: (_, child) => Positioned(
                    // 15: left padding of the search bar on the results screen
                    left: alignLeft
                        ? pageRect.left + 15
                        : pageRect.right - panelWidth,
                    top: pageRect.top,
                    width: panelWidth,
                    height: barHeight + curved.value * (fullHeight - barHeight),
                    // Not clipped when done, so the shadow stays
                    child: ClipRect(
                        clipBehavior:
                            curved.value >= 1 ? Clip.none : Clip.hardEdge,
                        child: OverflowBox(
                            alignment: Alignment.topCenter,
                            maxHeight: fullHeight,
                            child: child)))),
          ]);
        });
  }

  /// Shows the search screen as a new page, expanding from the app bar
  static Future<void> showFullscreen(
      BuildContext context, UniversalSearchRequest previousSearch,
      {bool showFilterButton = true}) {
    return Navigator.push(
      context,
      PageRouteBuilder(
        settings: RouteSettings(name: "/search_screen"),
        pageBuilder: (context, animation, _) => SearchScreen(
            previousSearch: previousSearch, showFilterButton: showFilterButton),
        transitionsBuilder: (context, animation, _, child) {
          final curved =
              CurvedAnimation(parent: animation, curve: Curves.easeInOut);
          final topOffset = kToolbarHeight + MediaQuery.of(context).padding.top;
          final screenHeight = MediaQuery.of(context).size.height;

          return AnimatedBuilder(
            animation: curved,
            child: child,
            builder: (_, child) => Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: topOffset + curved.value * (screenHeight - topOffset),
                  child: ClipRect(
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        // AppBar region fades in, body stays fully opaque
                        colors: [
                          Colors.black.withValues(alpha: curved.value),
                          Colors.black
                        ],
                        stops: [
                          topOffset / rect.height,
                          topOffset / rect.height
                        ],
                      ).createShader(rect),
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        maxHeight: screenHeight,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  LoadingHandler searchHandler =
      LoadingHandler(navPath: navigatorPathObserver.currentPath);
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool keyboardIncognitoMode = false;
  bool searchHistoryEnabled = false;
  bool noSearchProvidersEnabled = false;
  List<UniversalSearchRequest>? searchSuggestions = [];
  List<UniversalSearchRequest> historySuggestions = [];

  @override
  void initState() {
    super.initState();
    // apply old filter settings
    _controller.text = widget.previousSearch.searchString;

    // Set search suggestions to search history and update to show them
    getSearchHistory()
        .then((value) => setState(() => historySuggestions = value));

    // Check if search history is disabled
    sharedStorage.getBool("history_search").then((value) {
      logger.d("Search history enabled: $value");
      setState(() => searchHistoryEnabled = value!);
    });

    // Set keyboard settings
    sharedStorage.getBool("privacy_keyboard_incognito_mode").then((value) {
      setState(() => keyboardIncognitoMode = value!);
    });

    // Check if there are search suggestion providers
    PluginManager.getProviders(ProviderType.searchSuggestions).then((value) {
      if (value.isEmpty) {
        setState(() => noSearchProvidersEnabled = true);
        logger.w("No search suggestion providers enabled");
      }
    });

    // Request focus
    // The future is to avoid calling this before the widget is done initializing
    Future.delayed(Duration.zero, () {
      FocusScope.of(context).requestFocus(_focusNode);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void startSearchQuery(UniversalSearchRequest query) async {
    widget.previousSearch = query;
    Navigator.of(context)
        .push(PageRouteBuilder(
            settings: RouteSettings(name: "/search_results"),
            pageBuilder: (_, __, ___) => ResultsScreen(
                  videoResults:
                      searchHandler.getSearchResults(widget.previousSearch),
                  searchRequest: widget.previousSearch,
                  loadingHandler: searchHandler,
                ),
            transitionsBuilder: (_, animation, __, child) => SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(1.0, 0.0),
                  end: Offset.zero,
                ).animate(CurvedAnimation(
                    parent: animation, curve: Curves.easeInOut)),
                child: child)))
        .then((value) {
      _focusNode.requestFocus();
    }); // Bring up keyboard on return from results screen
  }

  @override
  Widget build(BuildContext context) {
    List<UniversalSearchRequest>? displayedSuggestions =
        searchSuggestions?.isNotEmpty ?? true
            ? searchSuggestions
            : historySuggestions;
    logger.d("Search suggestions not empty?: ${searchSuggestions?.isNotEmpty}");
    return Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: context.screenSize == ScreenSize.compact ? 15 : 0,
          title: Row(children: [
            Expanded(
                // Same structure as the search bar on the results screen
                child: Material(
                    borderRadius: BorderRadius.circular(25),
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Row(children: [
                      IconButton(
                          icon: const Icon(Icons.arrow_back),
                          onPressed: () => Navigator.pop(context)),
                      Expanded(
                          child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        // this only works on android
                        enableSuggestions: !keyboardIncognitoMode,
                        // on ios private mode is tied to autocorrect
                        autocorrect: !keyboardIncognitoMode && Platform.isIOS,
                        onChanged: (query) async {
                          searchSuggestions =
                              await searchHandler.getSearchSuggestions(query);
                          widget.previousSearch = widget.previousSearch
                              .copyWith(searchString: query);
                          setState(() {});
                        },
                        onSubmitted: (query) async {
                          widget.previousSearch = widget.previousSearch
                              .copyWith(searchString: query);
                          startSearchQuery(widget.previousSearch);
                        },
                        decoration: const InputDecoration(
                            hintText: 'Search...',
                            border: InputBorder.none,
                            isCollapsed: true),
                      )),
                      IconButton(
                        color: Theme.of(context).colorScheme.primary,
                        onPressed: () {
                          _controller.clear();
                        },
                        icon: const Icon(Icons.clear),
                      ),
                      if (widget.showFilterButton)
                        IconButton(
                          color: Theme.of(context).colorScheme.primary,
                          onPressed: () {
                            Navigator.of(context)
                                .push(MaterialPageRoute(
                                    settings:
                                        RouteSettings(name: "/search_filter"),
                                    builder: (context) => FilterScreen(
                                        searchRequest: widget.previousSearch
                                            .copyWith(
                                                searchString:
                                                    _controller.text))))
                                .then((value) {
                              if (value != null) {
                                logger.i(
                                    "Setting new filter settings: ${value.toMap()}");
                                widget.previousSearch = value;
                              }
                            });
                          },
                          icon: const Icon(Icons.filter_alt),
                        ),
                    ]))),
          ]),
        ),
        body: Center(
          // null means error
          // empty means no results found
          child: displayedSuggestions?.isEmpty ?? true
              ? Column(children: [
                  Padding(
                      padding: const EdgeInsets.only(top: 50, bottom: 30),
                      child: Text(
                          _controller.text == ""
                              ? searchHistoryEnabled
                                  ? "No search history yet"
                                  : "Search history disabled"
                              : displayedSuggestions == null
                                  ? noSearchProvidersEnabled
                                      ? "No search providers enabled"
                                      : "Error getting search suggestions"
                                  : "No search suggestions",
                          style: const TextStyle(fontSize: 20),
                          textAlign: TextAlign.center)),
                  if (noSearchProvidersEnabled && _controller.text != "") ...[
                    ElevatedButton(
                        style: TextButton.styleFrom(
                            backgroundColor:
                                Theme.of(context).colorScheme.primary),
                        child: Text("Open plugin settings",
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimary)),
                        onPressed: () async {
                          await Navigator.push(
                              context,
                              MaterialPageRoute(
                                settings: RouteSettings(name: "/plugins_list"),
                                builder: (context) => PluginsScreen(),
                              ));
                          // Re-check if there are search suggestion providers
                          if ((await PluginManager.getProviders(
                                  ProviderType.searchSuggestions))
                              .isEmpty) {
                            setState(() => noSearchProvidersEnabled = true);
                            logger.w("No search suggestion providers enabled");
                          }
                          searchSuggestions = await searchHandler
                              .getSearchSuggestions(_controller.text);
                          setState(() {});
                        })
                  ]
                ])
              : ListView.builder(
                  // sometimes this is null -> make sure its at least 0
                  itemCount: displayedSuggestions?.length ?? 0,
                  itemBuilder: (BuildContext context, int index) {
                    return ListTile(
                        contentPadding: const EdgeInsetsDirectional.only(
                            start: 16.0, end: 0.0),
                        title: Text(displayedSuggestions![index].searchString),
                        onTap: () {
                          _controller.text =
                              displayedSuggestions[index].searchString;
                          startSearchQuery(displayedSuggestions[index]);
                        },
                        trailing:
                            Row(mainAxisSize: MainAxisSize.min, children: [
                          if (displayedSuggestions[index].historySearch) ...[
                            IconButton(
                              icon: Icon(Icons.clear,
                                  color: Theme.of(context).colorScheme.primary),
                              onPressed: () {
                                removeFromSearchHistory(
                                    displayedSuggestions[index]);
                                setState(() {
                                  displayedSuggestions.removeAt(index);
                                });
                              },
                            )
                          ],
                          IconButton(
                            icon: Transform.flip(
                                flipX: true,
                                child: Icon(Icons.arrow_outward,
                                    color:
                                        Theme.of(context).colorScheme.primary)),
                            onPressed: () {
                              widget.previousSearch =
                                  displayedSuggestions[index];
                              _controller.text =
                                  displayedSuggestions[index].searchString;
                            },
                          )
                        ]));
                  },
                ),
        ));
  }
}
