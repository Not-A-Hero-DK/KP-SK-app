@TestOn('vm')
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/backend/create_conference_api_io.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('kp_sk/development');

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'a standard Android emulator defaults to the forwarded My KP port',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'isAndroidEmulator');
        return true;
      });
      final api = await createConferenceApi();
      addTearDown(() => api?.close());
      expect(api?.programmeSource, 'http://127.0.0.1:8000');
    },
  );

  test('a phone or missing emulator plugin gets no HTTP default', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => false,
    );
    expect(await createConferenceApi(), isNull);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    expect(await createConferenceApi(), isNull);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await createConferenceApi(), isNull);
  });
}
