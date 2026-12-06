import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_custom.dart';
import 'package:intl/date_symbol_data_local.dart' as local;
import 'package:intl/date_symbols.dart';
import 'package:intl/date_time_patterns.dart';

/// App UI uses Nynorsk. Flutter's stock controls use Bokmål only where
/// the pinned Flutter libraries do not ship a Nynorsk delegate.
class NynorskControlFallback<T> extends LocalizationsDelegate<T> {
  const NynorskControlFallback(this.delegate);
  final LocalizationsDelegate<T> delegate;

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'nn' && !delegate.isSupported(locale);

  @override
  Future<T> load(Locale locale) {
    initializeNynorskDates();
    return delegate.load(const Locale('nb'));
  }

  @override
  bool shouldReload(NynorskControlFallback<T> old) => delegate != old.delegate;
}

bool _nynorskDatesInstalled = false;

void initializeNynorskDates() {
  if (_nynorskDatesInstalled) return;
  _nynorskDatesInstalled = true;
  // intl's local data is registered synchronously before its future resolves.
  unawaited(local.initializeDateFormatting());
  final bokmal = local.dateTimeSymbolMap()['nb']!.serializeToMap();
  const weekdays = [
    'søndag',
    'måndag',
    'tysdag',
    'onsdag',
    'torsdag',
    'fredag',
    'laurdag',
  ];
  const shortWeekdays = [
    'søn.',
    'mån.',
    'tys.',
    'ons.',
    'tor.',
    'fre.',
    'lau.',
  ];
  final symbols = DateSymbols.deserializeFromMap({
    ...bokmal,
    'NAME': 'nn',
    'WEEKDAYS': weekdays,
    'STANDALONEWEEKDAYS': weekdays,
    'SHORTWEEKDAYS': shortWeekdays,
    'STANDALONESHORTWEEKDAYS': shortWeekdays,
  });
  initializeDateFormattingCustom(
    locale: 'nn',
    symbols: symbols,
    patterns: dateTimePatternMap()['nb']!,
  );
}
