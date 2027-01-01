import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/backend/programme_load_failure.dart';

void main() {
  test('only an explicit no-transport report proves offline', () async {
    final error = StateError('synthetic fetch failure');
    Future<int> request() async => throw error;
    await expectLater(
      requestPublicProgramme(
        request,
        checkConnectivity: () async => [ConnectivityResult.none],
      ),
      throwsA(ProgrammeLoadFailure.offline),
    );
    for (final transports in [
      <ConnectivityResult>[],
      [ConnectivityResult.wifi],
      [ConnectivityResult.none, ConnectivityResult.mobile],
    ]) {
      await expectLater(
        requestPublicProgramme(
          request,
          checkConnectivity: () async => transports,
        ),
        throwsA(same(error)),
      );
    }
    await expectLater(
      requestPublicProgramme(
        request,
        checkConnectivity: () async => throw StateError('probe unavailable'),
      ),
      throwsA(same(error)),
    );
  });

  test('timeout is specific and a successful request needs no probe', () async {
    var probes = 0;
    Future<List<ConnectivityResult>> probe() async {
      probes++;
      return [ConnectivityResult.none];
    }

    expect(
      await requestPublicProgramme(() async => 42, checkConnectivity: probe),
      42,
    );
    await expectLater(
      requestPublicProgramme(
        () async => throw TimeoutException('synthetic timeout'),
        checkConnectivity: probe,
      ),
      throwsA(ProgrammeLoadFailure.timeout),
    );
    expect(probes, 0);
  });
}
