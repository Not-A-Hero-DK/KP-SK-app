part of 'information_screen.dart';

class OfflineStatusScreen extends StatelessWidget {
  const OfflineStatusScreen({super.key, required this.controller});

  final ProgrammeController controller;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.guideOfflineTitle),
        backgroundColor: c.surfaceContainerLow,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, child) {
                final savedAt = controller.cachedAt;
                final local = MaterialLocalizations.of(context);
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                  children: [
                    Text(
                      s.guideOfflineIntro,
                      style: TextStyle(color: c.onSurfaceVariant),
                    ),
                    const SizedBox(height: 24),
                    _EntryGroup(
                      entries: [
                        _Entry(
                          Icons.calendar_month_outlined,
                          s.guideOfflineProgramme,
                          subtitle: savedAt != null
                              ? s.cachedProgrammeDate(
                                  local.formatMediumDate(savedAt.toLocal()),
                                )
                              : controller.isLive
                              ? s.offlineLiveSummary
                              : s.offlineUnconfiguredSummary,
                          trailing: savedAt != null
                              ? _StatusBadge(
                                  label: s.guideOfflineReady,
                                  ready: true,
                                )
                              : controller.isLive
                              ? OutlinedButton(
                                  onPressed: controller.loading
                                      ? null
                                      : controller.refresh,
                                  child: Text(s.guideRefresh),
                                )
                              : null,
                        ),
                        _Entry(
                          Icons.menu_book_outlined,
                          s.guideTitle,
                          subtitle: s.guideOfflineDetails,
                          trailing: _StatusBadge(
                            label: s.guideOfflineReady,
                            ready: true,
                          ),
                        ),
                        _Entry(
                          Icons.map_outlined,
                          s.offlineVenueMaps,
                          subtitleWidget: const OfflineVenueStatus(),
                          onTap: () => _openMaps(context),
                        ),
                        _Entry(
                          Icons.auto_stories_outlined,
                          s.bookTitle,
                          subtitle: BookScreen.previewEnabled
                              ? s.offlineTestBook
                              : s.bookDownloadUnavailable,
                          trailing: BookScreen.previewEnabled
                              ? _StatusBadge(
                                  label: s.guideOfflineReady,
                                  ready: true,
                                )
                              : null,
                        ),
                      ],
                    ),
                    if (controller.loadFailed) ...[
                      const SizedBox(height: 16),
                      Text(
                        savedAt == null
                            ? s.guideOfflineRefreshFailed
                            : s.cachedProgrammeRefreshFailed,
                        style: TextStyle(color: c.error),
                      ),
                    ],
                    const SizedBox(height: 24),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.errorContainer,
                        border: Border.all(color: c.error),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.guideFirstLaunchOffline,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(color: c.onErrorContainer),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              s.guideFirstLaunchDetails,
                              style: TextStyle(color: c.onErrorContainer),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
