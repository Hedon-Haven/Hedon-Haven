import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '/services/bug_report_manager.dart';
import '/services/loading_handler.dart';
import '/services/plugin_manager.dart';
import '/ui/screens/bug_report/bug_reports_list.dart';
import '/ui/screens/search.dart';
import '/ui/screens/video_list.dart';
import '/ui/utils/screen_size.dart';
import '/utils/global_vars.dart';
import '/utils/universal_formats.dart';
import 'filters/filters.dart';

class ResultsScreen extends StatefulWidget {
  Future<List<UniversalVideoPreview>?> videoResults;
  final LoadingHandler loadingHandler;
  UniversalSearchRequest searchRequest;
  bool openedFromExternalLink;

  ResultsScreen(
      {super.key,
      required this.videoResults,
      required this.searchRequest,
      required this.loadingHandler,
      bool? openedFromExternalLink})
      : openedFromExternalLink = openedFromExternalLink ?? false;

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  Key videoListKey = UniqueKey();
  bool isLoading = true;
  bool noPluginsEnabled = false;

  late final StreamSubscription<void> refreshSubscription;

  @override
  void initState() {
    super.initState();
    widget.videoResults.whenComplete(() {
      logger.d("ResultsIssues Map: ${widget.loadingHandler.resultsBugReports}");
      // Update the scraping report button
      setState(() => isLoading = false);
    });

    PluginManager.getProviders(ProviderType.searchResults).then((value) {
      if (value.isEmpty) {
        setState(() => noPluginsEnabled = true);
      }
    });

    // Refresh on desktop shortcut
    refreshSubscription = desktopShortcutEvent.stream.listen((shortcut) {
      if (shortcut == DesktopShortcut.refresh &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        refreshResults();
      }
    });
  }

  @override
  void dispose() {
    refreshSubscription.cancel();
    super.dispose();
  }

  Future<List<UniversalVideoPreview>?> loadMoreResults() async {
    setState(() => isLoading = true);
    logger.i("Loading additional results");
    var results = widget.loadingHandler
        .getSearchResults(widget.searchRequest, await widget.videoResults);
    // Updates the scraping report button
    setState(() => isLoading = false);
    return results;
  }

  void popAllScreens() {
    if (!widget.openedFromExternalLink) {
      // Silently remove SearchScreen from the stack (no animation)
      Navigator.of(context).removeRouteBelow(ModalRoute.of(context)!);
    }
    // Pop ResultsScreen with a single reverse animation directly to home
    Navigator.of(context).pop();
  }

  void openSearch() {
    if (context.screenSize != ScreenSize.compact) {
      SearchScreen.showOverlay(context, widget.searchRequest, alignLeft: true);
      return;
    }
    Navigator.push(
        context,
        MaterialPageRoute(
          settings: RouteSettings(name: "/search_screen"),
          builder: (context) =>
              SearchScreen(previousSearch: widget.searchRequest),
        ));
  }

  void createResultsBugReport() async {
    List<BugReport> reportedBugs = await Navigator.push(
          context,
          MaterialPageRoute(
            settings: RouteSettings(name: "/bug-reports-list-scraping-mode"),
            builder: (context) => BugReportsListScreen(
                scrapingReportMode: true,
                bugReportsList: widget.loadingHandler.resultsBugReports),
          ),
        ) ??
        [];

    // Remove all reported bugs
    widget.loadingHandler.resultsBugReports
        .removeWhere((uvp) => reportedBugs.contains(uvp));

    setState(() {});
  }

  Future<void> refreshResults() async {
    widget.loadingHandler.resultsBugReports.clear();
    widget.videoResults =
        widget.loadingHandler.getSearchResults(widget.searchRequest);
    setState(() => videoListKey = UniqueKey());
    await widget.videoResults;
    // Update the scraping report button
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
        canPop: widget.openedFromExternalLink,
        onPopInvoked: (goingToPop) {
          if (!goingToPop) {
            popAllScreens();
          }
        },
        child: Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              titleSpacing: 0,
              title: Padding(
                  padding: const EdgeInsets.only(left: 15, bottom: 6, top: 1),
                  // Same width as the search overlay
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                          constraints: BoxConstraints(
                              maxWidth: context.screenSize == ScreenSize.compact
                                  ? double.infinity
                                  : 700),
                          child: GestureDetector(
                            onTap: openSearch,
                            child: Material(
                              borderRadius: const BorderRadius.horizontal(
                                  left: Radius.circular(25),
                                  right: Radius.circular(25)),
                              color:
                                  Theme.of(context).colorScheme.surfaceVariant,
                              child: Row(children: [
                                IconButton(
                                    icon: const Icon(Icons.arrow_back),
                                    onPressed: () => popAllScreens()),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 15),
                                    child: Text(
                                      widget.searchRequest.searchString,
                                      overflow: TextOverflow.clip,
                                      textAlign: TextAlign.left,
                                      style: const TextStyle(fontSize: 16),
                                    ),
                                  ),
                                ),
                              ]),
                            ),
                          )))),
              actions: [
                if (widget.loadingHandler.resultsBugReports.isNotEmpty &&
                    !isLoading)
                  IconButton(
                      icon: Icon(
                          color: Theme.of(context).colorScheme.error,
                          Icons.error_outline),
                      onPressed: () => createResultsBugReport()),
                IconButton(
                    icon: Icon(
                        color: Theme.of(context).colorScheme.primary,
                        Icons.refresh),
                    onPressed: refreshResults),
                IconButton(
                  color: Theme.of(context).colorScheme.primary,
                  icon: const Icon(Icons.filter_alt),
                  onPressed: () {
                    Navigator.of(context)
                        .push(MaterialPageRoute(
                            settings: RouteSettings(name: "/search_filter"),
                            builder: (context) => FilterScreen(
                                searchRequest: widget.searchRequest)))
                        .then((value) {
                      if (value != null) {
                        logger.i("Getting new results with new filters");
                        widget.searchRequest = value;
                        widget.videoResults = widget.loadingHandler
                            .getSearchResults(widget.searchRequest);
                        // Force rebuild of VideoList by changing the key and forcing flutter to create a new VideoList
                        setState(() => videoListKey = UniqueKey());
                      } else {
                        logger
                            .i("Filters not changed, not getting new results");
                      }
                    });
                  },
                ),
              ],
            ),
            body: RefreshIndicator(
                onRefresh: refreshResults,
                child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      VideoList(
                          scrollController: ScrollController(),
                          // This key is needed to completely rebuild the VideoList widget
                          key: videoListKey,
                          videoList: widget.videoResults,
                          searchRequest: widget.searchRequest,
                          reloadInitialResults: () => widget.loadingHandler
                              .getSearchResults(widget.searchRequest),
                          loadMoreResults: loadMoreResults,
                          noResultsMessage: "No results found",
                          noResultsErrorMessage: "Error loading results",
                          showScrapingReportButton: true,
                          bugReports: widget.loadingHandler.resultsBugReports,
                          ignoreInternetError: false,
                          noPluginsEnabled: noPluginsEnabled,
                          noPluginsMessage:
                              "No result providers enabled. Enable at least one plugin's result provider setting")
                    ]))));
  }
}
