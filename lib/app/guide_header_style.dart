import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'edition.dart';

ConferenceBrand guideHeaderBrandOf(BuildContext context) =>
    Theme.of(context).extension<ConferenceAppearance>()?.brand ??
    ConferenceBrand.kp27;

AppBar guideAppBar(
  BuildContext context, {
  Widget? title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
}) {
  final brand = guideHeaderBrandOf(context);
  return AppBar(
    title: title,
    actions: actions,
    bottom: bottom,
    backgroundColor: brand.blue,
    foregroundColor: brand.white,
    surfaceTintColor: Colors.transparent,
    systemOverlayStyle: SystemUiOverlayStyle.light,
  );
}

/// Compact guide title with room to wrap naturally at large text sizes.
class GuidePageHeader extends StatelessWidget {
  const GuidePageHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = guideHeaderBrandOf(context);
    final action = trailing;
    final heading = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(color: brand.white),
        ),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: brand.blue,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stackAction =
                    action != null &&
                    constraints.maxWidth < 500 &&
                    MediaQuery.textScalerOf(context).scale(14) >= 22;
                final headline = Row(
                  children: [
                    BackButton(color: brand.white),
                    Expanded(child: heading),
                    if (action != null && !stackAction) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * 0.45,
                        ),
                        child: action,
                      ),
                    ],
                  ],
                );
                if (!stackAction) return headline;
                return Column(
                  children: [
                    headline,
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: action,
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
