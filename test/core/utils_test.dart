import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/utils.dart';

void main() {
  group('Utils test', () {
    test('Test for isSameWeek function', () {
      final datetime1 = DateTime(2024, 3, 27, 12);
      final datetime2 = DateTime(2024, 3, 25);

      expect(
        true,
        equals(
          isSameWeek(datetime1, datetime2),
        ),
      );
    });

    test('Test for isSameWeek function if not equal', () {
      final datetime1 = DateTime(2024, 3, 19);
      final datetime2 = DateTime(2024, 3, 25);

      expect(
        true,
        equals(
          isNot(isSameWeek(datetime1, datetime2)),
        ),
      );
    });

    test('isSameWeek holds across a daylight-saving change', () {
      // Meaningful when run under a zone with DST, e.g.
      // TZ=America/New_York flutter test test/core/utils_test.dart:
      // subtracting 24-hour days from Sun 23:30 after the November fall-back
      // resolved that week's Monday to Tuesday.
      expect(
        isSameWeek(DateTime(2026, 11, 1, 23, 30), DateTime(2026, 10, 26, 10)),
        isTrue,
      );
      expect(
        isSameWeek(DateTime(2026, 3, 9, 0, 30), DateTime(2026, 3, 15, 23)),
        isTrue,
      );
      expect(
        isSameWeek(DateTime(2026, 3, 8, 23), DateTime(2026, 3, 9, 0, 30)),
        isFalse,
      );
    });

    test('isSameWeek honours the first day of the week', () {
      final sunday = DateTime(2026, 12, 6);
      final monday = DateTime(2026, 12, 7);
      expect(isSameWeek(sunday, monday), isFalse);
      expect(
        isSameWeek(sunday, monday, firstWeekday: DateTime.sunday),
        isTrue,
      );
      expect(
        isSameWeek(
          DateTime(2026, 12, 11),
          DateTime(2026, 12, 12),
          firstWeekday: DateTime.saturday,
        ),
        isFalse,
      );
    });
  });
}
