import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

enum BookDownloadConnection { wifi, wired, mobile, unknown, offline }

enum BookDownloadDecision { allow, confirm, defer, offline }

BookDownloadConnection classifyBookDownloadConnection(
  Iterable<ConnectivityResult> transports, {
  required bool web,
}) {
  if (transports.isNotEmpty &&
      transports.every((result) => result == ConnectivityResult.none)) {
    return BookDownloadConnection.offline;
  }
  // Online browsers may report "wifi" when only navigator.onLine was
  // available. That is not evidence that the underlying link is Wi-Fi.
  if (web) return BookDownloadConnection.unknown;
  if (transports.contains(ConnectivityResult.wifi)) {
    return BookDownloadConnection.wifi;
  }
  if (transports.contains(ConnectivityResult.ethernet)) {
    return BookDownloadConnection.wired;
  }
  if (transports.contains(ConnectivityResult.mobile) ||
      transports.contains(ConnectivityResult.satellite)) {
    return BookDownloadConnection.mobile;
  }
  return BookDownloadConnection.unknown;
}

Future<BookDownloadConnection> checkBookDownloadConnection() async {
  try {
    final transports = await Connectivity().checkConnectivity().timeout(
      const Duration(seconds: 2),
    );
    return classifyBookDownloadConnection(transports, web: kIsWeb);
  } on Exception {
    // Unsupported, unavailable or slow platform checks cannot grant Wi-Fi.
    return BookDownloadConnection.unknown;
  }
}

BookDownloadDecision bookDownloadDecision(
  BookDownloadConnection connection, {
  required bool allowMobileDownloads,
  required bool manual,
}) {
  return switch (connection) {
    BookDownloadConnection.offline => BookDownloadDecision.offline,
    BookDownloadConnection.wifi ||
    BookDownloadConnection.wired => BookDownloadDecision.allow,
    BookDownloadConnection.mobile when allowMobileDownloads =>
      BookDownloadDecision.allow,
    BookDownloadConnection.unknown when manual && allowMobileDownloads =>
      BookDownloadDecision.allow,
    _ when manual => BookDownloadDecision.confirm,
    _ => BookDownloadDecision.defer,
  };
}
