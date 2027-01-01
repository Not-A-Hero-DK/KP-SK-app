import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'api_models.dart';
import 'conference_api.dart';
import 'programme_load_failure.dart';

Future<ConferenceApi?> createConferenceApi() async {
  const enabled = bool.fromEnvironment('KP_WEB_LIVE');
  if (!enabled) return null;
  final origin = Uri.parse(web.window.location.origin);
  final localhost = {'localhost', '127.0.0.1', '::1'}.contains(origin.host);
  if (origin.scheme != 'https' && !(localhost && origin.scheme == 'http')) {
    return null;
  }
  return BrowserConferenceApi(origin);
}

/// Uses only the page's origin and the browser's built-in cookie jar. A
/// same-origin deployment must route /api/v1/ and /accounts/ to Django.
class BrowserConferenceApi
    implements CachedProgrammeApi, ProgrammePublicationApi {
  BrowserConferenceApi(this._origin);

  static const _programmePath = '/api/v1/programme/';
  static const _accountPath = '/api/v1/me/';
  static const _loginPath = '/accounts/login/';
  static const _logoutPath = '/accounts/logout/';
  static const _cacheKey = 'kp_sk.public_programme.v2';
  final Uri _origin;
  final _abort = web.AbortController();

  @override
  DateTime? lastProgrammeSavedAt;
  @override
  bool? schedulePublished;

  @override
  String get programmeSource => _origin.origin;

  @override
  Future<List<ProgrammeItem>> loadProgramme() async {
    final response = await requestPublicProgramme(
      () => _request(_programmePath, public: true),
    );
    if (_at(response, _programmePath) &&
        response.status >= 500 &&
        response.status < 600) {
      throw ProgrammeLoadFailure.service;
    }
    _expect(response, _programmePath);
    final items = List<ProgrammeItem>.unmodifiable(
      parseProgramme(jsonDecode(await _body(response)))
          .where((item) => item.approved),
    );
    schedulePublished = switch (response.headers.get(
      'x-kp-schedule-published',
    )) {
      'true' => true,
      'false' => false,
      _ => null,
    };
    try {
      final now = DateTime.now().toUtc();
      web.window.localStorage.setItem(
        _cacheKey,
        jsonEncode({
          'fetchedAt': now.toIso8601String(),
          'schedulePublished': schedulePublished,
          'items': items.map((item) => item.toPublicJson()).toList(),
        }),
      );
      lastProgrammeSavedAt = now;
    } catch (_) {
      // Storage can be disabled or full; do not mask a successful API call.
    }
    return items;
  }

  @override
  Future<PublicProgrammeSnapshot?> loadCachedProgramme() async {
    try {
      final cached = web.window.localStorage.getItem(_cacheKey);
      if (cached == null) return null;
      final data = jsonDecode(cached) as Map<String, dynamic>;
      final items = parseProgramme(data['items']);
      final fetchedAt = DateTime.parse(data['fetchedAt'] as String);
      lastProgrammeSavedAt = fetchedAt;
      schedulePublished = data['schedulePublished'] as bool?;
      return PublicProgrammeSnapshot(
        items,
        fetchedAt,
        schedulePublished: schedulePublished,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<MyKp?> loadAccount() async {
    final response = await _request(_accountPath);
    if (_at(response, _accountPath) &&
        (response.status == 401 || response.status == 403)) {
      return null;
    }
    _expect(response, _accountPath);
    return _account(response);
  }

  @override
  Future<MyKp> signIn(String email, String password) async {
    const path = '$_loginPath?next=$_accountPath';
    final response = await _postWithCsrf(path, {
      'username': email,
      'password': password,
    });
    if (response.ok && !response.redirected && _at(response, _loginPath)) {
      throw const InvalidCredentials();
    }
    _expect(response, _accountPath);
    return _account(response);
  }

  @override
  Future<void> signOut() async {
    final response = await _postWithCsrf(_logoutPath, const {});
    _expect(response, '/');
  }

  Future<MyKp> _account(web.Response response) async =>
      MyKp.fromJson(jsonDecode(await _body(response)) as Map<String, dynamic>);

  Future<web.Response> _postWithCsrf(
    String path,
    Map<String, String> fields,
  ) async {
    // POST with Django's masked token from the existing form, not a stored
    // browser token. The matching CSRF cookie is sent by the browser.
    final form = await _request(_loginPath);
    _expect(form, _loginPath);
    final markup = await _body(form);
    final document = web.DOMParser().parseFromString(markup.toJS, 'text/html');
    final field = document.querySelector('input[name="csrfmiddlewaretoken"]');
    final csrf = field?.getAttribute('value');
    if (csrf == null || csrf.isEmpty) throw StateError('Missing CSRF token.');
    return _request(path, fields: {...fields, 'csrfmiddlewaretoken': csrf});
  }

  Future<web.Response> _request(
    String path, {
    bool public = false,
    Map<String, String>? fields,
  }) {
    // Same-origin mode forbids following a cross-origin redirect. Login and
    // logout use Django's fixed same-origin destinations.
    final url = _origin.resolve(path).toString().toJS;
    final options = web.RequestInit(
      method: fields == null ? 'GET' : 'POST',
      cache: 'no-store',
      mode: 'same-origin',
      credentials: public ? 'omit' : 'same-origin',
      redirect: 'follow',
      signal: _abort.signal,
      body: fields == null ? null : Uri(queryParameters: fields).query.toJS,
    );
    if (fields != null) {
      options.headers = web.Headers()
        ..set('content-type', 'application/x-www-form-urlencoded');
    }
    return web.window
        .fetch(url, options)
        .toDart
        .timeout(const Duration(seconds: 15));
  }

  Future<String> _body(web.Response response) async =>
      (await response.text().toDart.timeout(const Duration(seconds: 15)))
          .toDart;

  bool _at(web.Response response, String path) {
    final url = Uri.tryParse(response.url);
    return url != null &&
        url.hasAuthority &&
        url.origin == _origin.origin &&
        url.path == path;
  }

  void _expect(web.Response response, String path) {
    if (!response.ok || !_at(response, path)) {
      throw StateError('Unexpected My KP response (${response.status}).');
    }
  }

  @override
  void close() => _abort.abort();
}
