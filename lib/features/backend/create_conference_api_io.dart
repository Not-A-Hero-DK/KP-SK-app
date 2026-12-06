import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'conference_api.dart';
import 'native_conference_api.dart';
import 'public_programme_file_cache.dart';

Future<ConferenceApi?> createConferenceApi() async {
  const hasConfiguredUrl = bool.hasEnvironment('KP_API_URL');
  const configuredUrl = String.fromEnvironment('KP_API_URL');
  final effectiveUrl = hasConfiguredUrl
      ? configuredUrl
      : await _defaultAndroidEmulatorUrl();
  if (effectiveUrl.isEmpty) return null;
  final url = Uri.parse(effectiveUrl);
  if (!kDebugMode && url.scheme != 'https') {
    throw ArgumentError('KP_API_URL must use HTTPS outside debug builds.');
  }
  return NativeConferenceApi(
    url,
    _PlatformSessionStore(url.origin),
    programmeCache: PublicProgrammeFileCache(),
  );
}

Future<String> _defaultAndroidEmulatorUrl() async {
  if (!kDebugMode || defaultTargetPlatform != TargetPlatform.android) return '';
  const channel = MethodChannel('kp_sk/development');
  try {
    final emulator = await channel.invokeMethod<bool>('isAndroidEmulator');
    // ADB maps this emulator-only loopback port to Django on the host.
    return emulator == true ? 'http://127.0.0.1:8000' : '';
  } on MissingPluginException {
    return '';
  } on PlatformException {
    return '';
  }
}

class _PlatformSessionStore implements SessionStore {
  const _PlatformSessionStore(this.origin);

  static const _channel = MethodChannel('kp_sk/session');
  final String origin;

  @override
  Future<String?> read() =>
      _channel.invokeMethod<String>('read', {'origin': origin});

  @override
  Future<void> write(String? cookie) => _channel.invokeMethod<void>('write', {
    'origin': origin,
    'cookie': cookie,
  });
}
