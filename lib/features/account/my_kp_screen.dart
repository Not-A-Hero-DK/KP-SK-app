import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/conference_page_header.dart';
import '../../app/edition.dart';
import '../../l10n/generated/app_localizations.dart';
import '../backend/api_models.dart';
import '../backend/conference_api.dart';
import '../programme/programme.dart';
import '../programme/programme_screen.dart';

// The browser link is always the official My KP site, never a build-time API override.
final _myKpWebsite = Uri.https('mykp.knudepunkt27.dk', '/');

class MyKpScreen extends StatefulWidget {
  const MyKpScreen({
    super.key,
    required this.api,
    required this.edition,
    required this.programme,
    required this.active,
    this.onScheduledActivitiesChanged,
  });

  final ConferenceApi api;
  final ConferenceEdition edition;
  final ProgrammeController programme;
  final bool active;
  final ValueChanged<List<ProgrammeItem>>? onScheduledActivitiesChanged;

  @override
  State<MyKpScreen> createState() => _MyKpScreenState();
}

class _MyKpScreenState extends State<MyKpScreen> {
  // Match emoji presentation, not every non-ASCII character or symbol.
  static final _emoji = RegExp(
    // The analyzer does not recognize these Unicode binary properties.
    // ignore: valid_regexps
    r'\p{Emoji_Presentation}|\p{Emoji}\uFE0F|[0-9#*]\uFE0F?\u20E3',
    unicode: true,
  );
  static final _noEmoji = TextInputFormatter.withFunction(
    (previous, next) => _emoji.hasMatch(next.text) ? previous : next,
  );
  static final _emailSyntax = RegExp(
    r"""^[\p{L}\p{M}\p{N}!#$%&'*+/=?^_{|}~\x60-]+"""
    r"""(?:\.[\p{L}\p{M}\p{N}!#$%&'*+/=?^_{|}~\x60-]+)*@"""
    r'(?:[\p{L}\p{N}](?:[\p{L}\p{M}\p{N}-]{0,61}[\p{L}\p{M}\p{N}])?\.)+'
    r'[\p{L}\p{N}](?:[\p{L}\p{M}\p{N}-]{0,61}[\p{L}\p{M}\p{N}])?$',
    unicode: true,
  );

  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  MyKp? _account;
  DateTime? _lastUpdatedAt;
  bool _busy = false;
  bool _signingIn = false;
  bool _showPassword = false;
  bool _canRetryRefresh = false;
  String Function(AppLocalizations)? _error;
  bool _sessionExpired = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) _refresh();
  }

  @override
  void didUpdateWidget(MyKpScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _refresh();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _refresh() => _updateAccount(
    widget.api.loadAccount,
    (strings) => strings.accountLoadError,
    retryRefresh: true,
  );

  Future<void> _signIn() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _signingIn = true);
    try {
      await _updateAccount(
        () => widget.api.signIn(_email.text.trim(), _password.text),
        (strings) => strings.signInError,
      );
      if (mounted && _account != null) {
        TextInput.finishAutofillContext();
        _email.clear();
        _password.clear();
      }
    } finally {
      if (mounted) {
        setState(() {
          _signingIn = false;
          _showPassword = false;
        });
      }
    }
  }

  Future<void> _openWebsite() async {
    try {
      if (await launchUrl(
        _myKpWebsite,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      )) {
        return;
      }
    } catch (_) {
      // The device may not be able to open a browser.
    }
    if (!mounted) return;
    final strings = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(strings.guideOpenLinkFailed)));
  }

  Future<void> _signOut() => _updateAccount(() async {
    await widget.api.signOut();
    return null;
  }, (strings) => strings.signOutError);

  Future<void> _updateAccount(
    Future<MyKp?> Function() operation,
    String Function(AppLocalizations) errorMessage, {
    bool retryRefresh = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _canRetryRefresh = false;
      if (_signingIn || !retryRefresh) _sessionExpired = false;
    });
    try {
      final account = await operation();
      if (mounted) {
        setState(() {
          if (retryRefresh && _account != null && account == null) {
            _sessionExpired = true;
          }
          if (account != null) _sessionExpired = false;
          _account = account;
          _lastUpdatedAt = account == null ? null : DateTime.now();
        });
        widget.onScheduledActivitiesChanged?.call(
          account?.scheduledActivities ?? const [],
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _canRetryRefresh = retryRefresh;
        _error = switch (error) {
          InvalidCredentials() => (strings) => strings.invalidCredentials,
          AccountApiUnavailable() => (strings) => strings.accountApiNotReady,
          TimeoutException() => (strings) => strings.kpRequestTimedOut,
          _ => errorMessage,
        };
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final account = _account;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _accountHeader(strings, account)),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                account == null ? 16 : 24,
                16,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_busy && !_signingIn) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(strings.accountRefreshing),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_sessionExpired) ...[
                    _AccountNotice(
                      icon: Icons.schedule_outlined,
                      title: strings.kpSessionExpired,
                      message: strings.kpSessionExpiredBody,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_error case final error?) ...[
                    _AccountNotice(
                      icon: _canRetryRefresh
                          ? Icons.cloud_off_outlined
                          : Icons.error_outline,
                      title: error(strings),
                      message: _canRetryRefresh && account != null
                          ? strings.kpSavedAccountShown
                          : null,
                      quiet: _canRetryRefresh && account != null,
                      retry: _canRetryRefresh ? _refresh : null,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (account == null) ...[
                    Text(
                      strings.signInCredentials,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    AutofillGroup(
                      onDisposeAction: AutofillContextAction.cancel,
                      child: Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _email,
                              enabled: !_busy,
                              keyboardType: TextInputType.emailAddress,
                              inputFormatters: [_noEmoji],
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.username],
                              autocorrect: false,
                              decoration: InputDecoration(
                                labelText: strings.email,
                                errorMaxLines: 3,
                                floatingLabelBehavior:
                                    FloatingLabelBehavior.always,
                                filled: true,
                                fillColor: _paper(theme),
                                border: const OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final email = value?.trim() ?? '';
                                if (email.isEmpty) return strings.enterEmail;
                                if (!_emailSyntax.hasMatch(email) ||
                                    _emoji.hasMatch(email)) {
                                  return strings.invalidSignInEmail;
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _password,
                              enabled: !_busy,
                              obscureText: !_showPassword,
                              enableIMEPersonalizedLearning: false,
                              enableSuggestions: false,
                              autocorrect: false,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _signIn(),
                              decoration: InputDecoration(
                                labelText: strings.password,
                                errorMaxLines: 3,
                                floatingLabelBehavior:
                                    FloatingLabelBehavior.always,
                                filled: true,
                                fillColor: _paper(theme),
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  tooltip: _showPassword
                                      ? strings.hidePassword
                                      : strings.showPassword,
                                  onPressed: _busy
                                      ? null
                                      : () => setState(
                                          () => _showPassword = !_showPassword,
                                        ),
                                  icon: Icon(
                                    _showPassword
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                  ),
                                ),
                              ),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return strings.enterPassword;
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              key: const Key('my-kp-sign-in'),
                              onPressed: _busy ? null : _signIn,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: _signingIn
                                  ? Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const SizedBox.square(
                                          dimension: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(strings.accountSigningIn),
                                        ),
                                      ],
                                    )
                                  : Text(strings.signIn),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (account != null) ...[
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final profile = account.profile;
                        final identity = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (profile.displayName.isNotEmpty)
                              Text(
                                profile.displayName,
                                style: theme.textTheme.titleMedium,
                              ),
                            Text(
                              profile.email,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        );
                        final signOut = OutlinedButton(
                          onPressed: _busy ? null : _signOut,
                          child: Text(strings.signOut),
                        );
                        if (constraints.maxWidth < 300 ||
                            MediaQuery.textScalerOf(context).scale(14) >= 20) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              identity,
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: signOut,
                              ),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: identity),
                            const SizedBox(width: 12),
                            signOut,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    _AccountSection(
                      title: strings.organisedProgramme,
                      empty: strings.noOrganisedProgramme,
                      children: [
                        for (final item in account.programmeItems)
                          _organisedItem(item),
                      ],
                    ),
                    _purchases(
                      strings.tickets,
                      strings.noTickets,
                      account.tickets,
                    ),
                    _purchases(
                      strings.addons,
                      strings.noAddons,
                      account.addons,
                    ),
                    _AccountSection(
                      title: strings.registeredSessions,
                      empty: strings.noRegisteredSessions,
                      children: [
                        for (final (item, session) in _registeredSessions(
                          account,
                        ))
                          _registeredSessionTile(item, session),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (account == null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 28),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: TextButton.icon(
                    key: const Key('my-kp-browser-website'),
                    onPressed: _openWebsite,
                    icon: const Icon(Icons.open_in_new),
                    label: Text(
                      strings.signInBrowser,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            )
          else
            const SliverPadding(padding: EdgeInsets.only(bottom: 28)),
        ],
      ),
    );
  }

  Widget _accountHeader(AppLocalizations strings, MyKp? account) {
    final brand = widget.edition.brand;
    if (account == null) {
      return ConferencePageHeader(title: strings.signIn, brand: brand);
    }
    return ConferencePageHeader(
      brand: brand,
      title: strings.myKp,
      stackTrailing: MediaQuery.textScalerOf(context).scale(14) >= 20,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: ConferenceUpdateStamp(
              updatedAt: _lastUpdatedAt,
              color: brand.white,
            ),
          ),
          IconButton(
            tooltip: strings.refreshAccount,
            onPressed: _busy ? null : _refresh,
            style: IconButton.styleFrom(foregroundColor: brand.white),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }

  List<(ProgrammeItem, ProgrammeSession)> _registeredSessions(MyKp account) => [
    for (final item in account.scheduledActivities)
      for (final session in item.sessions) (item, session),
  ]..sort((a, b) => a.$2.start.compareTo(b.$2.start));

  Widget _registeredSessionTile(ProgrammeItem item, ProgrammeSession session) {
    final locale = AppLocalizations.of(context)!.localeName;
    final start = session.localStart ?? widget.edition.eventTime(session.start);
    final stop = session.localEnd ?? widget.edition.eventTime(session.end);
    final time = DateFormat.Hm(locale);
    return ListTile(
      leading: const Icon(Icons.event_available_outlined),
      title: Text(item.name),
      subtitle: Text(
        [
          DateFormat.MMMEd(locale).format(start),
          '${time.format(start)}–${time.format(stop)}',
          if (session.location.isNotEmpty) session.location,
        ].join(' · '),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => openActivityDetails(
        context,
        Activity.fromProgrammeItem(item, widget.api.programmeSource),
        widget.edition,
        widget.programme,
      ),
    );
  }

  Widget _organisedItem(ProgrammeItem item) {
    final strings = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: widget.programme,
      builder: (context, child) {
        final activity = item.approved
            ? widget.programme.activities
                  .where((activity) => activity.programmeItem.id == item.id)
                  .firstOrNull
            : null;
        final theme = Theme.of(context);
        final firstSession = activity?.sessions.firstOrNull;
        var summary = item.format.name;
        if (firstSession != null) {
          final start =
              firstSession.localStart ??
              widget.edition.eventTime(firstSession.start);
          final locale = strings.localeName;
          summary =
              '$summary · ${DateFormat.MMMEd(locale).format(start)} '
              '${DateFormat.Hm(locale).format(start)}';
        }
        return InkWell(
          onTap: activity == null
              ? null
              : () => openActivityDetails(
                  context,
                  activity,
                  widget.edition,
                  widget.programme,
                ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!item.approved) ...[
                        _StatusTag(
                          label: strings.pendingApproval,
                          confirmed: false,
                        ),
                        const SizedBox(height: 4),
                      ],
                      Text(item.name, style: theme.textTheme.titleMedium),
                      Text(summary, style: _secondaryText(theme)),
                    ],
                  ),
                ),
                if (activity != null) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _purchases(String title, String empty, List<Purchase> purchases) {
    final strings = AppLocalizations.of(context)!;
    return _AccountSection(
      title: title,
      empty: empty,
      children: [for (final item in purchases) _purchaseTile(item, strings)],
    );
  }

  Widget _purchaseTile(Purchase item, AppLocalizations strings) {
    final theme = Theme.of(context);
    final participant = item.participantName;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item.name,
            semanticsLabel: item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, constraints) {
              final status = _StatusTag(
                label: participant == null
                    ? strings.unassignedPurchase
                    : strings.kpPaidPurchase,
                confirmed: participant != null,
              );
              if (participant == null) {
                return Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: status,
                );
              }
              final name = Text(participant, style: _secondaryText(theme));
              if (MediaQuery.textScalerOf(context).scale(14) > 21 ||
                  constraints.maxWidth < 175) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    name,
                    const SizedBox(height: 4),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: status,
                    ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: name),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * .5,
                    ),
                    child: status,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

Color _paper(ThemeData theme) => theme.brightness == Brightness.dark
    ? theme.colorScheme.surfaceContainerLow
    : theme.colorScheme.surfaceContainerLowest;

TextStyle? _secondaryText(ThemeData theme) => theme.textTheme.bodyMedium
    ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

class _AccountSurface extends StatelessWidget {
  const _AccountSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: _paper(theme),
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: child,
    );
  }
}

class _StatusTag extends StatelessWidget {
  const _StatusTag({required this.label, required this.confirmed});

  final String label;
  final bool confirmed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final colorBlind =
        theme.extension<ConferenceAppearance>()?.colourBlind ?? false;
    final (background, foreground) = confirmed && !colorBlind
        ? (
            dark ? const Color(0xff204d37) : const Color(0xffd5ecdc),
            dark ? const Color(0xffb7e7c7) : const Color(0xff15442e),
          )
        : confirmed
        ? (scheme.primaryContainer, scheme.onPrimaryContainer)
        : (scheme.surfaceContainerHigh, scheme.onSurfaceVariant);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(color: foreground),
        ),
      ),
    );
  }
}

class _AccountNotice extends StatelessWidget {
  const _AccountNotice({
    required this.icon,
    required this.title,
    this.message,
    this.retry,
    this.quiet = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final VoidCallback? retry;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warning = icon == Icons.schedule_outlined;
    final (background, foreground) = quiet
        ? (theme.colorScheme.surfaceContainerLow, theme.colorScheme.onSurface)
        : warning
        ? theme.brightness == Brightness.dark
              ? (const Color(0xff574016), const Color(0xffffdf9b))
              : (const Color(0xffffe5b3), const Color(0xff442d01))
        : (
            theme.colorScheme.errorContainer,
            theme.colorScheme.onErrorContainer,
          );
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: foreground),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: foreground,
                      ),
                    ),
                    if (message case final description?) ...[
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: foreground,
                        ),
                      ),
                    ],
                    if (retry case final callback?)
                      TextButton(
                        onPressed: callback,
                        style: TextButton.styleFrom(
                          foregroundColor: foreground,
                        ),
                        child: Text(AppLocalizations.of(context)!.retry),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountSection extends StatelessWidget {
  const _AccountSection({
    required this.title,
    required this.empty,
    required this.children,
  });

  final String title;
  final String empty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 8),
          _AccountSurface(
            child: children.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        empty,
                        style: _secondaryText(Theme.of(context)),
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (var index = 0; index < children.length; index++) ...[
                        if (index != 0) const Divider(height: 1),
                        children[index],
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
