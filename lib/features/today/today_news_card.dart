import 'package:material_ui/material_ui.dart';

import '../../app/edition.dart';

class TodayNewsCard extends StatelessWidget {
  const TodayNewsCard({
    super.key,
    required this.brand,
    required this.label,
    required this.title,
    required this.body,
    required this.closeLabel,
    this.icon = Icons.rocket_launch_outlined,
    this.dismissKey = const Key('today-dismiss-news'),
    this.onDismiss,
    this.actionLabel,
    this.onAction,
    this.navigation,
  });

  final ConferenceBrand brand;
  final IconData icon;
  final Key dismissKey;
  final String label, title, body, closeLabel;
  final VoidCallback? onDismiss, onAction;
  final String? actionLabel;
  final Widget? navigation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final surface = dark
        ? Color.lerp(brand.navy, brand.blue, .15)!
        : Color.lerp(brand.white, brand.blue, .10)!;
    final foreground = dark ? brand.white : brand.navy;
    final orbitColor = foreground.withValues(alpha: dark ? .19 : .11);
    return Semantics(
      container: true,
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        color: surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: foreground.withValues(alpha: .23)),
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            PositionedDirectional(
              top: 0,
              end: 0,
              child: IgnorePointer(
                child: CustomPaint(
                  size: const Size(166, 86),
                  painter: _OrbitPainter(orbitColor),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              ExcludeSemantics(
                                child: Icon(icon, size: 20, color: foreground),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  label,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: foreground,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (onDismiss != null)
                        IconButton(
                          key: dismissKey,
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          tooltip: closeLabel,
                          style: IconButton.styleFrom(
                            foregroundColor: foreground,
                            minimumSize: const Size.square(48),
                            visualDensity: VisualDensity.standard,
                          ),
                          onPressed: onDismiss,
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: foreground,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        ExcludeSemantics(
                          child: SizedBox(
                            height: 3,
                            width: 36,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: brand.red,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          body,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: foreground,
                          ),
                        ),
                        if (onAction != null && actionLabel != null) ...[
                          const SizedBox(height: 10),
                          TextButton(
                            key: const Key('today-news-about'),
                            style: TextButton.styleFrom(
                              foregroundColor: foreground,
                              minimumSize: const Size(48, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              visualDensity: VisualDensity.standard,
                            ),
                            onPressed: onAction,
                            child: Text(
                              actionLabel!,
                              style: TextStyle(
                                decoration: TextDecoration.underline,
                                decorationColor: foreground,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (navigation case final controls?) ...[
                    const SizedBox(height: 4),
                    controls,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final orbit = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.save();
    canvas.translate(size.width * .79, size.height * .18);
    canvas.rotate(-.43);
    for (final (width, height) in [(160.0, 48.0), (198.0, 69.0)]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: width, height: height),
        orbit,
      );
    }
    canvas.restore();
    final dots = Paint()..color = color;
    for (final (x, y, radius) in [
      (.24, .24, 1.5),
      (.44, .55, 2.0),
      (.59, .25, 1.0),
      (.81, .71, 1.5),
      (.92, .54, 2.2),
    ]) {
      canvas.drawCircle(Offset(size.width * x, size.height * y), radius, dots);
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) => oldDelegate.color != color;
}
