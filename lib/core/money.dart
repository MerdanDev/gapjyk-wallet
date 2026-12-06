/// Money is held as whole cents (`int`) everywhere in the app, so sums and
/// comparisons are exact. Decimal units appear only at the edges: formatting,
/// charts, and the file formats (JSON, backup workbooks), which keep writing
/// decimal amounts so older versions and spreadsheets read them unchanged.
library;

/// [units] (e.g. `12.5`) as whole cents (`1250`), rounded to the nearest cent.
int toCents(num units) => (units * 100).round();

/// [cents] as decimal units, for charts and file formats.
double centsToUnits(int cents) => cents / 100;

/// [cents] as a decimal with two fractional digits, e.g. `-1250` → `-12.50`.
/// Built from the integer, so it never shows floating-point noise.
String formatCents(int cents) {
  final abs = cents.abs();
  final sign = cents < 0 ? '-' : '';
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// [cents] with two decimals, followed by the currency [symbol] when there is
/// one: `formatAmount(1250, 'TMT')` → `12.50 TMT`.
String formatAmount(int cents, String symbol) {
  final value = formatCents(cents);
  return symbol.isEmpty ? value : '$value $symbol';
}
