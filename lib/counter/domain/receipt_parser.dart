/// Words that name the grand total, across the app's languages.
const _totalKeywords = <String>[
  'grand total',
  'amount due',
  'balance due',
  'total',
  'итого',
  'итог',
  'к оплате',
  'jemi',
  'jemy',
  // Tesseract reading "ИТОГО" and "Jemi" in the other alphabet.
  'utoto',
  'фепи',
];

/// Words that may name the total, but as often a column or another sum. Used
/// only when no [_totalKeywords] line has an amount.
const _weakTotalKeywords = <String>['всего', 'сумма', 'umumy'];

/// Lines that mention a total keyword but hold some other figure: a
/// subtotal, the tax/VAT share ("Сумма НДС" contains "сумма"), a discount, or
/// change given back. Skipped when looking for the grand total.
const _excludeKeywords = <String>[
  'subtotal',
  'sub total',
  'sub-total',
  'tax',
  'vat',
  'ндс',
  'налог',
  'скидка',
  'discount',
  'arzanlad',
  'сдача',
  'change',
  'gaýtargy',
  'gaytargy',
];

/// What the customer handed over, which is often more than the total.
const _paidKeywords = <String>[
  'наличн',
  'получено',
  'внесено',
  'cash',
  'paid',
  'tölegi',
  'tolegi',
  'nagt',
];

/// A monetary number: digits, optionally in groups of three, with an optional
/// decimal part. Used on total lines, where `1 234,56` is one amount.
final _moneyRegExp = RegExp(
  r'(?<![\d.,])(?:\d{1,3}(?:[., \u00a0]\d{3})+|\d+)(?:[.,]\d{1,2})?(?!\d)',
);

/// Like [_moneyRegExp] but without space-separated groups. Used when scanning
/// the whole receipt, where `2 500` is usually a quantity next to a price.
final _moneyNoSpaceRegExp = RegExp(
  r'(?<![\d.,])(?:\d{1,3}(?:[.,]\d{3})+|\d+)(?:[.,]\d{1,2})?(?!\d)',
);

/// Dates and times, removed before reading numbers so `16.05.2026` isn't read
/// as an amount of 16.05.
final _dateTimeRegExp = RegExp(
  r'\b\d{1,2}[./-]\d{1,2}[./-]\d{2,4}\b|\b\d{4}-\d{2}-\d{2}\b'
  r'|\b\d{1,2}:\d{2}(?::\d{2})?\b',
);

/// A token written with a 2-digit decimal part, the way receipt amounts are.
final _hasCents = RegExp(r'[.,]\d{2}$');

/// A decimal part OCR split off: `120. 00`.
final _splitCents = RegExp(r'(\d[.,]) (\d{2})(?![\d.,])');

/// An amount at the end of a line whose decimal separator OCR missed.
final _lostSeparator = RegExp(r'(?<![\d.,])(\d{1,6}) (\d{2})\s*$');

/// A line holding an amount with cents and nothing else.
final _amountOnly =
    RegExp(r'^[^\p{L}\d]*[\d., ]*\d[.,]\d{2}[^\p{L}\d]*$', unicode: true);

/// Detects the grand total among receipt text [lines]. Pure and unit-tested.
///
/// Most-confident-first: a line naming the total (and none of
/// [_excludeKeywords]) wins, taking its rightmost number, or the number on
/// the line next to it. A keyword one letter off counts too, since OCR often
/// misreads one. Otherwise the largest amount written with cents is taken,
/// leaving out what the customer paid. Bare integers are ignored in that
/// fallback: they are mostly receipt numbers, tax IDs, phone numbers and
/// quantities. Returns `null` when nothing qualifies, leaving the user to
/// type it.
double? parseTotalFromLines(List<String> lines) {
  final cleaned = [
    for (final l in lines)
      l
          .replaceAll(_dateTimeRegExp, ' ')
          .replaceAllMapped(_splitCents, (m) => '${m[1]}${m[2]}'),
  ];
  final lower = [for (final l in cleaned) l.toLowerCase()];
  bool has(int i, List<String> words) => words.any(lower[i].contains);

  // 1. A keyword line, bottom to top (totals sit near the end).
  for (final names in <bool Function(int)>[
    (i) => has(i, _totalKeywords),
    (i) => _nearlyNamesTotal(lower[i]),
    (i) => has(i, _weakTotalKeywords) && !has(i, _paidKeywords),
  ]) {
    // An amount with cents beats a bare number ("Total items: 3").
    for (final centsOnly in [true, false]) {
      for (var i = cleaned.length - 1; i >= 0; i--) {
        if (!names(i) || has(i, _excludeKeywords)) continue;
        var value = _lastNumberIn(cleaned[i], centsOnly: centsOnly);
        if (value == null && !cleaned[i].contains(RegExp(r'\d'))) {
          for (final next in [i + 1, i - 1]) {
            if (next < 0 || next >= cleaned.length) continue;
            if (!_amountOnly.hasMatch(cleaned[next])) continue;
            value ??= _lastNumberIn(cleaned[next], centsOnly: true);
          }
        }
        if (value != null) return value;
      }
    }
  }

  // 2. Fallback: the largest amount with cents anywhere on the check.
  final amounts = <double>[
    for (var i = 0; i < cleaned.length; i++)
      if (!has(i, _paidKeywords))
        for (final match in _moneyNoSpaceRegExp.allMatches(cleaned[i]))
          if (_hasCents.hasMatch(match[0]!)) _parseMoney(match[0]!) ?? 0,
  ].where((a) => a > 0).toList();
  if (amounts.isEmpty) return null;
  var largest = 0;
  for (var i = 1; i < amounts.length; i++) {
    if (amounts[i] > amounts[largest]) largest = i;
  }
  // Unless it is what was paid: receipts print total, paid, change in that
  // order, and the total and the change add up to it.
  if (largest > 0) {
    final paid = amounts[largest];
    final total = amounts[largest - 1];
    final change = amounts.skip(largest + 1);
    bool addsUp(double total) =>
        change.any((c) => (total + c - paid).abs() < 0.005);
    if (addsUp(total)) return total;
    // The total's own comma may be lost: `68 70`. Too weak a sign by itself.
    for (final line in cleaned.reversed) {
      final match = _lostSeparator.firstMatch(line);
      if (match == null) continue;
      final total = double.parse('${match[1]}.${match[2]}');
      if (total > 0 && addsUp(total)) return total;
    }
  }
  return amounts[largest];
}

final _word = RegExp(r'[\p{L}\d]+', unicode: true);

/// Whether a word of [line] is a total keyword with one letter misread,
/// missing or added: `ИТ0ГО`, `Jem`, or "Jemi" read as `фени`.
bool _nearlyNamesTotal(String line) => _word.allMatches(line).any(
      (m) => const ['итого', 'total', 'jemi', 'utoto', 'фепи']
          .any((keyword) => _oneEditApart(m[0]!, keyword)),
    );

bool _oneEditApart(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  final (short, long) = a.length <= b.length ? (a, b) : (b, a);
  var i = 0;
  while (i < short.length && short[i] == long[i]) {
    i++;
  }
  return short.length == long.length
      ? i == short.length || short.substring(i + 1) == long.substring(i + 1)
      : short.substring(i) == long.substring(i + 1);
}

/// Returns the last non-zero monetary number in [line], or `null`.
double? _lastNumberIn(String line, {required bool centsOnly}) {
  double? last;
  for (final match in _moneyRegExp.allMatches(line)) {
    final raw = match.group(0)!;
    if (centsOnly && !_hasCents.hasMatch(raw)) continue;
    final value = _parseMoney(raw);
    if (value != null && value != 0) last = value;
  }
  return last;
}

/// Normalizes a raw monetary token into a [double].
///
/// Handles `1,234.56`, `1.234,56`, `1 234,56`, `1234.56` and plain integers.
/// When both `.` and `,` appear the last one is the decimal separator; a lone
/// `,`/`.` with exactly two trailing digits is decimal, otherwise it is a
/// thousands separator.
double? _parseMoney(String raw) {
  var s = raw.replaceAll(RegExp(r'[ \u00a0]'), '');
  if (s.isEmpty) return null;

  final hasDot = s.contains('.');
  final hasComma = s.contains(',');

  if (hasDot && hasComma) {
    // The separator that appears last is the decimal point.
    final decimalIsComma = s.lastIndexOf(',') > s.lastIndexOf('.');
    if (decimalIsComma) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '');
    }
  } else if (hasComma) {
    s = _normalizeSingleSeparator(s, ',');
  } else if (hasDot) {
    s = _normalizeSingleSeparator(s, '.');
  }

  return double.tryParse(s);
}

/// Resolves a single repeated [sep]: decimal only when it appears once with
/// exactly two trailing digits, otherwise treated as a thousands separator.
String _normalizeSingleSeparator(String s, String sep) {
  final parts = s.split(sep);
  final isDecimal = parts.length == 2 && parts.last.length == 2;
  if (isDecimal) {
    return '${parts.first}.${parts.last}';
  }
  return s.replaceAll(sep, '');
}

final _columnGap = RegExp(r'\s{2,}');
final _alphanumeric = RegExp(r'[\p{L}\d]', unicode: true);
final _realContent =
    RegExp(r'\p{L}{3}|\d[.,]\d{2}|\d{3}|\d{2}\W\d{2}', unicode: true);

/// Characters with a meaning in Markdown that OCR mostly invents anyway.
final _markdownSyntax = RegExp(r'[|*`<>~\\]');
final _edgeNoise = RegExp(
  r'''^[^\p{L}\d({"№]+|[^\p{L}\d)}"%:!?.]+$''',
  unicode: true,
);

/// Lays out a receipt's recognized [text] as Markdown: rows of three or more
/// columns become a table, `label   value` rows a list with the total in bold,
/// anything else a line of its own. Rules and stray marks are dropped.
///
/// Columns are recognized by the wide gaps between them, which OCR keeps
/// (`preserve_interword_spaces`).
String receiptToMarkdown(String text) {
  final out = StringBuffer();
  final table = <List<String>>[];
  var previous = _Block.none;

  void open(_Block block) {
    if (previous != _Block.none &&
        (previous != block || block == _Block.table)) {
      out.writeln();
    }
    previous = block;
  }

  void flushTable() {
    if (table.isEmpty) return;
    // One row alone is not a table: phone numbers side by side, say.
    if (table.length == 1) {
      open(_Block.text);
      out.writeln(table.single.join(' '));
      table.clear();
      return;
    }
    final columns = table.fold(0, (n, r) => r.length > n ? r.length : n);
    final hasHeader = !table.first.any((c) => c.contains(RegExp(r'\d')));
    open(_Block.table);
    String line(List<String> row) {
      // Short rows lost a middle cell: keep the name first, the sum last.
      final gap = List.filled(columns - row.length, '');
      return '| ${[row.first, ...gap, ...row.skip(1)].join(' | ')} |';
    }

    out
      ..writeln(line(hasHeader ? table.first : List.filled(columns, '')))
      ..writeln('|${' --- |' * columns}');
    table.skip(hasHeader ? 1 : 0).map(line).forEach(out.writeln);
    table.clear();
  }

  for (final raw in text.split('\n')) {
    final cells = [
      for (final cell in raw.replaceAll(_markdownSyntax, ' ').split(_columnGap))
        if (_alphanumeric.hasMatch(cell)) cell.replaceAll(_edgeNoise, ''),
    ];
    final joined = cells.join(' ');
    if (!_realContent.hasMatch(joined)) {
      // A rule ends the table; the one under its header doesn't.
      if (table.length > 1) flushTable();
      continue;
    }
    final labelled = cells.any((c) => c.endsWith(':'));
    if (cells.length >= 3 && !labelled) {
      table.add(cells);
      continue;
    }
    // A long item name wraps onto a line of its own.
    if (cells.length == 1 && table.length > 1 && !_isTotal(joined)) {
      table.last[0] += ' $joined';
      continue;
    }
    flushTable();
    if (cells.length == 1) {
      open(_Block.text);
      out.writeln(joined);
    } else {
      open(_Block.list);
      final row = cells.first.contains(':')
          ? joined
          : '${cells.first}: ${cells.skip(1).join(' ')}';
      out.writeln(_isTotal(joined) ? '- **$row**' : '- $row');
    }
  }
  flushTable();
  return out.toString().trim();
}

enum _Block { none, text, list, table }

bool _isTotal(String line) {
  final lower = line.toLowerCase();
  return (_totalKeywords.any(lower.contains) || _nearlyNamesTotal(lower)) &&
      !_excludeKeywords.any(lower.contains);
}

final _tableRule = RegExp(r'^\|?[\s:|-]+\|?$');
final _linePrefix = RegExp(r'^\s*(?:#{1,6}\s+|[-*+]\s+|>\s?)');
final _emphasis = RegExp(r'(\*\*|__|`)(.+?)\1');

/// [markdown] as plain text, for the few lines a list row shows.
String markdownPreview(String markdown) => [
      for (final line in markdown.split('\n'))
        if (line.trim().isNotEmpty && !_tableRule.hasMatch(line.trim()))
          (line.trim().startsWith('|')
                  ? line
                      .split('|')
                      .map((c) => c.trim())
                      .where((c) => c.isNotEmpty)
                      .join(' · ')
                  : line.replaceFirst(_linePrefix, ''))
              .replaceAllMapped(_emphasis, (m) => m[2]!),
    ].where((l) => l.isNotEmpty).join('\n');
