import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

/// Plain text only. Use a new ID only for a genuinely new announcement.
class TodayAnnouncement {
  const TodayAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    this.expiresAt,
    this.translations = const {},
  });

  final String id;
  final String title;
  final String body;
  final DateTime? expiresAt;
  final Map<String, ({String title, String body})> translations;

  String titleFor(String language) => translations[language]?.title ?? title;
  String bodyFor(String language) => translations[language]?.body ?? body;
}

abstract interface class TodayAnnouncementCache {
  Future<String?> read();
  Future<void> write(String value);
}

Uri? todayAnnouncementsEndpoint(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  if (uri.scheme == 'https') return uri;
  if (kDebugMode &&
      uri.scheme == 'http' &&
      const {'localhost', '127.0.0.1', '10.0.2.2'}.contains(uri.host)) {
    return uri;
  }
  return null;
}

String todayAnnouncementsCacheId(Uri endpoint) => sha256
    .convert(utf8.encode(endpoint.toString()))
    .toString()
    .substring(0, 20);

class TodayAnnouncementsController
    extends ValueNotifier<List<TodayAnnouncement>>
    with WidgetsBindingObserver {
  TodayAnnouncementsController({
    this.endpoint,
    this.loadRemoteConfig,
    required this.cache,
    required this.client,
    this.clock = DateTime.now,
  }) : super(const []);

  static const _byteLimit = 64 * 1024;
  static const _timeout = Duration(seconds: 10);
  static final _idPattern = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_-]{0,62}$');

  final Uri? endpoint;
  final Future<String?> Function()? loadRemoteConfig;
  final TodayAnnouncementCache cache;
  final http.Client client;
  final DateTime Function() clock;
  Timer? _timer;
  Future<void>? _pending;
  bool _cacheRead = false;
  bool _disposed = false;
  List<TodayAnnouncement> _items = const [];

  void start() {
    if (_timer != null) return;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(minutes: 5), (timer) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        unawaited(refresh());
      }
    });
    unawaited(refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  Future<void> refresh() {
    if (_disposed) return Future.value();
    return _pending ??= _load().whenComplete(() {
      _pending = null;
    });
  }

  Future<void> _load() async {
    if (!_cacheRead) {
      _cacheRead = true;
      try {
        final lastGood = await cache.read();
        if (lastGood != null) _items = _decode(lastGood);
      } catch (_) {
        // A missing, old or corrupt cache must not block Today.
      }
    }
    if (_disposed) return;
    _showActive();
    if (loadRemoteConfig case final load?) {
      try {
        final raw = await load().timeout(_timeout);
        if (raw != null && raw.isNotEmpty) {
          await _accept(raw);
          return;
        }
      } catch (_) {
        // Fall back to the existing endpoint / last-valid cache.
      }
    }
    final url = endpoint;
    if (url == null || _disposed) return;
    try {
      final response = await client
          .send(http.Request('GET', url))
          .timeout(_timeout);
      if (response.statusCode != 200) {
        // Cancel the response body instead of retaining a failed connection.
        await response.stream.listen(null).cancel();
        return;
      }
      final bytes = await _boundedBody(response.stream).timeout(_timeout);
      await _accept(utf8.decode(bytes));
    } catch (_) {
      // Keep the last valid announcements when offline or when a draft is invalid.
    }
  }

  Future<void> _accept(String raw) async {
    final updated = _decode(raw);
    if (_disposed) return;
    _items = updated;
    _showActive();
    try {
      await cache.write(raw);
    } catch (_) {
      // The current list still works if disk storage is unavailable.
    }
  }

  static Future<List<int>> _boundedBody(Stream<List<int>> body) async {
    final bytes = <int>[];
    await for (final chunk in body.timeout(_timeout)) {
      if (bytes.length + chunk.length > _byteLimit) {
        throw const FormatException('Announcement feed exceeds size limit.');
      }
      bytes.addAll(chunk);
    }
    return bytes;
  }

  static List<TodayAnnouncement> _decode(String raw) {
    if (raw.length > _byteLimit) throw const FormatException('Feed too large.');
    final json = jsonDecode(raw);
    if (json is! Map<String, dynamic> ||
        json['version'] != 1 ||
        json['announcements'] is! List) {
      throw const FormatException('Unexpected announcement format.');
    }
    final entries = json['announcements'] as List;
    if (entries.length > 12) {
      throw const FormatException('Too many announcements.');
    }
    final ids = <String>{};
    return entries
        .map((entry) {
          if (entry is! Map<String, dynamic>) {
            throw const FormatException('Announcement must be an object.');
          }
          final id = entry['id'];
          final title = entry['title'];
          final body = entry['body'];
          final rawExpiry = entry['expiresAt'];
          final expiry = rawExpiry is String
              ? DateTime.tryParse(rawExpiry)
              : null;
          if (id is! String ||
              !_idPattern.hasMatch(id) ||
              !ids.add(id) ||
              title is! String ||
              title.trim().isEmpty ||
              title.length > 120 ||
              body is! String ||
              body.trim().isEmpty ||
              body.length > 1200 ||
              (rawExpiry != null && (expiry == null || !expiry.isUtc))) {
            throw const FormatException('Invalid announcement fields.');
          }
          return TodayAnnouncement(
            id: id,
            title: title.trim(),
            body: body.trim(),
            expiresAt: expiry,
            translations: _translations(entry['translations']),
          );
        })
        .toList(growable: false);
  }

  static Map<String, ({String title, String body})> _translations(Object? raw) {
    if (raw == null) return const {};
    if (raw is! Map<String, dynamic> || raw.length > 12) {
      throw const FormatException('Invalid announcement translations.');
    }
    final result = <String, ({String title, String body})>{};
    for (final entry in raw.entries) {
      if (entry.value
          case {'title': final String title, 'body': final String body}
          when RegExp(r'^[a-z]{2,3}$').hasMatch(entry.key) &&
              title.trim().isNotEmpty &&
              title.length <= 120 &&
              body.trim().isNotEmpty &&
              body.length <= 1200) {
        result[entry.key] = (title: title.trim(), body: body.trim());
      } else {
        throw const FormatException('Invalid translated news fields.');
      }
    }
    return Map.unmodifiable(result);
  }

  void _showActive() {
    final now = clock();
    final active = _items
        .where((item) => item.expiresAt == null || item.expiresAt!.isAfter(now))
        .toList(growable: false);
    if (!listEquals(value, active)) value = List.unmodifiable(active);
  }

  @override
  void dispose() {
    _disposed = true;
    if (_timer != null) WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    client.close();
    super.dispose();
  }
}
