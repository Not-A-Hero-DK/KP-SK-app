import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoLocalizations, GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'generated/app_localizations.dart';
import 'nynorsk.dart';

/// Localization providers shared by the app and standalone screen tests.
const conferenceLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  NynorskControlFallback<MaterialLocalizations>(
    GlobalMaterialLocalizations.delegate,
  ),
  NynorskControlFallback<CupertinoLocalizations>(
    GlobalCupertinoLocalizations.delegate,
  ),
  NynorskControlFallback<WidgetsLocalizations>(
    GlobalWidgetsLocalizations.delegate,
  ),
  GlobalMaterialLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
];
