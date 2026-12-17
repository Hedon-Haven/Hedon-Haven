import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:system_info2/system_info2.dart';

import '/utils/exceptions.dart';
import '/utils/global_vars.dart';
import '/utils/universal_formats.dart';

Map<String, String> getAppAndDeviceInfo() {
  final view = PlatformDispatcher.instance.views.first;
  return {
    "packageName": packageInfo.packageName,
    "version": packageInfo.version,
    "installerStore": packageInfo.installerStore ?? "Unknown",
    "buildSignature": packageInfo.buildSignature,
    "operatingSystem": Platform.operatingSystem,
    "architecture": SysInfo.kernelArchitecture.toString().toLowerCase(),
    "operatingSystemVersion": Platform.operatingSystemVersion,
    "resolution_raw": "${view.physicalSize.width.toInt()}"
        "x${view.physicalSize.height.toInt()}",
    "resolution_logical":
        "${(view.physicalSize / view.devicePixelRatio).width.toInt()}"
            "x${(view.physicalSize / view.devicePixelRatio).height.toInt()}",
  };
}

/// Process raw list of bug reports into 3 categories
({
  List<BugReport>? appReports,
  Map<String, List<BugReport>>? bundledPluginGroups,
  Map<String, List<BugReport>>? thirdPartyPluginGroups
}) groupBugReports(List<BugReport> reports) {
  final Map<String, List<BugReport>> bundledPluginGroups = {};
  final Map<String, List<BugReport>> thirdPartyPluginGroups = {};
  final List<BugReport> appReports = [];

  for (final report in reports) {
    if (report is PluginBugReport) {
      if (report.isBundledPlugin) {
        bundledPluginGroups
            .putIfAbsent(report.pluginCodeName, () => [])
            .add(report);
      } else {
        thirdPartyPluginGroups
            .putIfAbsent(report.pluginCodeName, () => [])
            .add(report);
      }
    } else {
      appReports.add(report);
    }
  }

  return (
    appReports: appReports,
    bundledPluginGroups: bundledPluginGroups,
    thirdPartyPluginGroups: thirdPartyPluginGroups,
  );
}

/// JsonEncoder toEncodable that keeps reports small: replaces the response
/// bodies of network traces and the rawHtml of debugObjects with their length
/// and MD5 hash
Object? summaryEncodable(Object? object) {
  if (object is NetworkTrace) {
    return {
      ...(object.toMap()..remove("bodyBytes")),
      "bodyLength": object.bodyBytes.length,
      "bodyMd5": md5.convert(object.bodyBytes).toString(),
    };
  }
  if (object is PluginBugReport && object.debugObject.containsKey("rawHtml")) {
    final rawHtml = utf8.encode(object.debugObject["rawHtml"]);
    return {
      ...object.toMap(),
      "debugObject": {
        ...(Map.of(object.debugObject)..remove("rawHtml")),
        "rawHtmlLength": rawHtml.length,
        "rawHtmlMd5": md5.convert(rawHtml).toString(),
      }
    };
  }
  return (object as dynamic).toJson();
}

/// How the bug report was submitted
/// automatic: Report was created and submitted fully automatically without user interaction
/// userApproved: Report was created automatically and sent after user approval
/// manual: Report was created and submitted fully manually by the user
enum SubmissionType {
  automatic,
  userApproved,
  manual;

  String toJson() => name;
}

class BugReport {
  /// Full navigator path including the screen where the bug occurred
  final String navigatorPath;

  /// The thrown object (Exception, Error or any other Object)
  final Object error;

  /// Full stack trace of the error
  final String? stackTrace;

  BugReport(
      {required this.navigatorPath, required this.error, this.stackTrace});

  Map<String, dynamic> toMap() => {
        "navigatorPath": navigatorPath,
        "error": error.toString(),
        "isCustomException": error is CustomException,
        "stackTrace": stackTrace,
      };

  Map<String, dynamic> toJson() => toMap();
}

/// For bugs that were caused in plugins (bundled or third-party)
class PluginBugReport extends BugReport {
  final String pluginCodeName;

  /// For 3rd party plugins the contact email is used to send the report
  /// For bundled plugins the bug report is sent the same way as an app bug
  final bool isBundledPlugin;

  /// Scraped Universal-class object
  Map<String, dynamic> debugObject;

  /// Network traces of the plugin call that caused the bug report
  final List<NetworkTrace> networkTraces;

  PluginBugReport(
      {required super.navigatorPath,
      required super.error,
      super.stackTrace,
      required this.pluginCodeName,
      required this.isBundledPlugin,
      required this.debugObject,
      this.networkTraces = const []});

  @override
  Map<String, dynamic> toMap() => {
        ...super.toMap(),
        "pluginCodename": pluginCodeName,
        "isBundledPlugin": isBundledPlugin,
        "debugObject": debugObject,
        "networkTraces": networkTraces,
      };
}
