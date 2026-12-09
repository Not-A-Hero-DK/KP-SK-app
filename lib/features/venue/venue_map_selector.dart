import 'package:material_ui/material_ui.dart';

/// Uses the same selected fill and underlined label as the program switcher.
class VenueMapSelector<T extends Enum> extends StatelessWidget {
  const VenueMapSelector({
    super.key,
    required this.options,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final List<T> options;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labelStyle = (theme.textTheme.labelLarge ?? const TextStyle())
        .copyWith(fontWeight: FontWeight.w700);
    final labels = options.map(label).toList();
    const gap = 8.0;
    const inset = 12.0;

    Widget button(int index) {
      final option = options[index];
      final active = selected == option;
      return Semantics(
        key: ValueKey('venue-map-${option.name}'),
        selected: active,
        inMutuallyExclusiveGroup: true,
        child: TextButton(
          onPressed: () => onSelected(option),
          style: TextButton.styleFrom(
            foregroundColor: active ? scheme.onPrimary : scheme.onSurface,
            backgroundColor: active
                ? scheme.primary
                : scheme.surfaceContainerHigh,
            minimumSize: const Size.fromHeight(48),
            padding: const EdgeInsets.symmetric(horizontal: inset, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            textStyle: labelStyle,
          ),
          child: Text(
            labels[index],
            textAlign: TextAlign.center,
            style: TextStyle(
              decoration: active
                  ? TextDecoration.underline
                  : TextDecoration.none,
              decorationColor: active ? scheme.onPrimary : null,
              decorationThickness: 2,
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        final direction = Directionality.of(context);
        final minWidths = labels.map((text) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: labelStyle),
            textDirection: direction,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final width = painter.width.ceilToDouble() + 2 * inset;
          painter.dispose();
          return width;
        }).toList();
        final available = constraints.maxWidth - gap * (options.length - 1);
        final minimum = minWidths.fold(0.0, (total, width) => total + width);
        if (minimum > available) {
          final halfWidth = (constraints.maxWidth - gap) / 2;
          if (options.length == 4 &&
              minWidths.every((width) => width <= halfWidth)) {
            return Column(
              children: [
                for (var index = 0; index < 4; index += 2) ...[
                  if (index > 0) const SizedBox(height: gap),
                  Row(
                    children: [
                      Expanded(child: button(index)),
                      const SizedBox(width: gap),
                      Expanded(child: button(index + 1)),
                    ],
                  ),
                ],
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < options.length; index++) ...[
                if (index > 0) const SizedBox(height: gap),
                button(index),
              ],
            ],
          );
        }

        final equalWidth = available / options.length;
        final fitsEqual = minWidths.every((width) => width <= equalWidth);
        final extra = (available - minimum) / options.length;
        return Row(
          children: [
            for (var index = 0; index < options.length - 1; index++) ...[
              SizedBox(
                width: fitsEqual ? equalWidth : minWidths[index] + extra,
                child: button(index),
              ),
              const SizedBox(width: gap),
            ],
            Expanded(child: button(options.length - 1)),
          ],
        );
      },
    );
  }
}
