import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/compound_file.dart';
import 'package:wallet/core/office_encryption.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';

void main() {
  // Fewer rounds than the real 100 000 keep the tests quick; the fixture
  // below covers the full count.
  Uint8List encrypt(Uint8List plain, String password) =>
      encryptOfficeFile(plain, password, spinCount: 1000);

  Uint8List workbook() => Uint8List.fromList(
        encodeBackup(
          currency: 'TMT',
          categories: const [],
          budgets: const [],
          entries: const [],
        ),
      );

  group('office encryption', () {
    test('decrypts what it encrypts, for the right password only', () {
      final plain = workbook();
      final encrypted = encrypt(plain, 'long password 🔒');

      expect(isEncryptedOfficeFile(encrypted), isTrue);
      expect(isEncryptedOfficeFile(plain), isFalse);
      expect(decryptOfficeFile(encrypted, 'long password 🔒'), plain);
      expect(
        () => decryptOfficeFile(encrypted, 'password'),
        throwsA(isA<WrongPasswordException>()),
      );
    });

    test('reads a workbook another implementation protected', () {
      // Encrypted by msoffcrypto-tool (as Excel does: AES-256, SHA-512,
      // 100 000 rounds) from an empty backup workbook.
      final file =
          File('test/fixtures/encrypted_by_msoffcrypto.xlsx').readAsBytesSync();
      final plain = decryptOfficeFile(file, 'Gapjyk-test 1');

      final backup = decodeBackup(plain);
      expect(backup.entries, isEmpty);
    });

    test('a damaged file fails its integrity check', () {
      final encrypted = encrypt(workbook(), 'pw');
      final streams = readCompoundFile(encrypted);
      final package = Uint8List.fromList(streams['EncryptedPackage']!);
      package[100] ^= 1;
      final damaged =
          writeCompoundFile({...streams, 'EncryptedPackage': package});

      expect(
        () => decryptOfficeFile(damaged, 'pw'),
        throwsA(isA<FormatException>()),
      );
    });

    test('the older "standard" encryption is reported, not misread', () {
      final file = writeCompoundFile({
        'EncryptionInfo': [3, 0, 2, 0, 0x24, 0, 0, 0],
        'EncryptedPackage': Uint8List(64),
      });
      expect(
        () => decryptOfficeFile(file, 'pw'),
        throwsA(isA<UnsupportedEncryptionException>()),
      );
    });

    test('writes the data-space streams exactly as Office does', () {
      // The reference bytes Office writes (as kept by msoffcrypto-tool and
      // herumi/msoffice).
      final streams = readCompoundFile(encrypt(workbook(), 'pw'));
      String hex(List<int> b) =>
          b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
      List<int> utf16(String s) => [
            for (final c in s.codeUnits) ...[c & 0xff, c >> 8],
          ];

      expect(
        hex(streams['\u0006DataSpaces/Version']!),
        '3c000000${hex(utf16('Microsoft.Container.DataSpaces'))}'
        '010000000100000001000000',
      );
      expect(
        hex(streams['\u0006DataSpaces/DataSpaceMap']!),
        '080000000100000068000000010000000000000020000000'
        '${hex(utf16('EncryptedPackage'))}'
        '32000000${hex(utf16('StrongEncryptionDataSpace'))}0000',
      );
      expect(
        hex(
          streams['\u0006DataSpaces/DataSpaceInfo/StrongEncryptionDataSpace']!,
        ),
        '080000000100000032000000${hex(utf16('StrongEncryptionTransform'))}'
        '0000',
      );
      expect(
        hex(
          streams['\u0006DataSpaces/TransformInfo/'
              'StrongEncryptionTransform/\u0006Primary']!,
        ),
        '58000000010000004c000000'
        '${hex(utf16('{FF9A3F03-56EF-4613-BDD5-5A41C1D07246}'))}'
        '4e000000${hex(utf16('Microsoft.Container.EncryptionTransform'))}'
        '0000010000000100000001000000000000000000000000000000'
        '04000000',
      );
    });
  });

  group('compound file', () {
    test('keeps streams of every size, in nested storages', () {
      final random = Random(7);
      Uint8List bytes(int n) =>
          Uint8List.fromList(List.generate(n, (_) => random.nextInt(256)));
      final streams = {
        'a': bytes(10),
        'b/c': bytes(4095),
        'b/d': bytes(4096),
        'b/e/f': bytes(70000),
        'empty': Uint8List(0),
        for (var i = 0; i < 20; i++) 'many/s$i': bytes(i * 300),
      };

      final read = readCompoundFile(writeCompoundFile(streams));
      expect(read.keys, unorderedEquals(streams.keys));
      for (final MapEntry(:key, :value) in streams.entries) {
        expect(read[key], value, reason: key);
      }
    });

    test('holds files past the 109 FAT sectors the header lists', () {
      // Over 7 MB needs a DIFAT sector to list the rest.
      final big = Uint8List(8 * 1024 * 1024)..fillRange(0, 1000, 7);
      final read = readCompoundFile(writeCompoundFile({'big': big}));
      expect(read['big'], big);
    });

    test('rejects what is not one', () {
      expect(
        () => readCompoundFile(Uint8List.fromList(utf8.encode('PK, no'))),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
