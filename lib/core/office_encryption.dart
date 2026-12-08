/// Password protection for `.xlsx` files, as Excel does it ("Encrypt with
/// Password"): ECMA-376 agile encryption ([MS-OFFCRYPTO] 2.3.4.10–15),
/// AES-256 keyed from the password by 100 000 rounds of SHA-512, in a
/// compound file. Excel, LibreOffice and Numbers open the result after
/// asking for the password, so an encrypted backup is still a spreadsheet.
///
/// Reads what Excel writes with any of its agile settings; the older
/// "standard" encryption (Office 2007) is not supported.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';
import 'package:wallet/core/compound_file.dart';
import 'package:xml/xml.dart';

/// The password does not open the file.
class WrongPasswordException implements Exception {
  const WrongPasswordException();
}

/// The file is encrypted in a way this reader does not handle.
class UnsupportedEncryptionException implements Exception {
  const UnsupportedEncryptionException(this.reason);

  final String reason;

  @override
  String toString() => 'UnsupportedEncryptionException: $reason';
}

const _keyDataNs = 'http://schemas.microsoft.com/office/2006/encryption';
const _passwordNs =
    'http://schemas.microsoft.com/office/2006/keyEncryptor/password';

// Block keys from [MS-OFFCRYPTO] 2.3.4.11–14.
const _verifierInputBlock = [0xfe, 0xa7, 0xd2, 0x76, 0x3b, 0x4b, 0x9e, 0x79];
const _verifierHashBlock = [0xd7, 0xaa, 0x0f, 0x6d, 0x30, 0x61, 0x34, 0x4e];
const _keyValueBlock = [0x14, 0x6e, 0x0b, 0xe7, 0xab, 0xac, 0xd0, 0xd6];
const _hmacKeyBlock = [0x5f, 0xb2, 0xad, 0x01, 0x0c, 0xb9, 0xe1, 0xf6];
const _hmacValueBlock = [0xa0, 0x67, 0x7f, 0x02, 0xb2, 0x2c, 0x84, 0x33];

const _segmentSize = 4096;

/// Whether [bytes] look like a password-protected Office file. Only a
/// cheap check of the container; [decryptOfficeFile] tells for sure.
bool isEncryptedOfficeFile(List<int> bytes) => isCompoundFile(bytes);

/// [package] (the bytes of an `.xlsx`) protected with [password]. Takes a
/// noticeable fraction of a second by design: run it off the UI thread.
/// [random] and [spinCount] are for tests.
Uint8List encryptOfficeFile(
  Uint8List package,
  String password, {
  Random? random,
  int spinCount = 100000,
}) {
  final rnd = random ?? Random.secure();
  Uint8List randomBytes(int n) =>
      Uint8List.fromList(List.generate(n, (_) => rnd.nextInt(256)));
  const params = _Params(
    hash: 'SHA512',
    hashSize: 64,
    keyBits: 256,
    blockSize: 16,
  );

  final keyDataSalt = randomBytes(16);
  final passwordSalt = randomBytes(16);
  final secretKey = randomBytes(params.keyBits ~/ 8);
  final verifierInput = randomBytes(16);
  final hmacKey = randomBytes(params.hashSize);

  // The package, in 4096-byte segments each with its own IV.
  final payload = _cryptSegments(
    package,
    secretKey,
    keyDataSalt,
    params,
    encrypt: true,
  );
  final encryptedPackage = BytesBuilder(copy: false)
    ..add(_uint64(package.length))
    ..add(payload);
  final packageStream = encryptedPackage.takeBytes();

  // Integrity: an HMAC of the whole encrypted stream.
  final hmac = _hmac(params, hmacKey, packageStream);
  final encryptedHmacKey = _aesCbc(
    secretKey,
    _blockIv(params, keyDataSalt, _hmacKeyBlock),
    _pad(hmacKey, params.blockSize),
    encrypt: true,
  );
  final encryptedHmacValue = _aesCbc(
    secretKey,
    _blockIv(params, keyDataSalt, _hmacValueBlock),
    _pad(hmac, params.blockSize),
    encrypt: true,
  );

  // The password check and the secret key, each under a password key.
  final iterated = _iteratedHash(params, passwordSalt, password, spinCount);
  Uint8List passwordKey(List<int> block) =>
      _fit(_hash(params, [...iterated, ...block]), params.keyBits ~/ 8, 0x36);
  final encryptedVerifierInput = _aesCbc(
    passwordKey(_verifierInputBlock),
    passwordSalt,
    _pad(verifierInput, params.blockSize),
    encrypt: true,
  );
  final encryptedVerifierHash = _aesCbc(
    passwordKey(_verifierHashBlock),
    passwordSalt,
    _pad(_hash(params, verifierInput), params.blockSize),
    encrypt: true,
  );
  final encryptedKeyValue = _aesCbc(
    passwordKey(_keyValueBlock),
    passwordSalt,
    secretKey,
    encrypt: true,
  );

  String b64(List<int> b) => base64.encode(b);
  final common = 'saltSize="16" blockSize="${params.blockSize}" '
      'keyBits="${params.keyBits}" hashSize="${params.hashSize}" '
      'cipherAlgorithm="AES" cipherChaining="ChainingModeCBC" '
      'hashAlgorithm="${params.hash}"';
  final xml = [
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\r\n',
    '<encryption xmlns="$_keyDataNs" xmlns:p="$_passwordNs">',
    '<keyData $common saltValue="${b64(keyDataSalt)}"/>',
    '<dataIntegrity encryptedHmacKey="${b64(encryptedHmacKey)}" ',
    'encryptedHmacValue="${b64(encryptedHmacValue)}"/>',
    '<keyEncryptors><keyEncryptor uri="$_passwordNs">',
    '<p:encryptedKey spinCount="$spinCount" $common ',
    'saltValue="${b64(passwordSalt)}" ',
    'encryptedVerifierHashInput="${b64(encryptedVerifierInput)}" ',
    'encryptedVerifierHashValue="${b64(encryptedVerifierHash)}" ',
    'encryptedKeyValue="${b64(encryptedKeyValue)}"/>',
    '</keyEncryptor></keyEncryptors></encryption>',
  ].join();
  final info = BytesBuilder(copy: false)
    // Version 4.4 (agile), then the reserved flags Excel writes.
    ..add([4, 0, 4, 0, 0x40, 0, 0, 0])
    ..add(utf8.encode(xml));

  return writeCompoundFile({
    // The data-space description Office expects beside the two streams.
    '\u0006DataSpaces/Version': _dataSpacesVersion(),
    '\u0006DataSpaces/DataSpaceMap': _dataSpaceMap(),
    '\u0006DataSpaces/DataSpaceInfo/StrongEncryptionDataSpace':
        _strongEncryptionDataSpace(),
    '\u0006DataSpaces/TransformInfo/StrongEncryptionTransform/\u0006Primary':
        _primaryTransform(),
    'EncryptionInfo': info.takeBytes(),
    'EncryptedPackage': packageStream,
  });
}

/// The `.xlsx` bytes inside the protected [file]. Throws
/// [WrongPasswordException] for a wrong [password],
/// [UnsupportedEncryptionException] for encryption it can't read, and
/// [FormatException] for a damaged file.
Uint8List decryptOfficeFile(Uint8List file, String password) {
  final streams = readCompoundFile(file);
  final info = streams['EncryptionInfo'];
  final packageStream = streams['EncryptedPackage'];
  if (info == null || packageStream == null || info.length < 8) {
    throw const FormatException('Not an encrypted Office file');
  }
  final major = info[0] | info[1] << 8;
  final minor = info[2] | info[3] << 8;
  if (major != 4 || minor != 4) {
    throw UnsupportedEncryptionException('version $major.$minor');
  }

  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(utf8.decode(info.sublist(8)));
  } on Object {
    throw const FormatException('Unreadable encryption header');
  }
  final keyData = doc.findAllElements('keyData', namespace: _keyDataNs).first;
  final integrity =
      doc.findAllElements('dataIntegrity', namespace: _keyDataNs).firstOrNull;
  final encryptedKey =
      doc.findAllElements('encryptedKey', namespace: _passwordNs).firstOrNull;
  if (encryptedKey == null) {
    throw const UnsupportedEncryptionException('no password key');
  }

  final keyParams = _Params.of(keyData);
  final passwordParams = _Params.of(encryptedKey);
  Uint8List attr(XmlElement e, String name) {
    final value = e.getAttribute(name);
    if (value == null) throw FormatException('Missing $name');
    return base64.decode(value);
  }

  // The password check.
  final passwordSalt = attr(encryptedKey, 'saltValue');
  final spinCount = int.parse(encryptedKey.getAttribute('spinCount') ?? '0');
  final iterated =
      _iteratedHash(passwordParams, passwordSalt, password, spinCount);
  Uint8List passwordKey(List<int> block) => _fit(
        _hash(passwordParams, [...iterated, ...block]),
        passwordParams.keyBits ~/ 8,
        0x36,
      );
  final iv = _fit(passwordSalt, passwordParams.blockSize, 0x36);
  final verifierInput = _aesCbc(
    passwordKey(_verifierInputBlock),
    iv,
    attr(encryptedKey, 'encryptedVerifierHashInput'),
    encrypt: false,
  );
  final verifierHash = _aesCbc(
    passwordKey(_verifierHashBlock),
    iv,
    attr(encryptedKey, 'encryptedVerifierHashValue'),
    encrypt: false,
  );
  final expected = _hash(passwordParams, verifierInput.sublist(0, 16));
  if (!_equal(verifierHash.sublist(0, expected.length), expected)) {
    throw const WrongPasswordException();
  }

  final secretKey = _aesCbc(
    passwordKey(_keyValueBlock),
    iv,
    attr(encryptedKey, 'encryptedKeyValue'),
    encrypt: false,
  ).sublist(0, keyParams.keyBits ~/ 8);
  final keyDataSalt = attr(keyData, 'saltValue');

  if (integrity != null) {
    final hmacKey = _aesCbc(
      secretKey,
      _blockIv(keyParams, keyDataSalt, _hmacKeyBlock),
      attr(integrity, 'encryptedHmacKey'),
      encrypt: false,
    ).sublist(0, keyParams.hashSize);
    final hmacValue = _aesCbc(
      secretKey,
      _blockIv(keyParams, keyDataSalt, _hmacValueBlock),
      attr(integrity, 'encryptedHmacValue'),
      encrypt: false,
    ).sublist(0, keyParams.hashSize);
    if (!_equal(_hmac(keyParams, hmacKey, packageStream), hmacValue)) {
      throw const FormatException('The encrypted backup is damaged');
    }
  }

  if (packageStream.length < 8) {
    throw const FormatException('Empty encrypted package');
  }
  final size =
      ByteData.sublistView(packageStream, 0, 8).getUint64(0, Endian.little);
  final payload = Uint8List.sublistView(packageStream, 8);
  if (payload.length % keyParams.blockSize != 0 || size > payload.length) {
    throw const FormatException('Truncated encrypted package');
  }
  final plain = _cryptSegments(
    payload,
    secretKey,
    keyDataSalt,
    keyParams,
    encrypt: false,
  );
  return Uint8List.sublistView(plain, 0, size);
}

/// Cipher and hash settings from one of the header's elements.
class _Params {
  const _Params({
    required this.hash,
    required this.hashSize,
    required this.keyBits,
    required this.blockSize,
  });

  factory _Params.of(XmlElement e) {
    final cipher = e.getAttribute('cipherAlgorithm');
    final chaining = e.getAttribute('cipherChaining');
    if (cipher != 'AES' || chaining != 'ChainingModeCBC') {
      throw UnsupportedEncryptionException('$cipher $chaining');
    }
    final params = _Params(
      hash: e.getAttribute('hashAlgorithm') ?? '',
      hashSize: int.tryParse(e.getAttribute('hashSize') ?? '') ?? 0,
      keyBits: int.tryParse(e.getAttribute('keyBits') ?? '') ?? 0,
      blockSize: int.tryParse(e.getAttribute('blockSize') ?? '') ?? 0,
    );
    if (![128, 192, 256].contains(params.keyBits) || params.blockSize != 16) {
      throw UnsupportedEncryptionException('AES-${params.keyBits}');
    }
    params.digest(); // Throws for an unknown hash.
    return params;
  }

  final String hash;
  final int hashSize;
  final int keyBits;
  final int blockSize;

  Digest digest() => switch (hash) {
        'SHA1' => SHA1Digest(),
        'SHA256' => SHA256Digest(),
        'SHA384' => SHA384Digest(),
        'SHA512' => SHA512Digest(),
        _ => throw UnsupportedEncryptionException(hash),
      };
}

Uint8List _hash(_Params p, List<int> data) =>
    p.digest().process(data is Uint8List ? data : Uint8List.fromList(data));

Uint8List _hmac(_Params p, Uint8List key, Uint8List data) {
  final mac = HMac.withDigest(p.digest())..init(KeyParameter(key));
  return mac.process(data);
}

/// H(salt + password), then [spinCount] rounds of H(round + previous).
Uint8List _iteratedHash(
  _Params p,
  Uint8List salt,
  String password,
  int spinCount,
) {
  final digest = p.digest();
  final passwordBytes = Uint8List(password.length * 2);
  for (var i = 0; i < password.length; i++) {
    passwordBytes[i * 2] = password.codeUnitAt(i) & 0xff;
    passwordBytes[i * 2 + 1] = password.codeUnitAt(i) >> 8;
  }
  var h = digest.process(Uint8List.fromList([...salt, ...passwordBytes]));
  final buffer = Uint8List(4 + h.length);
  final out = Uint8List(h.length);
  for (var i = 0; i < spinCount; i++) {
    buffer
      ..[0] = i & 0xff
      ..[1] = (i >> 8) & 0xff
      ..[2] = (i >> 16) & 0xff
      ..[3] = (i >> 24) & 0xff
      ..setRange(4, buffer.length, h);
    digest
      ..reset()
      ..update(buffer, 0, buffer.length)
      ..doFinal(out, 0);
    h = Uint8List.fromList(out);
  }
  return h;
}

/// The IV for a key-data block: H(salt + block), cut to the block size.
Uint8List _blockIv(_Params p, Uint8List salt, List<int> block) =>
    _fit(_hash(p, [...salt, ...block]), p.blockSize, 0x36);

/// [data] cut or padded (with [fill]) to [length] bytes.
Uint8List _fit(Uint8List data, int length, int fill) {
  if (data.length >= length) return Uint8List.sublistView(data, 0, length);
  return Uint8List(length)
    ..fillRange(0, length, fill)
    ..setAll(0, data);
}

/// [data] zero-padded to a multiple of [blockSize].
Uint8List _pad(Uint8List data, int blockSize) {
  final rest = data.length % blockSize;
  if (rest == 0) return data;
  return Uint8List(data.length + blockSize - rest)..setAll(0, data);
}

Uint8List _aesCbc(
  Uint8List key,
  Uint8List iv,
  Uint8List data, {
  required bool encrypt,
}) {
  if (data.length % 16 != 0) {
    throw const FormatException('Encrypted value is not whole blocks');
  }
  final cipher = CBCBlockCipher(AESEngine())
    ..init(encrypt, ParametersWithIV(KeyParameter(key), iv));
  final out = Uint8List(data.length);
  for (var at = 0; at < data.length; at += 16) {
    cipher.processBlock(data, at, out, at);
  }
  return out;
}

/// Each 4096-byte segment of [data] through AES-CBC, with IV
/// H(salt + segment number). Encrypting pads the last segment to whole
/// blocks.
Uint8List _cryptSegments(
  Uint8List data,
  Uint8List key,
  Uint8List salt,
  _Params p, {
  required bool encrypt,
}) {
  final out = BytesBuilder(copy: false);
  for (var i = 0, at = 0; at < data.length; i++, at += _segmentSize) {
    final end = min(at + _segmentSize, data.length);
    final segment = Uint8List.sublistView(data, at, end);
    final iv = _fit(_hash(p, [...salt, ..._uint32(i)]), p.blockSize, 0x36);
    out.add(
      _aesCbc(
        key,
        iv,
        encrypt ? _pad(segment, p.blockSize) : segment,
        encrypt: encrypt,
      ),
    );
  }
  return out.takeBytes();
}

List<int> _uint32(int v) => [
      v & 0xff,
      (v >> 8) & 0xff,
      (v >> 16) & 0xff,
      (v >> 24) & 0xff,
    ];

Uint8List _uint64(int v) =>
    (ByteData(8)..setUint64(0, v, Endian.little)).buffer.asUint8List();

/// Constant-time comparison, so a wrong guess learns nothing from timing.
bool _equal(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

// The \x06DataSpaces streams ([MS-OFFCRYPTO] 2.1–2.2): which transform
// (encryption) applies to the EncryptedPackage stream.

/// Reader, updater and writer versions, each 1.0.
const _versions = [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0];

List<int> _dataSpacesVersion() => [
      ...unicodeLengthPrefixed('Microsoft.Container.DataSpaces'),
      ..._versions,
    ];

List<int> _dataSpaceMap() {
  final entry = [
    ..._uint32(1), // One reference component:
    ..._uint32(0), // a stream,
    ...unicodeLengthPrefixed('EncryptedPackage'),
    ...unicodeLengthPrefixed('StrongEncryptionDataSpace'),
  ];
  return [
    ..._uint32(8), // Header length
    ..._uint32(1), // One entry
    ..._uint32(entry.length + 4),
    ...entry,
  ];
}

List<int> _strongEncryptionDataSpace() => [
      ..._uint32(8), // Header length
      ..._uint32(1), // One transform
      ...unicodeLengthPrefixed('StrongEncryptionTransform'),
    ];

List<int> _primaryTransform() {
  final header = [
    ..._uint32(1), // Transform type
    ...unicodeLengthPrefixed('{FF9A3F03-56EF-4613-BDD5-5A41C1D07246}'),
  ];
  return [
    ..._uint32(header.length + 4),
    ...header,
    ...unicodeLengthPrefixed('Microsoft.Container.EncryptionTransform'),
    ..._versions,
    ..._uint32(0), // Encryption name: empty
    ..._uint32(0), // Block size
    ..._uint32(0), // Cipher mode
    ..._uint32(4), // Reserved
  ];
}
