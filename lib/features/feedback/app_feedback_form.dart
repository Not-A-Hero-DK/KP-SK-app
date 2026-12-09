import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../app/guide_header_style.dart';
import '../../l10n/generated/app_localizations.dart';
import 'app_feedback_client.dart';

class AppFeedbackEntry extends StatelessWidget {
  const AppFeedbackEntry({super.key});

  static const _endpoint = String.fromEnvironment('KP_FEEDBACK_ENDPOINT');

  @override
  Widget build(BuildContext context) {
    final endpoint = parseAppFeedbackEndpoint(
      _endpoint,
      browserLocation: kIsWeb ? Uri.base : null,
    );
    if (endpoint == null) return const SizedBox.shrink();

    final strings = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OutlinedButton.icon(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) =>
                AppFeedbackPage(client: AppFeedbackClient(endpoint)),
          ),
        ),
        icon: const Icon(Icons.chat_bubble_outline),
        label: Text(strings.appFeedbackFormTitle),
      ),
    );
  }
}

class AppFeedbackPage extends StatefulWidget {
  const AppFeedbackPage({
    super.key,
    required this.client,
    this.loadDiagnostics = _readDiagnostics,
  });

  final AppFeedbackClient client;
  final Future<AppFeedbackDiagnostics> Function() loadDiagnostics;

  @override
  State<AppFeedbackPage> createState() => _AppFeedbackPageState();
}

Future<AppFeedbackDiagnostics> _readDiagnostics() async {
  final platform = kIsWeb
      ? AppFeedbackPlatform.web
      : switch (defaultTargetPlatform) {
          TargetPlatform.android => AppFeedbackPlatform.android,
          TargetPlatform.iOS => AppFeedbackPlatform.ios,
          TargetPlatform.linux => AppFeedbackPlatform.linux,
          TargetPlatform.macOS => AppFeedbackPlatform.macos,
          TargetPlatform.windows => AppFeedbackPlatform.windows,
          TargetPlatform.fuchsia => AppFeedbackPlatform.fuchsia,
        };
  String? version;
  String? build;
  try {
    final info = await PackageInfo.fromPlatform().timeout(
      const Duration(seconds: 2),
    );
    version = info.version.trim();
    build = info.buildNumber.trim();
  } catch (_) {
    // The form is usable without platform build metadata.
  }
  return AppFeedbackDiagnostics(
    platform: platform,
    version: version?.isNotEmpty == true ? version : null,
    build: build?.isNotEmpty == true ? build : null,
  );
}

class _AppFeedbackPageState extends State<AppFeedbackPage> {
  final _form = GlobalKey<FormState>();
  final _message = TextEditingController();
  AppFeedbackDiagnostics? _diagnostics;
  AppFeedbackFailure? _failure;
  bool _includeDiagnostics = false;
  bool _sending = false;
  bool _accepted = false;

  @override
  void initState() {
    super.initState();
    unawaited(_prepareDiagnostics());
  }

  Future<void> _prepareDiagnostics() async {
    try {
      final diagnostics = await widget.loadDiagnostics();
      if (mounted) setState(() => _diagnostics = diagnostics);
    } catch (_) {
      // Unavailable diagnostics must not block sending a message alone.
    }
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending || _accepted || _form.currentState?.validate() != true) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _failure = null;
    });
    try {
      await widget.client.submit(
        _message.text,
        diagnostics: _includeDiagnostics ? _diagnostics : null,
      );
      if (!mounted) return;
      _message.clear();
      setState(() => _accepted = true);
    } on AppFeedbackException catch (error) {
      if (mounted) setState(() => _failure = error.failure);
    } catch (_) {
      if (mounted) {
        setState(() => _failure = AppFeedbackFailure.notConfirmed);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _platformLabel(AppFeedbackPlatform platform) => switch (platform) {
    AppFeedbackPlatform.android => 'Android',
    AppFeedbackPlatform.ios => 'iOS',
    AppFeedbackPlatform.web => 'Web',
    AppFeedbackPlatform.linux => 'Linux',
    AppFeedbackPlatform.macos => 'macOS',
    AppFeedbackPlatform.windows => 'Windows',
    AppFeedbackPlatform.fuchsia => 'Fuchsia',
  };

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final diagnostics = _diagnostics;
    final failure = _failure;
    final description = switch (failure) {
      AppFeedbackFailure.invalidMessage => strings.appFeedbackValidation,
      AppFeedbackFailure.rateLimited => strings.appFeedbackRateLimited,
      AppFeedbackFailure.notConfirmed => strings.appFeedbackNotConfirmed,
      null => null,
    };
    return Scaffold(
      body: Column(
        children: [
          GuidePageHeader(title: strings.appFeedbackFormTitle),
          Expanded(
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      if (_accepted)
                        Semantics(
                          liveRegion: true,
                          child: Text(strings.appFeedbackReceived),
                        )
                      else
                        Form(
                          key: _form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(strings.appFeedbackFormIntro),
                              const SizedBox(height: 16),
                              TextFormField(
                                key: const Key('app-feedback-message'),
                                controller: _message,
                                enabled: !_sending,
                                minLines: 4,
                                maxLines: 8,
                                maxLength: AppFeedbackClient.maxMessageLength,
                                keyboardType: TextInputType.multiline,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                decoration: InputDecoration(
                                  labelText: strings.appFeedbackMessage,
                                  border: const OutlineInputBorder(),
                                ),
                                validator: (value) =>
                                    AppFeedbackClient.isValidMessage(
                                      value ?? '',
                                    )
                                    ? null
                                    : strings.appFeedbackValidation,
                              ),
                              if (diagnostics != null) ...[
                                const SizedBox(height: 8),
                                CheckboxListTile(
                                  key: const Key('app-feedback-diagnostics'),
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  title: Text(
                                    strings.appFeedbackIncludeDetails,
                                  ),
                                  value: _includeDiagnostics,
                                  onChanged: _sending
                                      ? null
                                      : (value) => setState(
                                          () => _includeDiagnostics =
                                              value ?? false,
                                        ),
                                ),
                                Text(strings.appFeedbackDetailsExplanation),
                                Text(
                                  [
                                    _platformLabel(diagnostics.platform),
                                    ?diagnostics.version,
                                    if (diagnostics.build case final build?)
                                      '#$build',
                                  ].join(' · '),
                                ),
                              ],
                              const SizedBox(height: 16),
                              FilledButton(
                                key: const Key('app-feedback-submit'),
                                onPressed: _sending ? null : _submit,
                                child: Text(strings.appFeedbackSubmit),
                              ),
                              if (_sending) ...[
                                const SizedBox(height: 8),
                                const LinearProgressIndicator(),
                              ],
                              if (description != null) ...[
                                const SizedBox(height: 8),
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    description,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.error,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
