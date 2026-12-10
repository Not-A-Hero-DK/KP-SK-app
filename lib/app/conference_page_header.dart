import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import 'edition.dart';

class ConferencePageHeader extends StatelessWidget {
  const ConferencePageHeader({
    super.key,
    required this.title,
    this.titleKey,
    this.trailing,
    this.stackTrailing = false,
    this.brand = ConferenceBrand.kp27,
  });

  final String title;
  final Key? titleKey;
  final Widget? trailing;
  final bool stackTrailing;
  final ConferenceBrand brand;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _buildAtWidth);

  Widget _buildAtWidth(BuildContext context, BoxConstraints size) {
    final theme = Theme.of(context);
    final compact = size.maxWidth < 360;
    final identity = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            key: titleKey,
            style: theme.textTheme.headlineSmall?.copyWith(color: brand.white),
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 4),
          SizedBox(width: 32, height: 3, child: ColoredBox(color: brand.red)),
        ],
      ],
    );
    final action = trailing;
    return ColoredBox(
      color: brand.blue,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 48 : 64),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: compact ? 4 : 8,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (action == null) {
                return Align(
                  alignment: compact
                      ? AlignmentDirectional.centerStart
                      : AlignmentDirectional.topStart,
                  child: identity,
                );
              }
              if (stackTrailing) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    identity,
                    const SizedBox(height: 4),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: action,
                    ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: compact
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  Expanded(child: identity),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.53,
                    ),
                    child: action,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Displays a verified refresh time using the conference clock.
class ConferenceUpdateStamp extends StatelessWidget {
  const ConferenceUpdateStamp({
    super.key,
    required this.updatedAt,
    required this.color,
    this.stampKey,
    this.useWeekday = false,
    this.edition = ConferenceEdition.kp2027,
  });

  final DateTime? updatedAt;
  final Color color;
  final Key? stampKey;
  final bool useWeekday;
  final ConferenceEdition edition;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context)!;
    final material = MaterialLocalizations.of(context);
    final updated = updatedAt == null ? null : edition.eventTime(updatedAt!);
    final String stamp;
    if (updated == null) {
      stamp = strings.notUpdatedYet;
    } else {
      final time = material.formatTimeOfDay(
        TimeOfDay.fromDateTime(updated),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
      if (useWeekday) {
        final day = DateFormat.E(strings.localeName).format(updated);
        stamp = '$day ${time.replaceAll(' ', '\u00a0')}';
      } else {
        stamp = '${material.formatMediumDate(updated)} · $time';
      }
    }
    return Semantics(
      liveRegion: true,
      child: DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(strings.lastUpdated, textAlign: TextAlign.end),
            Text(stamp, key: stampKey, textAlign: TextAlign.end),
          ],
        ),
      ),
    );
  }
}
