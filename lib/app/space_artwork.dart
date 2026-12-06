import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'edition.dart';

/// Static, decorative artwork. It adds no asset download, motion or tap target.
class SpaceBackdrop extends StatelessWidget {
  const SpaceBackdrop({super.key, required this.brand, required this.child});

  final ConferenceBrand brand;
  final Widget child;

  @override
  Widget build(BuildContext context) => !brand.spaceArtwork
      ? child
      : Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _SpacePainter(brand, Theme.of(context).brightness),
                  ),
                ),
              ),
            ),
            child,
          ],
        );
}

class SpaceHero extends StatelessWidget {
  const SpaceHero({super.key, required this.brand, required this.child});

  final ConferenceBrand brand;
  final Widget child;

  @override
  Widget build(BuildContext context) => !brand.spaceArtwork
      ? child
      : ClipRect(
          child: CustomPaint(
            key: const Key('conference-space-hero'),
            painter: _SpacePainter(brand, Brightness.dark, hero: true),
            child: LayoutBuilder(
              builder: (context, constraints) => Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: math.min(
                        500.0,
                        MediaQuery.textScalerOf(context).scale(14) > 19
                            ? constraints.maxWidth
                            : math.max(240.0, constraints.maxWidth * .72),
                      ),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color.lerp(
                          brand.navy,
                          brand.black,
                          .20,
                        )!.withValues(alpha: .93),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: brand.muted.withValues(alpha: .42),
                        ),
                      ),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
}

class _SpacePainter extends CustomPainter {
  const _SpacePainter(this.brand, this.brightness, {this.hero = false});

  final ConferenceBrand brand;
  final Brightness brightness;
  final bool hero;

  @override
  void paint(Canvas canvas, Size size) {
    final dark = brightness == Brightness.dark;
    final bounds = Offset.zero & size;
    final paper = dark ? brand.navy : brand.white;
    final space = Color.lerp(paper, brand.blue, dark ? .40 : .16)!;
    final deep = hero ? Color.lerp(brand.navy, brand.black, .70)! : paper;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(.83, -.75),
          radius: hero ? 1.15 : 1.4,
          colors: [space, paper, deep],
          stops: const [0, .66, 1],
        ).createShader(bounds),
    );

    final rand = math.Random(27);
    final star = dark ? brand.white : brand.blue;
    for (var i = 0; i < (hero ? 60 : 38); i++) {
      final x = rand.nextDouble();
      final y = rand.nextDouble();
      final twinkle = rand.nextDouble();
      final point = Offset(size.width * x, size.height * y);
      final opacity = hero
          ? (.18 + .52 * twinkle) * (.55 + .45 * x)
          : (.09 + .20 * twinkle) * (.45 + .55 * x);
      final ink = Paint()..color = star.withValues(alpha: opacity);
      canvas.drawCircle(point, .42 + twinkle * .85, ink);
      if (hero && i % 11 == 0) {
        ink.strokeWidth = .75;
        canvas.drawLine(
          point - const Offset(3, 0),
          point + const Offset(3, 0),
          ink,
        );
        canvas.drawLine(
          point - const Offset(0, 3),
          point + const Offset(0, 3),
          ink,
        );
      }
    }

    if (!hero) return;
    final center = Offset(size.width - 22, 38);
    final radius = (size.width * .16).clamp(43.0, 84.0).toDouble();
    final planet = Rect.fromCircle(center: center, radius: radius);
    final halo = Rect.fromCircle(center: center, radius: radius * 1.55);
    canvas.drawCircle(
      center,
      radius * 1.55,
      Paint()
        ..shader = RadialGradient(
          colors: [
            brand.muted.withValues(alpha: .35),
            brand.muted.withValues(alpha: 0),
          ],
        ).createShader(halo),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.55
      ..color = brand.muted.withValues(alpha: .72);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.27);
    final orbit = Rect.fromCenter(
      center: Offset.zero,
      width: radius * 3.55,
      height: radius * .95,
    );
    canvas.drawArc(orbit, math.pi, math.pi, false, ring);
    canvas.restore();
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.60, -.62),
          radius: 1.23,
          colors: [brand.muted, brand.blue, brand.navy, brand.black],
          stops: const [0, .34, .78, 1],
        ).createShader(planet),
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.27);
    canvas.drawArc(orbit, 0, math.pi, false, ring);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpacePainter oldDelegate) =>
      oldDelegate.brand != brand ||
      oldDelegate.brightness != brightness ||
      oldDelegate.hero != hero;
}
