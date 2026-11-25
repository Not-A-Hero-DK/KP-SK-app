import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import '../features/programme/programme.dart';
import '../features/programme/programme_screen.dart';
import '../l10n/generated/app_localizations.dart';
import 'edition.dart';

// Add locales here once their catalogues are reviewed for release.
const _defaultLocale = Locale('en');
const _releasedLocales = [_defaultLocale];

class ConferenceApp extends StatefulWidget {
  const ConferenceApp({
    super.key,
    required this.store,
    this.edition = ConferenceEdition.kp2027,
    this.loadProgramme = loadPreviewProgramme,
  });

  final SavedActivitiesStore store;
  final ConferenceEdition edition;
  final Future<List<Activity>> Function() loadProgramme;

  @override
  State<ConferenceApp> createState() => _ConferenceAppState();
}

class _ConferenceAppState extends State<ConferenceApp> {
  late Future<void> _initialization;
  ProgrammeController? _controller;

  @override
  void initState() {
    super.initState();
    _initialization = _initialize();
  }

  Future<void> _initialize() async {
    final activities = await widget.loadProgramme();
    final saved = await widget.store.read();
    if (mounted) {
      _controller = ProgrammeController(activities, widget.store, saved);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      theme: widget.edition.theme(Brightness.light),
      darkTheme: widget.edition.theme(Brightness.dark),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      locale: _defaultLocale,
      supportedLocales: _releasedLocales,
      home: FutureBuilder(
        future: _initialization,
        builder: (context, snapshot) {
          final strings = AppLocalizations.of(context)!;
          if (_controller case final controller?) {
            return _ConferenceShell(
              edition: widget.edition,
              controller: controller,
            );
          }
          if (snapshot.hasError) {
            return Scaffold(
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(strings.loadError, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () =>
                              setState(() => _initialization = _initialize()),
                          child: Text(strings.retry),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
          return Scaffold(
            body: Center(
              child: CircularProgressIndicator(semanticsLabel: strings.loading),
            ),
          );
        },
      ),
    );
  }
}

enum _Destination { today, programme, myKp, book, info }

class _ConferenceShell extends StatefulWidget {
  const _ConferenceShell({required this.edition, required this.controller});

  final ConferenceEdition edition;
  final ProgrammeController controller;

  @override
  State<_ConferenceShell> createState() => _ConferenceShellState();
}

class _ConferenceShellState extends State<_ConferenceShell> {
  _Destination _destination = _Destination.today;
  bool _savedOnly = false;
  int _filterReset = 0;

  void _openProgramme({required bool savedOnly}) {
    setState(() {
      _destination = _Destination.programme;
      _savedOnly = savedOnly;
      _filterReset++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final edition = widget.edition;
    final labels = [
      strings.today,
      strings.programme,
      strings.myKp,
      strings.book,
      strings.info,
    ];
    const icons = [
      Icons.today_outlined,
      Icons.calendar_month_outlined,
      Icons.person_outline_rounded,
      Icons.menu_book_rounded,
      Icons.info_outline_rounded,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${strings.appTitle}  ${edition.year}',
          style: theme.textTheme.titleLarge,
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: IndexedStack(
              index: _destination.index,
              children: [
                _TodayPage(
                  edition: edition,
                  onProgramme: () => _openProgramme(savedOnly: false),
                ),
                ProgrammeScreen(
                  key: ValueKey(_filterReset),
                  edition: edition,
                  controller: widget.controller,
                  savedOnly: _savedOnly,
                  onViewChanged: (value) => setState(() => _savedOnly = value),
                ),
                _GuidePage(
                  title: strings.myKp,
                  children: [
                    Text(strings.myKpIntro, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 16),
                    FilledButton.tonalIcon(
                      onPressed: () => _openProgramme(savedOnly: true),
                      icon: const Icon(Icons.star_outline_rounded),
                      label: Text(strings.mySchedule),
                    ),
                    const SizedBox(height: 28),
                    _GuideSection(
                      title: strings.stayAndOrders,
                      body: strings.stayAndOrdersPending,
                    ),
                  ],
                ),
                _GuidePage(
                  title: strings.bookTitle,
                  children: [
                    _GuideSection(
                      icon: Icons.auto_stories_outlined,
                      body: strings.bookPending,
                    ),
                  ],
                ),
                _GuidePage(
                  title: strings.editionGuide,
                  children: [
                    _GuideSection(
                      icon: Icons.place_outlined,
                      title: strings.venueName,
                      body: strings.venueAddress,
                    ),
                    _GuideSection(
                      title: strings.firstEvent,
                      body: strings.weekVenue,
                    ),
                    _GuideSection(
                      title: strings.credits,
                      body: strings.developmentCredit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _destination.index,
        labelBehavior: MediaQuery.textScalerOf(context).scale(14) > 17
            ? NavigationDestinationLabelBehavior.onlyShowSelected
            : NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (index) =>
            setState(() => _destination = _Destination.values[index]),
        destinations: [
          for (var index = 0; index < labels.length; index++)
            NavigationDestination(
              icon: Icon(icons[index]),
              label: labels[index],
            ),
        ],
      ),
    );
  }
}

class _TodayPage extends StatelessWidget {
  const _TodayPage({required this.edition, required this.onProgramme});

  final ConferenceEdition edition;
  final VoidCallback onProgramme;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: ColoredBox(
            color: const Color(0xff252523),
            child: CustomPaint(
              painter: _OrbitPainter(edition.knudepunktAccent),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 26, 24, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.edition,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: const Color(0xffffaca1),
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      strings.welcome,
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: const Color(0xfffffaf2),
                        fontWeight: FontWeight.w700,
                        height: 1.04,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      strings.editionWelcome,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: const Color(0xffeee5d8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),
        _EditionEvent(
          event: ConferenceEvent.aWeek,
          edition: edition,
          title: strings.firstEvent,
          subtitle: strings.firstVenue,
        ),
        const Divider(),
        _EditionEvent(
          event: ConferenceEvent.knudepunkt,
          edition: edition,
          title: strings.mainEvent,
          subtitle: strings.mainVenue,
        ),
        const SizedBox(height: 24),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            onPressed: onProgramme,
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(strings.browseProgramme),
          ),
        ),
      ],
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.accent);

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    // A quiet orbital motif echoes the edition without putting artwork behind body text.
    final centre = Offset(size.width * 1.13, size.height * .14);
    final orbit = Paint()
      ..color = Colors.white.withValues(alpha: .12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final radius in [63.0, 95.0, 126.0]) {
      canvas.drawCircle(centre, radius, orbit);
    }
    canvas.drawCircle(
      centre.translate(-94, 14),
      5,
      Paint()..color = Color.lerp(accent, Colors.white, .44)!,
    );
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) => accent != oldDelegate.accent;
}

class _EditionEvent extends StatelessWidget {
  const _EditionEvent({
    required this.event,
    required this.edition,
    required this.title,
    required this.subtitle,
  });

  final ConferenceEvent event;
  final ConferenceEdition edition;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EventBadge(event: event, edition: edition),
          const SizedBox(height: 6),
          Text(title, style: text.titleMedium),
          Text(subtitle, style: text.bodyMedium),
        ],
      ),
    );
  }
}

class _GuidePage extends StatelessWidget {
  const _GuidePage({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
    children: [
      Text(title, style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 14),
      ...children,
    ],
  );
}

class _GuideSection extends StatelessWidget {
  const _GuideSection({this.icon, this.title, required this.body});

  final IconData? icon;
  final String? title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon case final symbol?) ...[
              Icon(symbol, color: theme.colorScheme.primary),
              const SizedBox(height: 10),
            ],
            if (title case final heading?) ...[
              Text(heading, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
            ],
            Text(body, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
