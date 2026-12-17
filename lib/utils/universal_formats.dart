import 'dart:typed_data';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:skeletonizer/skeletonizer.dart';

import '/utils/exceptions.dart';
import '/utils/plugin_interface/plugin_interface.dart';
import '/utils/try_parse.dart';

class HttpResponse {
  final int statusCode;
  final Uint8List bodyBytes;
  final String body;
  final Map<String, String> headers;

  const HttpResponse({
    required this.statusCode,
    required this.bodyBytes,
    required this.body,
    required this.headers,
  });

  Map<String, dynamic> toJson() => toMap();

  Map<String, dynamic> toMap() {
    return {
      "statusCode": statusCode,
      "bodyBytes": bodyBytes.toList(),
      "body": body,
      "headers": headers,
    };
  }

  static HttpResponse fromMap(Map<String, dynamic> map) {
    return HttpResponse(
      statusCode: map["statusCode"],
      bodyBytes: Uint8List.fromList(map["bodyBytes"]),
      body: map["body"],
      headers: (map["headers"] as Map).cast<String, String>(),
    );
  }
}

class NetworkTrace {
  final String requestUrl;
  final Map<String, String>? requestHeaders;
  final int statusCode;
  final Map<String, String> replyHeaders;
  final Uint8List bodyBytes;

  NetworkTrace({
    required this.requestUrl,
    this.requestHeaders,
    required this.statusCode,
    required this.replyHeaders,
    required this.bodyBytes,
  });

  /// File extension matching the content-type of the response
  String get fileExtension {
    final contentType = replyHeaders["content-type"] ?? "";
    return contentType.contains("json")
        ? "json"
        : contentType.contains("html")
            ? "html"
            : contentType.contains("javascript")
                ? "js"
                : "bin";
  }

  Map<String, dynamic> toJson() => toMap();

  Map<String, dynamic> toMap() {
    return {
      "requestUrl": requestUrl,
      "requestHeaders": requestHeaders,
      "statusCode": statusCode,
      "replyHeaders": replyHeaders,
      "bodyBytes": bodyBytes.toList(),
    };
  }

  static NetworkTrace fromMap(Map<String, dynamic> map) {
    return NetworkTrace(
      requestUrl: map["requestUrl"],
      requestHeaders: (map["requestHeaders"] as Map?)?.cast<String, String>(),
      statusCode: map["statusCode"],
      replyHeaders: (map["replyHeaders"] as Map).cast<String, String>(),
      bodyBytes: Uint8List.fromList(map["bodyBytes"]),
    );
  }
}

final _networkTracesExpando = Expando<List<NetworkTrace>>();

/// Lets any plugin result (a list of videos, a Uri, raw thumbnail
/// bytes, ...) carry the [NetworkTrace]s of the isolate call that produced
/// it, without changing that object's type anywhere. Attached in
/// PluginInterface right after a result is built from the isolate reply.
///
/// Throws on identity-less objects (String, num, bool, record, null) -> on
/// unknown objects (e.g. caught errors) check `is Exception` first.
extension NetworkTraces on Object {
  List<NetworkTrace> get networkTraces => _networkTracesExpando[this] ?? [];

  set networkTraces(List<NetworkTrace> value) =>
      _networkTracesExpando[this] = value;
}

/// Returns a [ScrapingException] when a field is null, but should have been
/// scraped from the provider
ScrapingException? throwOnMissedField(
    Map<String, dynamic> map, Set<String> unavailableFields) {
  // ignore fields that are not designed to be scraped
  const ignore = {"scrapeFailException", "lastWatched", "addedOn"};
  final nullKeys = [
    for (final entry in map.entries)
      if (!unavailableFields.contains(entry.key) &&
          entry.value == null &&
          !ignore.contains(entry.key))
        entry.key
  ];
  if (nullKeys.isEmpty) return null;
  return ScrapingException("Failed to scrape non-critical field(s): $nullKeys");
}

/// Returns a critical [ScrapingException] naming every null or empty value
ScrapingException? criticalFieldsMissing(Map<String, String?> fields) {
  final missing = [
    for (final entry in fields.entries)
      if (entry.value?.isEmpty ?? true) entry.key
  ];
  if (missing.isEmpty) return null;
  return ScrapingException(
      "Failed to scrape critical variable(s): ${missing.join(", ")}", true);
}

enum ContentType {
  homePage,
  searchResultsPage,
  videoPage,
  authorPage,
  unknown;

  static ContentType fromString(String value) {
    switch (value) {
      case 'homePage':
        return homePage;
      case 'searchResultsPage':
        return searchResultsPage;
      case 'videoPage':
        return videoPage;
      case 'authorPage':
        return authorPage;
      default:
        return unknown;
    }
  }

  String toJson() => name;
}

class ExternalLinkParsed {
  final ContentType type;
  final String? iD;
  final UniversalSearchRequest? searchRequest;
  final int? pageCount;

  const ExternalLinkParsed({
    required this.type,
    this.iD,
    this.searchRequest,
    this.pageCount,
  });

  Map<String, dynamic> toJson() => toMap();

  Map<String, dynamic> toMap() {
    return {
      "type": type.toJson(),
      "iD": iD,
      "searchRequest": searchRequest?.toMap(),
      "pageCount": pageCount,
    };
  }

  static ExternalLinkParsed fromMap(Map<String, dynamic> map) {
    return ExternalLinkParsed(
        type: ContentType.fromString(map["type"]),
        iD: map["iD"],
        searchRequest: tryParse(
            () => UniversalSearchRequest.fromMap(map["searchRequest"])),
        pageCount: map["pageCount"]);
  }
}

class UniversalSearchRequest {
  final String searchString;
  final String sortingType;
  final String dateRange;
  final int minQuality;
  final int maxQuality;
  final int minDuration;
  final int maxDuration;
  final int minFramesPerSecond;
  final int maxFramesPerSecond;
  final bool virtualReality;
  final List<String> categoriesInclude;
  final List<String> categoriesExclude;
  final List<String> keywordsInclude;
  final List<String> keywordsExclude;

  /// Whether this search result is coming from the database search history or not
  final bool historySearch;

  // TODO: Add verified, professional and unverified

  // make providing any values optional, but also have defaults set for all of them
  UniversalSearchRequest({
    String? searchString,
    String? sortingType,
    String? dateRange,
    int? minQuality,
    int? maxQuality,
    int? minDuration,
    int? maxDuration,
    int? minFramesPerSecond,
    int? maxFramesPerSecond,
    bool? virtualReality,
    List<String>? categoriesInclude,
    List<String>? categoriesExclude,
    List<String>? keywordsInclude,
    List<String>? keywordsExclude,
    bool? historySearch,
  })  : searchString = searchString ?? "",
        sortingType = sortingType ?? "Relevance",
        dateRange = dateRange ?? "All time",
        minQuality = minQuality ?? 0,
        maxQuality = maxQuality ?? 2160,
        minDuration = minDuration ?? 0,
        maxDuration = maxDuration ?? 3600,
        minFramesPerSecond = minFramesPerSecond ?? 0,
        maxFramesPerSecond = maxFramesPerSecond ?? 60,
        virtualReality = virtualReality ?? false,
        categoriesInclude = categoriesInclude ?? [],
        categoriesExclude = categoriesExclude ?? [],
        keywordsInclude = keywordsInclude ?? [],
        keywordsExclude = keywordsExclude ?? [],
        historySearch = historySearch ?? false;

  // Deep copy
  UniversalSearchRequest copyWith({
    String? searchString,
    String? sortingType,
    String? dateRange,
    int? minQuality,
    int? maxQuality,
    int? minDuration,
    int? maxDuration,
    int? minFramesPerSecond,
    int? maxFramesPerSecond,
    bool? virtualReality,
    List<String>? categoriesInclude,
    List<String>? categoriesExclude,
    List<String>? keywordsInclude,
    List<String>? keywordsExclude,
    bool? historySearch,
  }) {
    return UniversalSearchRequest(
      searchString: searchString ?? this.searchString,
      sortingType: sortingType ?? this.sortingType,
      dateRange: dateRange ?? this.dateRange,
      minQuality: minQuality ?? this.minQuality,
      maxQuality: maxQuality ?? this.maxQuality,
      minDuration: minDuration ?? this.minDuration,
      maxDuration: maxDuration ?? this.maxDuration,
      minFramesPerSecond: minFramesPerSecond ?? this.minFramesPerSecond,
      maxFramesPerSecond: maxFramesPerSecond ?? this.maxFramesPerSecond,
      virtualReality: virtualReality ?? this.virtualReality,
      categoriesInclude: categoriesInclude ?? this.categoriesInclude,
      categoriesExclude: categoriesExclude ?? this.categoriesExclude,
      keywordsInclude: keywordsInclude ?? this.keywordsInclude,
      keywordsExclude: keywordsExclude ?? this.keywordsExclude,
      historySearch: historySearch ?? this.historySearch,
    );
  }

  Map<String, dynamic> toJson() => toMap();

  Map<String, dynamic> toMap() {
    return {
      "searchString": searchString,
      "sortingType": sortingType,
      "dateRange": dateRange,
      "minQuality": minQuality,
      "maxQuality": maxQuality,
      "minDuration": minDuration,
      "maxDuration": maxDuration,
      "minFramesPerSecond": minFramesPerSecond,
      "maxFramesPerSecond": maxFramesPerSecond,
      "virtualReality": virtualReality,
      "categoriesInclude": categoriesInclude,
      "categoriesExclude": categoriesExclude,
      "keywordsInclude": keywordsInclude,
      "keywordsExclude": keywordsExclude,
      "historySearch": historySearch
    };
  }

  static UniversalSearchRequest fromMap(Map<String, dynamic> map) {
    return UniversalSearchRequest(
      searchString: map["searchString"],
      sortingType: map["sortingType"],
      dateRange: map["dateRange"],
      minQuality: map["minQuality"],
      maxQuality: map["maxQuality"],
      minDuration: map["minDuration"],
      maxDuration: map["maxDuration"],
      minFramesPerSecond: map["minFramesPerSecond"],
      maxFramesPerSecond: map["maxFramesPerSecond"],
      virtualReality: map["virtualReality"],
      categoriesInclude: (map["categoriesInclude"] as List?)?.cast<String>(),
      categoriesExclude: (map["categoriesExclude"] as List?)?.cast<String>(),
      keywordsInclude: (map["keywordsInclude"] as List?)?.cast<String>(),
      keywordsExclude: (map["keywordsExclude"] as List?)?.cast<String>(),
      historySearch: map["historySearch"],
    );
  }
}

/// To make working with search results from different websites easier, every plugin must convert their results to this format
class UniversalVideoPreview {
  /// this id is later used to retrieve video metadata by the videoplayer
  final String iD;
  final String title;
  final PluginInterface? plugin;

  // NetworkImage wants Strings instead of Uri
  // TODO: Convert to record ({String thumbnail, Map<String, String>? httpHeaders})
  final String? thumbnail;
  final Map<String, String>? thumbnailHttpHeaders;

  /// Only used for videos from storage. Use thumbnail for network images instead
  final Uint8List thumbnailBinary;

  // TODO: Convert to record ({Uri previewVideo, Map<String, String>? httpHeaders})
  final Uri? previewVideo;
  final Map<String, String>? previewVideoHttpHeaders;
  final Duration? duration;
  final int? viewsTotal;

  /// int from 0 to 100 representing the percentage of positive ratings
  final int? ratingsPositivePercent;
  final int? maxQuality;
  final bool virtualReality;
  final String? authorName;
  final String? authorID;
  final bool verifiedAuthor;

  // Only needed for watch history
  final DateTime? lastWatched;
  final DateTime? addedOn;

  /// Names of fields above that can't be scraped from the provider
  /// e.g. previewVideo
  final Set<String> unavailableFields;

  /// If not null, indicates issue with the scrape
  /// The message itself is shown to the user in the scraping_report and is sent in bug reports
  ScrapingException? scrapeFailException;

  /// Mock constructor for skeleton
  UniversalVideoPreview.skeleton()
      : this(
            iD: "mockID",
            thumbnail: "mockThumbnail",
            title: BoneMock.paragraph,
            viewsTotal: 100,
            maxQuality: 100,
            ratingsPositivePercent: 10,
            authorName: BoneMock.name,
            unavailableFields: const {});

  UniversalVideoPreview({
    required String? iD,
    required String? title,
    this.plugin,
    this.thumbnail,
    this.thumbnailHttpHeaders,
    Uint8List? thumbnailBinary,
    this.previewVideo,
    this.previewVideoHttpHeaders,
    this.duration,
    this.viewsTotal,
    this.ratingsPositivePercent,

    /// Use - for lower than, e.g. -720 -> lower than 720p
    this.maxQuality,
    bool? virtualReality,
    this.authorName,

    /// AuthorID that can be passed to getAuthorPage
    this.authorID,
    bool? verifiedAuthor,

    /// Optional, only needed for watch history
    this.lastWatched,
    this.addedOn,
    required this.unavailableFields,
    ScrapingException? scrapeFailException,
  })  : iD = iD ?? "",
        title = title ?? "",
        verifiedAuthor = verifiedAuthor ?? false,
        virtualReality = virtualReality ?? false,
        thumbnailBinary = thumbnailBinary ?? Uint8List(0),
        scrapeFailException = scrapeFailException ??
            criticalFieldsMissing({"iD": iD, "title": title});

  Map<String, dynamic> toJson() => toMap();

  Map<String, dynamic> toMap() {
    return {
      "iD": iD,
      "title": title,
      "plugin": plugin?.codeName,
      "thumbnail": thumbnail,
      "thumbnailHttpHeaders": thumbnailHttpHeaders,
      "thumbnailBinary": thumbnailBinary.toList(),
      "previewVideo": previewVideo?.toString(),
      "previewVideoHttpHeaders": previewVideoHttpHeaders,
      "duration": duration?.inSeconds,
      "viewsTotal": viewsTotal,
      "ratingsPositivePercent": ratingsPositivePercent,
      "maxQuality": maxQuality,
      "virtualReality": virtualReality,
      "authorName": authorName,
      "authorID": authorID,
      "verifiedAuthor": verifiedAuthor,
      "lastWatched": convertToUnixTime(lastWatched),
      "addedOn": convertToUnixTime(addedOn),
      "unavailableFields": unavailableFields.toList(),
      "scrapeFailException": scrapeFailException?.toMap()
    };
  }

  static UniversalVideoPreview fromMap(
      Map<String, dynamic> map, PluginInterface? plugin) {
    return UniversalVideoPreview(
        iD: map["iD"],
        title: map["title"],
        plugin: plugin,
        thumbnail: map["thumbnail"],
        thumbnailHttpHeaders:
            (map["thumbnailHttpHeaders"] as Map?)?.cast<String, String>(),
        thumbnailBinary:
            tryParse(() => Uint8List.fromList(map["thumbnailBinary"])),
        previewVideo: tryParse(() => Uri.parse(map["previewVideo"])),
        previewVideoHttpHeaders:
            (map["previewVideoHttpHeaders"] as Map?)?.cast<String, String>(),
        duration: tryParse(() => Duration(seconds: map["duration"])),
        viewsTotal: map["viewsTotal"],
        ratingsPositivePercent: map["ratingsPositivePercent"],
        maxQuality: map["maxQuality"],
        virtualReality: map["virtualReality"],
        authorName: map["authorName"],
        authorID: map["authorID"],
        verifiedAuthor: map["verifiedAuthor"],
        lastWatched: tryParseFromUnixTime(map["lastWatched"]),
        addedOn: tryParseFromUnixTime(map["addedOn"]),
        unavailableFields:
            (map["unavailableFields"] as List).cast<String>().toSet(),
        scrapeFailException: tryParse(
          () => ScrapingException.fromMap(map["scrapeFailException"]),
        ));
  }
}

class UniversalVideoMetadata {
  final String iD;
  final Map<int, Uri> m3u8Uris;
  final Map<String, String>? playbackHttpHeaders;
  final String title;
  final PluginInterface? plugin;

  /// The UniversalVideoPreview of this video metadata
  /// Converting a uvm to a uvp is impossible but a uvp is required for the
  /// favorite-button to work on the video_screen
  final UniversalVideoPreview universalVideoPreview;

  /// TODO: Use a single record variable for all author attributes
  final String authorID;
  final String? authorName;
  final int? authorSubscriberCount;
  final String? authorAvatar;
  final List<({String name, String authorID, String? avatar})>? actors;
  final String? description;
  final int? viewsTotal;
  final List<String>? tags;
  final List<String>? categories;
  final DateTime? uploadDate;
  final int? ratingsPositiveTotal;
  final int? ratingsNegativeTotal;
  final int? ratingsTotal;
  final bool virtualReality;
  final Map<Duration, String>? chapters;

  /// The getPreviewThumbnails functions might require the html. To avoid redownloading it, it will be directly passed to the function
  final Document rawHtml;

  /// Names of fields above that can't be scraped from the provider
  /// e.g. ratingsNegativeTotal
  final Set<String> unavailableFields;

  /// If not null, indicates issue with the scrape
  /// The message itself is shown to the user in the scraping_report and is sent in bug reports
  ScrapingException? scrapeFailException;

  /// Mock constructor for skeleton
  /// Require ID as otherwise bug reports are useless
  UniversalVideoMetadata.skeleton(String iD)
      : this(
            iD: iD,
            m3u8Uris: {},
            playbackHttpHeaders: {},
            title: List<String>.filled(10, 'title').join(),
            // long string
            universalVideoPreview: UniversalVideoPreview.skeleton(),
            authorID: 'none',
            authorName: BoneMock.name,
            authorAvatar: "mockAvatar",
            actors: [
              (name: "mock", authorID: "none", avatar: "mockAvatar"),
              (name: "mock", authorID: "none", avatar: "mockAvatar")
            ],
            rawHtml: Document(),
            unavailableFields: const {});

  UniversalVideoMetadata({
    required this.iD,
    required this.m3u8Uris,
    this.playbackHttpHeaders,
    required this.title,
    this.plugin,
    required this.universalVideoPreview,
    required this.authorID,
    this.authorName,
    this.authorSubscriberCount,
    this.authorAvatar,
    this.actors,
    this.description,
    this.viewsTotal,
    this.tags,
    this.categories,
    this.uploadDate,
    this.ratingsPositiveTotal,
    this.ratingsNegativeTotal,
    this.ratingsTotal,
    bool? virtualReality,
    this.chapters,
    required this.rawHtml,
    required this.unavailableFields,
    this.scrapeFailException,
  }) : virtualReality = virtualReality ?? false;

  Map<String, dynamic> toJson() => toMap();

  Map<String, dynamic> toMap() {
    return {
      "iD": iD,
      "m3u8Uris": m3u8Uris.map((k, v) => MapEntry(k.toString(), v.toString())),
      "playbackHttpHeaders": playbackHttpHeaders,
      "title": title,
      "plugin": plugin?.codeName,
      "universalVideoPreview": universalVideoPreview.toMap(),
      "authorID": authorID,
      "authorName": authorName,
      "authorSubscriberCount": authorSubscriberCount,
      "authorAvatar": authorAvatar,
      "actors": actors
          ?.map((e) => {
                "name": e.name,
                "authorID": e.authorID,
                "avatar": e.avatar,
              })
          .toList(),
      "description": description,
      "viewsTotal": viewsTotal,
      "tags": tags,
      "categories": categories,
      "uploadDate": convertToUnixTime(uploadDate),
      "ratingsPositiveTotal": ratingsPositiveTotal,
      "ratingsNegativeTotal": ratingsNegativeTotal,
      "ratingsTotal": ratingsTotal,
      "virtualReality": virtualReality,
      "chapters": chapters?.map((k, v) => MapEntry(k.inSeconds.toString(), v)),
      "rawHtml": rawHtml.outerHtml,
      "unavailableFields": unavailableFields.toList(),
      "scrapeFailException": scrapeFailException?.toMap()
    };
  }

  static UniversalVideoMetadata fromMap(
      Map<String, dynamic> map, PluginInterface? plugin) {
    return UniversalVideoMetadata(
      iD: map["iD"],
      m3u8Uris: (map["m3u8Uris"] as Map)
          .map((k, v) => MapEntry(int.parse(k), Uri.parse(v))),
      playbackHttpHeaders:
          (map["playbackHttpHeaders"] as Map?)?.cast<String, String>(),
      title: map["title"],
      plugin: plugin,
      universalVideoPreview:
          UniversalVideoPreview.fromMap(map["universalVideoPreview"], plugin),
      authorID: map["authorID"],
      authorName: map["authorName"],
      authorSubscriberCount: map["authorSubscriberCount"],
      authorAvatar: map["authorAvatar"],
      actors: (map["actors"] as List?)
          ?.map((e) => (
                name: e["name"] as String,
                authorID: e["authorID"] as String,
                avatar: e["avatar"] as String?,
              ))
          .toList(),
      description: map["description"],
      viewsTotal: map["viewsTotal"],
      tags: (map["tags"] as List?)?.cast<String>(),
      categories: (map["categories"] as List?)?.cast<String>(),
      uploadDate: tryParseFromUnixTime(map["uploadDate"]),
      ratingsPositiveTotal: map["ratingsPositiveTotal"],
      ratingsNegativeTotal: map["ratingsNegativeTotal"],
      ratingsTotal: map["ratingsTotal"],
      virtualReality: map["virtualReality"] as bool? ?? false,
      chapters: (map["chapters"] as Map?)?.map(
          (k, v) => MapEntry(Duration(seconds: int.parse(k)), v as String)),
      rawHtml: html.parse(map["rawHtml"]),
      unavailableFields:
          (map["unavailableFields"] as List).cast<String>().toSet(),
      scrapeFailException:
          tryParse(() => ScrapingException.fromMap(map["scrapeFailException"])),
    );
  }
}

class UniversalAuthorPage {
  /// The author ID
  final String iD;
  final String name;
  final PluginInterface? plugin;

  // NetworkImage wants Strings instead of Uri
  final String? avatar;
  final String? banner;
  final List<String>? aliases;
  final String? description;
  final Map<String, String>? advancedDescription;
  final Map<String, Uri>? externalLinks;
  final int? viewsTotal;
  final int? videosTotal;
  final int? subscribers;
  final int? rank;

  /// For testing/logging
  final Document rawHtml;

  /// Names of fields above that can't be scraped from the provider
  /// e.g. rank
  final Set<String> unavailableFields;

  /// If not null, indicates issue with the scrape
  /// The message itself is shown to the user in the scraping_report and is sent in bug reports
  ScrapingException? scrapeFailException;

  /// Mock constructor for skeleton
  /// Require ID as otherwise bug reports are useless
  UniversalAuthorPage.skeleton(String iD)
      : this(
            iD: iD,
            name: BoneMock.name,
            avatar: "mockAvatar",
            banner: "mockBanner",
            externalLinks: {"": Uri.parse("")},
            viewsTotal: 100,
            videosTotal: 100,
            subscribers: 100,
            rank: 100,
            rawHtml: Document(),
            unavailableFields: const {});

  UniversalAuthorPage({
    required this.iD,
    required this.name,
    this.plugin,
    this.avatar,
    this.banner,
    this.aliases,
    this.description,
    this.advancedDescription,
    this.externalLinks,
    this.viewsTotal,
    this.videosTotal,
    this.subscribers,
    this.rank,
    required this.rawHtml,
    required this.unavailableFields,
    this.scrapeFailException,
  });

  Map<String, dynamic> toJson() => toMap();

  Map<String, dynamic> toMap() {
    return {
      "iD": iD,
      "name": name,
      "plugin": plugin?.codeName,
      "avatar": avatar,
      "banner": banner,
      "aliases": aliases,
      "description": description,
      "advancedDescription": advancedDescription,
      "externalLinks": externalLinks?.map((k, v) => MapEntry(k, v.toString())),
      "viewsTotal": viewsTotal,
      "videosTotal": videosTotal,
      "subscribers": subscribers,
      "rank": rank,
      "rawHtml": rawHtml.outerHtml,
      "unavailableFields": unavailableFields.toList(),
      "scrapeFailException": scrapeFailException?.toMap()
    };
  }

  static UniversalAuthorPage fromMap(
      Map<String, dynamic> map, PluginInterface? plugin) {
    return UniversalAuthorPage(
      iD: map["iD"],
      name: map["name"],
      plugin: plugin,
      avatar: map["avatar"],
      banner: map["banner"],
      aliases: (map["aliases"] as List?)?.cast<String>(),
      description: map["description"],
      advancedDescription:
          (map["advancedDescription"] as Map?)?.cast<String, String>(),
      externalLinks: (map["externalLinks"] as Map?)
          ?.map((k, v) => MapEntry(k as String, Uri.parse(v))),
      viewsTotal: map["viewsTotal"],
      videosTotal: map["videosTotal"],
      subscribers: map["subscribers"],
      rank: map["rank"],
      rawHtml: html.parse(map["rawHtml"]),
      unavailableFields:
          (map["unavailableFields"] as List).cast<String>().toSet(),
      scrapeFailException:
          tryParse(() => ScrapingException.fromMap(map["scrapeFailException"])),
    );
  }
}

class UniversalComment {
  /// Unique Identifier for this exact comment. Use in conjunction with videoID
  final String iD;
  final String videoID;
  final String author;
  final String commentBody;

  /// Whether the comment was hidden by the platform / creator
  final bool hidden;
  final PluginInterface? plugin;

  final String? authorID;

  /// Two letter country code
  final String? countryID;

  /// Sexual orientation of the profile
  final String? orientation;

  // NetworkImage wants Strings instead of Uri
  final String? profilePicture;
  final int? ratingsPositiveTotal;
  final int? ratingsNegativeTotal;
  final int? ratingsTotal;
  final DateTime? commentDate;

  // Sometimes the reply comments are scraped/loaded after the main comment
  late List<UniversalComment>? replyComments;

  /// Names of fields above that can't be scraped from the provider
  /// e.g. ratingsNegativeTotal
  final Set<String> unavailableFields;

  /// If not null, indicates issue with the scrape
  /// The message itself is shown to the user in the scraping_report and is sent in bug reports
  ScrapingException? scrapeFailException;

  /// Mock constructor for skeleton
  UniversalComment.skeleton()
      : this(
            iD: "mockID",
            videoID: "mockVideoID",
            author: "author",
            commentBody: List<String>.filled(5, "comment").join(),
            hidden: false,
            unavailableFields: const {});

  UniversalComment({
    required String? iD,
    required this.videoID,
    required String? author,
    required String? commentBody,
    required this.hidden,
    this.plugin,
    this.authorID,
    this.countryID,
    this.orientation,
    this.profilePicture,
    this.ratingsPositiveTotal,
    this.ratingsNegativeTotal,
    this.ratingsTotal,
    this.commentDate,
    this.replyComments,
    required this.unavailableFields,
    ScrapingException? scrapeFailException,
  })  : iD = iD ?? "",
        author = author ?? "",
        commentBody = commentBody ?? "",
        scrapeFailException = scrapeFailException ??
            criticalFieldsMissing(
                {"iD": iD, "author": author, "commentBody": commentBody});

  Map<String, dynamic> toJson() => toMap();

  Map<String, dynamic> toMap() {
    return {
      "iD": iD,
      "videoID": videoID,
      "author": author,
      "commentBody": commentBody,
      "hidden": hidden,
      "plugin": plugin?.codeName,
      "authorID": authorID,
      "countryID": countryID,
      "orientation": orientation,
      "profilePicture": profilePicture,
      "ratingsPositiveTotal": ratingsPositiveTotal,
      "ratingsNegativeTotal": ratingsNegativeTotal,
      "ratingsTotal": ratingsTotal,
      "commentDate": convertToUnixTime(commentDate),
      "replyComments":
          replyComments?.map((comment) => comment.toMap()).toList(),
      "unavailableFields": unavailableFields.toList(),
      "scrapeFailException": scrapeFailException?.toMap(),
    };
  }

  static UniversalComment fromMap(
      Map<String, dynamic> map, PluginInterface? plugin) {
    return UniversalComment(
      iD: map["iD"],
      videoID: map["videoID"],
      author: map["author"],
      commentBody: map["commentBody"],
      hidden: map["hidden"] as bool? ?? false,
      plugin: plugin,
      authorID: map["authorID"],
      countryID: map["countryID"],
      orientation: map["orientation"],
      profilePicture: map["profilePicture"],
      ratingsPositiveTotal: map["ratingsPositiveTotal"],
      ratingsNegativeTotal: map["ratingsNegativeTotal"],
      ratingsTotal: map["ratingsTotal"],
      commentDate: tryParseFromUnixTime(map["commentDate"]),
      replyComments: (map["replyComments"] as List?)
          ?.map((c) => UniversalComment.fromMap(c, plugin))
          .toList(),
      unavailableFields:
          (map["unavailableFields"] as List).cast<String>().toSet(),
      scrapeFailException:
          tryParse(() => ScrapingException.fromMap(map["scrapeFailException"])),
    );
  }
}
