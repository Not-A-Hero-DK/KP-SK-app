part of 'information_screen.dart';

class _GuideHeader extends StatefulWidget {
  const _GuideHeader({
    this.title,
    required this.searchHint,
    required this.onSearch,
    this.action,
  });

  final String? title;
  final String searchHint;
  final ValueChanged<String> onSearch;
  final Widget? action;

  @override
  State<_GuideHeader> createState() => _GuideHeaderState();
}

class _GuideHeaderState extends State<_GuideHeader> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: c.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.title case final title?)
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: theme.textTheme.headlineMedium),
                    ),
                  ),
                  ?widget.action,
                ],
              )
            else if (widget.action != null)
              widget.action!,
            const SizedBox(height: 10),
            Semantics(
              label: s.searchGuide,
              child: TextField(
                key: const ValueKey('guide-search'),
                controller: _text,
                onChanged: (value) {
                  setState(() {});
                  widget.onSearch(value.trim().toLowerCase());
                },
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _text.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: s.clearGuideSearch,
                          onPressed: () {
                            setState(_text.clear);
                            widget.onSearch('');
                          },
                          icon: const Icon(Icons.close),
                        ),
                  filled: true,
                  fillColor: c.brightness == Brightness.dark
                      ? c.surface
                      : c.surfaceContainerLowest,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: c.outlineVariant),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Entry {
  const _Entry(
    this.icon,
    this.title, {
    this.hint,
    this.subtitle,
    this.subtitleWidget,
    this.trailing,
    this.external = false,
    this.accent = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final String? subtitle;
  final Widget? subtitleWidget;
  final Widget? trailing;
  final bool external;
  final bool accent;
  final VoidCallback? onTap;

  bool matches(String query) =>
      [title, ?subtitle, ?hint].join(' ').toLowerCase().contains(query);
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.entries});

  final String title;
  final List<_Entry> entries;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.headlineSmall),
      ),
      const SizedBox(height: 8),
      _EntryGroup(entries: entries),
    ],
  );
}

class _EntryGroup extends StatelessWidget {
  const _EntryGroup({required this.entries});

  final List<_Entry> entries;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.brightness == Brightness.dark
          ? c.surfaceContainerLow
          : c.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: c.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) Divider(color: c.outlineVariant, height: 1),
            _EntryTile(entry: entries[i]),
          ],
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, this.foreground});

  final _Entry entry;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final hasTrailing = entry.trailing != null;
    final subtitleStyle = theme.textTheme.bodyMedium?.copyWith(
      color: foreground ?? c.onSurfaceVariant,
    );
    Widget label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          entry.title,
          style: theme.textTheme.titleMedium?.copyWith(color: foreground),
        ),
        if (entry.subtitle case final subtitle?) ...[
          const SizedBox(height: 3),
          Text(subtitle, style: subtitleStyle),
        ],
        if (entry.subtitleWidget case final subtitle?) ...[
          const SizedBox(height: 3),
          DefaultTextStyle.merge(style: subtitleStyle, child: subtitle),
        ],
      ],
    );
    return InkWell(
      onTap: entry.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: LayoutBuilder(
            builder: (context, box) {
              final stack =
                  hasTrailing &&
                  (box.maxWidth < 310 ||
                      MediaQuery.textScalerOf(context).scale(16) > 22);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    entry.icon,
                    color:
                        foreground ??
                        (entry.accent ? c.primary : c.onSurfaceVariant),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: stack
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              label,
                              const SizedBox(height: 8),
                              entry.trailing!,
                            ],
                          )
                        : label,
                  ),
                  if (!stack && hasTrailing) ...[
                    const SizedBox(width: 8),
                    entry.trailing!,
                  ] else if (entry.onTap != null) ...[
                    if (entry.external)
                      Tooltip(
                        message: AppLocalizations.of(context)!
                            .guideExternalLink,
                        child: Icon(
                          Icons.open_in_new,
                          size: 18,
                          color: foreground ?? c.onSurfaceVariant,
                        ),
                      ),
                    Icon(
                      Icons.chevron_right,
                      color: foreground ?? c.onSurfaceVariant,
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SafetyBanner extends StatelessWidget {
  const _SafetyBanner({required this.entry});

  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final cb = theme.extension<ConferenceAppearance>()?.colourBlind ?? false;
    final border = cb
        ? Color(dark ? 0xff88ccee : 0xff004488)
        : theme.colorScheme.primary;
    final background = cb
        ? Color(dark ? 0xff00264d : 0xffe0eeff)
        : theme.colorScheme.primaryContainer;
    final foreground = cb
        ? Color(dark ? 0xffe0eeff : 0xff00264d)
        : theme.colorScheme.onPrimaryContainer;
    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: border),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: _EntryTile(entry: entry, foreground: foreground),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.ready});

  final String label;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final cb = theme.extension<ConferenceAppearance>()?.colourBlind ?? false;
    final bg = ready
        ? Color(
            cb
                ? (dark ? 0xff004276 : 0xffd6ecff)
                : (dark ? 0xff005322 : 0xff9ff6af),
          )
        : theme.colorScheme.surfaceContainerHigh;
    final fg = ready
        ? Color(
            cb
                ? (dark ? 0xffd6ecff : 0xff00264d)
                : (dark ? 0xff9ff6af : 0xff00210b),
          )
        : theme.colorScheme.onSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(color: fg),
        ),
      ),
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.strings});

  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.brightness == Brightness.dark
            ? c.surfaceContainer
            : c.surfaceContainerLow,
        border: Border.all(color: c.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                final title = Semantics(
                  header: true,
                  child: Text(
                    strings.guideAbout,
                    style: theme.textTheme.titleMedium,
                  ),
                );
                final edition = Text(
                  strings.guideEdition,
                  style: StitchType.mono(theme.textTheme.labelMedium)
                      .copyWith(color: c.onSurfaceVariant),
                );
                if (box.maxWidth < 280 ||
                    MediaQuery.textScalerOf(context).scale(16) > 22) {
                  return Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 4,
                    children: [title, edition],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: 12),
                    edition,
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Text(strings.developmentCredit, style: theme.textTheme.labelLarge),
            TextButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: strings.appTitle,
              ),
              child: Text(strings.guideLicences),
            ),
          ],
        ),
      ),
    );
  }
}
