import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'api_models.dart';
import 'conference_api.dart';
import 'programme_load_failure.dart';
import 'public_programme_file_cache.dart';

abstract interface class SessionStore {
  Future<String?> read();
  Future<void> write(String? cookie);
}

class NativeConferenceApi
    implements CachedProgrammeApi, ProgrammePublicationApi {
  NativeConferenceApi(this.baseUrl, this._store, {this.programmeCache}) {
    if (!baseUrl.hasAuthority ||
        baseUrl.host.isEmpty ||
        !{'https', 'http'}.contains(baseUrl.scheme) ||
        baseUrl.userInfo.isNotEmpty ||
        baseUrl.hasQuery ||
        baseUrl.hasFragment ||
        (baseUrl.path.isNotEmpty && baseUrl.path != '/')) {
      throw ArgumentError('The backend URL must be an HTTP(S) origin.');
    }
  }

  static const _programmePath = '/api/v1/programme/';
  static const _accountPath = '/api/v1/me/';
  static const _loginPath = '/accounts/login/?next=/api/v1/me/';
  static const _mobileLoginPath = '/accounts/mobile-login/';
  static const _logoutPath = '/accounts/logout/';
  static const _sessionName = 'sessionid';
  static const _csrfName = 'csrftoken';
  static const _timeout = Duration(seconds: 15);

  final Uri baseUrl;
  final SessionStore _store;
  final PublicProgrammeFileCache? programmeCache;
  DateTime? _lastProgrammeSavedAt;
  bool? _schedulePublished;
  @override
  bool? get schedulePublished => _schedulePublished;
  @override
  DateTime? get lastProgrammeSavedAt => _lastProgrammeSavedAt;
  final _client = HttpClient()..connectionTimeout = _timeout;
  final _cookies = <String, Cookie>{};
  Future<void>? _restoring;

  @override
  String get programmeSource => baseUrl.origin;

  @override
  Future<List<ProgrammeItem>> loadProgramme() async {
    final response = await requestPublicProgramme(
      () => _request(_programmePath, authenticated: false),
    );
    if (response.status >= 500 && response.status < 600) {
      throw ProgrammeLoadFailure.service;
    }
    _expect(response, HttpStatus.ok);
    final items = List<ProgrammeItem>.unmodifiable(
      parseProgramme(jsonDecode(response.body)).where((item) => item.approved),
    );
    _schedulePublished = switch (response.schedulePublication) {
      'true' => true,
      'false' => false,
      _ => null,
    };
    try {
      if (programmeCache case final cache?) {
        final savedAt = DateTime.now().toUtc();
        await cache.write(
          programmeSource,
          PublicProgrammeSnapshot(
            items,
            savedAt,
            schedulePublished: _schedulePublished,
          ),
        );
        _lastProgrammeSavedAt = savedAt;
      }
    } on Exception {
      // An unavailable cache must not mask a successful online refresh.
    }
    return items;
  }

  @override
  Future<PublicProgrammeSnapshot?> loadCachedProgramme() async {
    try {
      final snapshot = await programmeCache?.read(programmeSource);
      _lastProgrammeSavedAt = snapshot?.fetchedAt;
      _schedulePublished = snapshot?.schedulePublished;
      return snapshot;
    } on Exception {
      return null;
    } on TypeError {
      // An obsolete or malformed local file is not a startup blocker.
      return null;
    }
  }

  @override
  Future<MyKp?> loadAccount() async {
    await (_restoring ??= _restore());
    return _loadAccount();
  }

  Future<void> _restore() async {
    try {
      final saved = await _store.read();
      if (saved != null) {
        final cookie = Cookie.fromSetCookieValue(saved);
        if (cookie.name == _sessionName && !_expired(cookie)) {
          _cookies[_sessionName] = cookie;
        } else {
          await _store.write(null);
        }
      }
    } catch (_) {
      _restoring = null;
      rethrow;
    }
  }

  Future<MyKp?> _loadAccount() async {
    final response = await _request(_accountPath);
    if (response.status == HttpStatus.notFound ||
        response.status == HttpStatus.gone) {
      return null;
    }
    if (response.status == HttpStatus.forbidden) {
      await _clearSession();
      return null;
    }
    _expect(response, HttpStatus.ok);
    return MyKp.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  @override
  Future<MyKp> signIn(String email, String password) async {
    await (_restoring ??= _restore());
    // Before sending credentials, check whether this deployment has the app API.
    // The existing website login alone is not sufficient to sign into the app.
    final availability = await _request(_accountPath, authenticated: false);
    if (availability.status == HttpStatus.notFound ||
        availability.status == HttpStatus.gone) {
      throw const AccountApiUnavailable();
    }
    if (availability.status != HttpStatus.unauthorized &&
        availability.status != HttpStatus.forbidden) {
      _expect(availability, HttpStatus.ok);
    }
    final fields = {'username': email, 'password': password};
    var response = await _postWithCsrf(
      _mobileLoginPath,
      fields,
      refreshToken: true,
    );
    // The existing login remains available until the new backend is deployed.
    if (response.status == HttpStatus.notFound) {
      response = await _postWithCsrf(_loginPath, fields, refreshToken: true);
    }
    if (response.status == HttpStatus.ok) throw const InvalidCredentials();
    _expect(response, HttpStatus.found);
    if (response.location != _accountPath ||
        !_cookies.containsKey(_sessionName)) {
      throw const HttpException('Unexpected sign-in response.');
    }
    // Do not retain a session until the backend confirms it serves an account.
    try {
      final account = await _loadAccount();
      if (account == null) throw const HttpException('Sign-in expired.');
      await _saveSession();
      return account;
    } catch (_) {
      await _clearSession();
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    await (_restoring ??= _restore());
    final response = await _postWithCsrf(_logoutPath, const {});
    _expect(response, HttpStatus.found);
    if (response.location != '/') {
      throw const HttpException('Unexpected sign-out response.');
    }
    await _clearSession();
  }

  Future<void> _saveSession() async {
    final cookie = _cookies[_sessionName]!;
    // Persist only cookies intended to survive a browser restart. Resolve
    // Max-Age once so restoring the cookie never extends its lifetime.
    if (cookie.maxAge case final seconds?) {
      cookie.expires = DateTime.now().toUtc().add(Duration(seconds: seconds));
      cookie.maxAge = null;
    }
    await _store.write(cookie.expires == null ? null : cookie.toString());
  }

  Future<void> _clearSession() async {
    _cookies.clear();
    await _store.write(null);
  }

  Future<_ApiResponse> _postWithCsrf(
    String path,
    Map<String, String> fields, {
    bool refreshToken = false,
  }) async {
    if (refreshToken || !_cookies.containsKey(_csrfName)) await _readCsrf();
    var response = await _post(path, fields);
    if (response.status == HttpStatus.forbidden) {
      await _readCsrf();
      response = await _post(path, fields);
    }
    return response;
  }

  Future<void> _readCsrf() async {
    _cookies.remove(_csrfName);
    _expect(await _request(_loginPath), HttpStatus.ok);
    if (!_cookies.containsKey(_csrfName)) {
      throw const HttpException('Missing CSRF cookie.');
    }
  }

  Future<_ApiResponse> _post(String path, Map<String, String> fields) =>
      _request(
        path,
        fields: {...fields, 'csrfmiddlewaretoken': _cookies[_csrfName]!.value},
      );

  Future<_ApiResponse> _request(
    String path, {
    Map<String, String>? fields,
    bool authenticated = true,
  }) async {
    final request = await _client
        .openUrl(fields == null ? 'GET' : 'POST', baseUrl.resolve(path))
        .timeout(_timeout);
    request.followRedirects = false;
    if (authenticated) {
      _cookies.removeWhere((_, cookie) => _expired(cookie));
      request.cookies.addAll(
        _cookies.values.where(
          (cookie) => !cookie.secure || baseUrl.scheme == 'https',
        ),
      );
    }
    if (fields != null) {
      request.headers.set('Origin', baseUrl.origin);
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
      );
      final body = utf8.encode(Uri(queryParameters: fields).query);
      request.contentLength = body.length;
      request.add(body);
    }
    final response = await request.close().timeout(
      _timeout,
      onTimeout: () {
        request.abort();
        throw TimeoutException('Backend request timed out.', _timeout);
      },
    );
    if (authenticated) {
      for (final cookie in response.cookies) {
        if (cookie.name != _sessionName && cookie.name != _csrfName) continue;
        if (_expired(cookie)) {
          _cookies.remove(cookie.name);
        } else {
          _cookies[cookie.name] = cookie;
        }
      }
    }
    final body = await utf8.decoder.bind(response.timeout(_timeout)).join();
    return _ApiResponse(
      response.statusCode,
      response.headers.value('location'),
      body,
      response.headers.value('x-kp-schedule-published'),
    );
  }

  static bool _expired(Cookie cookie) =>
      (cookie.maxAge != null && cookie.maxAge! <= 0) ||
      (cookie.expires != null && !cookie.expires!.isAfter(DateTime.now()));

  static void _expect(_ApiResponse response, int status) {
    if (response.status != status) {
      throw HttpException('Unexpected backend status ${response.status}.');
    }
  }

  @override
  void close() => _client.close(force: true);
}

class _ApiResponse {
  const _ApiResponse(
    this.status,
    this.location,
    this.body,
    this.schedulePublication,
  );

  final int status;
  final String? location;
  final String body;
  final String? schedulePublication;
}
