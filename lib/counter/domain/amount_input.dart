/// Conversions between a monetary amount and the add/edit dialog's two input
/// fields: whole units, and a 2-digit fractional field shown after a decimal
/// point (`12` `.` `50`).
///
/// The fractional field is the digits after the decimal point, so `5` means
/// `.50`, not `.05`. Amounts are whole cents, as everywhere in the app.
library;

/// Splits [amountCents] into the strings the dialog shows: whole units and
/// exactly two fractional digits. The sign is dropped (the dialog shows it
/// with an icon). `1250` → `('12', '50')`.
(String, String) splitAmount(int amountCents) {
  final cents = amountCents.abs();
  return (
    (cents ~/ 100).toString(),
    (cents % 100).toString().padLeft(2, '0'),
  );
}

/// Parses the dialog's [whole] and [fraction] fields into a positive amount in
/// cents, or null when both are empty or the input can't be parsed (e.g. too
/// many digits).
///
/// [fraction] holds the digits after the decimal point, so a single digit is
/// read as tenths: `('12', '5')` → `1250`. Digits past the second are ignored.
int? parseAmount(String whole, String fraction) {
  final w = whole.trim();
  final f = fraction.trim();
  if (w.isEmpty && f.isEmpty) return null;

  final units = w.isEmpty ? 0 : int.tryParse(w);
  final fractionDigits = f.length > 2 ? f.substring(0, 2) : f.padRight(2, '0');
  final cents = int.tryParse(fractionDigits);
  if (units == null || cents == null) return null;

  return units * 100 + cents;
}
