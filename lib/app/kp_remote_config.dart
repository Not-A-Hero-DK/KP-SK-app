import 'package:firebase_remote_config/firebase_remote_config.dart';

Future<void>? _configured;
Future<bool>? _fetching;

Future<String?> loadKpRemoteConfig(String key) async {
  final remote = FirebaseRemoteConfig.instance;
  await (_configured ??= remote.setConfigSettings(
    RemoteConfigSettings(
      fetchTimeout: const Duration(seconds: 8),
      minimumFetchInterval: const Duration(minutes: 15),
    ),
  ));
  try {
    await (_fetching ??= remote.fetchAndActivate().whenComplete(
      () => _fetching = null,
    ));
  } catch (_) {
    // An already activated template remains usable without the network.
  }
  final value = remote.getString(key);
  return value.isEmpty ? null : value;
}
