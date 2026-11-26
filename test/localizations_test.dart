import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';

void main() {
  test(
    'draft catalogues load and use English for untranslated messages',
    () async {
      const locales = [Locale('da'), Locale('nb'), Locale('sv'), Locale('fi')];
      final english = await AppLocalizations.delegate.load(const Locale('en'));
      for (final locale in locales) {
        expect(AppLocalizations.supportedLocales, contains(locale));
        final draft = await AppLocalizations.delegate.load(locale);
        expect(draft.localeName, locale.languageCode);
        expect(draft.programme, english.programme, reason: locale.languageCode);
        expect(
          draft.saveSession('Sample activity'),
          english.saveSession('Sample activity'),
        );
      }
    },
  );
}
