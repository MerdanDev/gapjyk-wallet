import 'dart:ui';

import 'package:bloc/bloc.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/date_symbols.dart';
import 'package:wallet/core/shared_preference.dart';

/// The user's choice of first day of the week. [device] follows the phone's
/// region (Sunday in the US, Monday in most of Europe and Central Asia).
enum WeekStart {
  device,
  monday,
  sunday,
  saturday;

  static WeekStart fromName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => device);
}

/// Holds the first-day-of-week setting, which drives the "this week" filter
/// and the calendar's column order.
class WeekStartCubit extends Cubit<WeekStart> {
  /// [deviceLocale] reads the phone's locale; tests pass any region.
  WeekStartCubit({Locale Function()? deviceLocale})
      : _deviceLocale =
            deviceLocale ?? (() => PlatformDispatcher.instance.locale),
        super(WeekStart.fromName(SingletonSharedPreference.loadWeekStart()));

  final Locale Function() _deviceLocale;

  /// The first day of the week as a [DateTime] weekday
  /// ([DateTime.monday]..[DateTime.sunday]).
  int get firstWeekday => switch (state) {
        WeekStart.monday => DateTime.monday,
        WeekStart.sunday => DateTime.sunday,
        WeekStart.saturday => DateTime.saturday,
        WeekStart.device => deviceFirstWeekday,
      };

  /// The first weekday customary in the device's region.
  int get deviceFirstWeekday => localeFirstWeekday(_deviceLocale());

  Future<void> change(WeekStart value) async {
    if (value == state) return;
    await SingletonSharedPreference.setWeekStart(value.name);
    // TransactionFilterCubit listens and re-runs its "this week" filter.
    emit(value);
  }
}

/// The first weekday customary in [locale], from CLDR data in intl: the
/// region-specific entry first (en_GB starts on Monday, en_US on Sunday),
/// then the language. Monday when intl has neither (e.g. Turkmen).
int localeFirstWeekday(Locale locale) {
  final symbols = dateTimeSymbolMap();
  final country = locale.countryCode;
  final entry = (country != null && country.isNotEmpty
          ? symbols['${locale.languageCode}_$country']
          : null) ??
      symbols[locale.languageCode];
  if (entry is! DateSymbols) return DateTime.monday;
  // intl counts 0 = Monday … 6 = Sunday; DateTime counts 1 … 7.
  return entry.FIRSTDAYOFWEEK + 1;
}
