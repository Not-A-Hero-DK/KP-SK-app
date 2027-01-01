import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Public programme requests never require a My KP session. Only report a
/// specific cause when there is evidence; DNS and browser fetch errors alone
/// do not establish that the attendee is offline.
enum ProgrammeLoadFailure implements Exception {
  offline,
  service,
  timeout,
  unknown,
}

Future<T> requestPublicProgramme<T>(
  Future<T> Function() request, {
  Future<List<ConnectivityResult>> Function()? checkConnectivity,
}) async {
  try {
    return await request();
  } on TimeoutException {
    throw ProgrammeLoadFailure.timeout;
  } catch (_) {
    var offline = false;
    try {
      final probe = checkConnectivity ?? Connectivity().checkConnectivity;
      final transports = await probe().timeout(const Duration(seconds: 2));
      offline =
          transports.isNotEmpty &&
          transports.every((result) => result == ConnectivityResult.none);
    } catch (_) {
      // A missing or failed connectivity check is not evidence of being offline.
    }
    if (offline) throw ProgrammeLoadFailure.offline;
    rethrow;
  }
}
