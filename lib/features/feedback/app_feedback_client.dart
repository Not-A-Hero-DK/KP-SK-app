import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

enum AppFeedbackPlatform { android, ios, web, linux, macos, windows, fuchsia }

enum AppFeedbackFailure { invalidMessage, notConfirmed, rateLimited }

class AppFeedbackException implements Exception {
  const AppFeedbackException(this.failure);

  final AppFeedbackFailure failure;
}

/// Diagnostics are opt-in. The wire format admits no account or device IDs.
class AppFeedbackDiagnostics {
  const AppFeedbackDiagnostics({
    required this.platform,
    this.version,
    this.build,
  });

  final AppFeedbackPlatform platform;
  final String? version;
  final String? build;

  Map<String, String> toJson() => {
    'platform': platform.name,
    'version': ?version,
    'build': ?build,
  };
}

/// An unset or unsafe endpoint must not enable the form.
Uri? parseAppFeedbackEndpoint(String input, {Uri? browserLocation}) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  // BrowserClient sends same-origin cookies. Keep feedback off the app origin
  // so this optional endpoint cannot receive its MyKP browser session.
  if (browserLocation != null &&
      (browserLocation.scheme == 'https' || browserLocation.scheme == 'http') &&
      browserLocation.host.isNotEmpty &&
      uri.origin == browserLocation.origin) {
    return null;
  }
  return uri;
}

class AppFeedbackClient {
  AppFeedbackClient(
    Uri endpoint, {
    http.Client Function()? createClient,
    this.timeout = const Duration(seconds: 12),
  }) : _endpoint = _validateEndpoint(endpoint),
       _createClient = createClient ?? http.Client.new;

  static const maxMessageLength = 2000;
  static const _schema = 1;
  final Uri _endpoint;
  final http.Client Function() _createClient;
  final Duration timeout;

  static Uri _validateEndpoint(Uri endpoint) {
    if (parseAppFeedbackEndpoint(endpoint.toString()) == null) {
      throw ArgumentError('An HTTPS feedback endpoint is required.');
    }
    return endpoint;
  }

  static bool isValidMessage(String text) {
    final message = text.trim();
    return message.isNotEmpty && message.runes.length <= maxMessageLength;
  }

  /// Only a 204 from the configured endpoint acknowledges acceptance.
  /// No background send, automatic retry or persistent storage is used.
  Future<void> submit(
    String text, {
    AppFeedbackDiagnostics? diagnostics,
  }) async {
    if (!isValidMessage(text)) {
      throw const AppFeedbackException(AppFeedbackFailure.invalidMessage);
    }

    final client = _createClient();
    try {
      final request = http.Request('POST', _endpoint)
        ..followRedirects = false
        ..headers['Content-Type'] = 'application/json; charset=utf-8'
        ..body = jsonEncode({
          'schema': _schema,
          'message': text.trim(),
          if (diagnostics != null) 'diagnostics': diagnostics.toJson(),
        });
      final response = await client.send(request).timeout(timeout);
      if (response.statusCode == 204) return;
      if (response.statusCode == 429) {
        throw const AppFeedbackException(AppFeedbackFailure.rateLimited);
      }
      throw const AppFeedbackException(AppFeedbackFailure.notConfirmed);
    } on http.ClientException {
      throw const AppFeedbackException(AppFeedbackFailure.notConfirmed);
    } on TimeoutException {
      throw const AppFeedbackException(AppFeedbackFailure.notConfirmed);
    } finally {
      client.close();
    }
  }
}
