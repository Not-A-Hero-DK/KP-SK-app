import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:kp_sk_app/features/settings/settings_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:kp_sk_app/l10n/nynorsk.dart';

void main() {
  test(
    'all six bundled catalogues load and keep placeholder arguments',
    () async {
      expect(
        AppLocalizations.supportedLocales.map((locale) => locale.languageCode),
        unorderedEquals(appLanguages.keys),
      );
      for (final code in appLanguages.keys) {
        final strings = await AppLocalizations.delegate.load(Locale(code));
        expect(strings.localeName, code);
        expect(strings.guideAbout.trim(), isNotEmpty);
        expect(strings.todayWordmark(2027), 'Knudepunkt · 2027');
        expect(strings.saveSession('KP fixture'), contains('KP fixture'));
        expect(strings.bookProgress(1, 2), contains('2'));
        expect(strings.programmeSessionCount(2), contains('2'));
      }
      final nb = await AppLocalizations.delegate.load(const Locale('nb'));
      final nn = await AppLocalizations.delegate.load(const Locale('nn'));
      expect(nn.settings, isNot(nb.settings));
    },
  );

  test('Nynorsk day names and dates can be formatted offline', () {
    initializeNynorskDates();
    expect(DateFormat.EEEE('nn').format(DateTime(2027, 3, 6)), 'laurdag');
    expect(DateFormat.Hm('nn').format(DateTime(2027, 3, 6, 14, 30)), '14:30');
  });

  test(
    'device resolution supports all six languages and generic Norwegian',
    () {
      final supported = AppLocalizations.supportedLocales;
      expect(
        resolveDeviceLocale([const Locale('no', 'NO')], supported),
        const Locale('nb'),
      );
      expect(
        resolveDeviceLocale([const Locale('nn', 'NO')], supported),
        const Locale('nn'),
      );
      expect(resolveDeviceLocale(null, supported), const Locale('en'));
    },
  );

  test('preference JSON retains language across appearance changes', () {
    final current = AppPreferences.fromJson({'languageCode': 'nn'});
    expect(current.showBadgeText, isTrue);
    expect(const AppPreferences().showBadgeText, isTrue);
    final disabled = current.copyWith(showBadgeText: false);
    expect(AppPreferences.fromJson(disabled.toJson()).showBadgeText, isFalse);
    final saved = AppPreferences.fromJson(
      current
          .copyWith(
            colourBlind: true,
            showBadgeText: true,
            hideTimetableTip: true,
            allowMobileDownloads: true,
          )
          .withReminderLead(15)
          .toJson(),
    );
    expect(saved.languageCode, 'nn');
    expect(saved.colourBlind, isTrue);
    expect(saved.showBadgeText, isTrue);
    expect(saved.hideTimetableTip, isTrue);
    expect(saved.withLanguage('sv').hideTimetableTip, isTrue);
    expect(saved.allowMobileDownloads, isTrue);
    expect(saved.reminderLeadMinutes, 15);
    expect(saved.withLanguage('sv').showBadgeText, isTrue);
    expect(saved.copyWith(colourBlind: false).showBadgeText, isTrue);
    expect(
      AppPreferences.fromJson({'languageCode': 'xx'}).languageCode,
      isNull,
    );
    expect(AppPreferences.fromJson({}).languageCode, isNull);
    expect(
      current.withLanguage(null).toJson(),
      isNot(contains('languageCode')),
    );
    expect(current.withLanguage('en').toJson()['languageCode'], 'en');
  });
}
