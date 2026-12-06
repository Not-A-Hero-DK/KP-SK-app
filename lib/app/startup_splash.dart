import 'package:material_ui/material_ui.dart';

/// Shown only if local startup takes long enough to need feedback.
class StartupSplash extends StatelessWidget {
  const StartupSplash({
    super.key,
    required this.title,
    required this.loadingLabel,
  });

  final String title;
  final String loadingLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Image.asset(
                    'assets/brand/kp27-space.png',
                    key: const ValueKey('startup-space-logo'),
                    width: 128,
                    height: 128,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  style: theme.textTheme.displaySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: 88,
                  child: LinearProgressIndicator(
                    semanticsLabel: loadingLabel,
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
