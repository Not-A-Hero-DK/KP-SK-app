import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:upgrader/upgrader.dart';

import '../l10n/generated/app_localizations.dart';

const _appcast = String.fromEnvironment('KP_UPGRADE_APPCAST_URL');

Upgrader? createStoreUpgrader() {
  if (!kReleaseMode ||
      kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return null;
  }

  final uri = Uri.tryParse(_appcast);
  final customFeed = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
      ? UpgraderStoreController(
          onAndroid: () => UpgraderAppcastStore(appcastURL: _appcast),
          oniOS: () => UpgraderAppcastStore(appcastURL: _appcast),
        )
      : null;
  return Upgrader(
    storeController: customFeed,
    durationUntilAlertAgain: const Duration(days: 3),
  );
}

class ConferenceUpgradeAlert extends UpgradeAlert {
  ConferenceUpgradeAlert({
    super.key,
    required Upgrader upgrader,
    required Widget child,
  }) : super(
         upgrader: upgrader,
         child: child,
         barrierDismissible: true,
         showIgnore: false,
         showPrompt: false,
         showReleaseNotes: false,
       );

  @override
  UpgradeAlertState createState() => _ConferenceUpgradeAlertState();
}

class _ConferenceUpgradeAlertState extends UpgradeAlertState {
  @override
  Widget alertDialog(
    Key? key,
    String title,
    String message,
    String? releaseNotes,
    BuildContext context,
    bool cupertino,
    UpgraderMessages messages,
  ) {
    final strings = AppLocalizations.of(context)!;
    return ConferenceUpdateDialog(
      key: key,
      title: strings.appUpdateTitle,
      message: strings.appUpdateBody,
      laterLabel: strings.appUpdateLater,
      updateLabel: strings.appUpdateNow,
      onLater: () => onUserLater(context, true),
      onUpdate: () => onUserUpdated(context, true),
    );
  }
}

class ConferenceUpdateDialog extends StatelessWidget {
  const ConferenceUpdateDialog({
    super.key,
    required this.title,
    required this.message,
    required this.laterLabel,
    required this.updateLabel,
    required this.onLater,
    required this.onUpdate,
  });

  final String title, message, laterLabel, updateLabel;
  final VoidCallback onLater, onUpdate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      scrollable: true,
      backgroundColor: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outline),
      ),
      icon: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Image.asset(
              'assets/brand/kp27-space.png',
              width: 36,
              height: 36,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
      title: Text(title, style: theme.textTheme.headlineSmall),
      content: Text(message, style: theme.textTheme.bodyMedium),
      actions: [
        OutlinedButton(onPressed: onLater, child: Text(laterLabel)),
        FilledButton(onPressed: onUpdate, child: Text(updateLabel)),
      ],
    );
  }
}
