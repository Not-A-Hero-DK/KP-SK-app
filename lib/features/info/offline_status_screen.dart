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
        title: Text(s.offlineGuideTitle),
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
                              ? s.offlineScheduleSource
                              : controller.lastOnlineRefreshAt != null
                              ? s.offlineNotSaved
                              : controller.isLive
                              ? s.offlineLiveSummary
                              : s.offlineUnconfiguredSummary,
                          subtitleWidget: !controller.loadFailed
                              ? null
                              : Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      savedAt == null
                                          ? s.guideOfflineRefreshFailed
                                          : s.cachedProgrammeRefreshFailed,
                                      style: TextStyle(color: c.error),
                                    ),
                                  ),
                                ),
                          trailing: controller.isLive
                              ? OutlinedButton.icon(
                                  onPressed: controller.loading
                                      ? null
                                      : controller.refresh,
                                  icon: controller.loading
                                      ? const SizedBox.square(
                                          dimension: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.refresh),
                                  label: Text(s.guideRefresh),
                                )
                              : null,
                        ),
                        _Entry(
                          Icons.menu_book_outlined,
                          s.info,
                          subtitle: s.guideOfflineDetails,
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
                        ),
                      ],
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
