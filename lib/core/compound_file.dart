/// The OLE2 "compound file" container ([MS-CFB]) that holds a
/// password-protected Office file: a small file system of storages
/// (folders) and streams (files) inside one file.
///
/// Only what an encrypted workbook needs: writing a version 3 file (512-byte
/// sectors) from a set of streams, and reading streams back from version 3
/// or 4 files. Stream paths use `/` between storage names.
library;

import 'dart:math';
import 'dart:typed_data';

const _signature = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];

const _freeSect = 0xFFFFFFFF;
const _endOfChain = 0xFFFFFFFE;
const _fatSect = 0xFFFFFFFD;
const _difSect = 0xFFFFFFFC;
const _noStream = 0xFFFFFFFF;

const _sectorSize = 512;
const _miniSectorSize = 64;

/// Streams smaller than this live in the mini stream.
const _miniStreamCutoff = 4096;

const _typeStorage = 1;
const _typeStream = 2;
const _typeRoot = 5;
const _red = 0;
const _black = 1;

/// Whether [bytes] start like a compound file (an encrypted Office file, or
/// a pre-2007 `.xls`).
bool isCompoundFile(List<int> bytes) {
  if (bytes.length < _signature.length) return false;
  for (var i = 0; i < _signature.length; i++) {
    if (bytes[i] != _signature[i]) return false;
  }
  return true;
}

/// A compound file holding [streams], keyed by path (`a/b/c` is stream `c`
/// in storage `b` in storage `a`). Storages are created as the paths need.
Uint8List writeCompoundFile(Map<String, List<int>> streams) {
  final root = _Node('Root Entry', _typeRoot);
  for (final MapEntry(key: path, value: data) in streams.entries) {
    final parts = path.split('/');
    var parent = root;
    for (final name in parts.take(parts.length - 1)) {
      parent = parent.children.putIfAbsent(
        name,
        () => _Node(name, _typeStorage),
      );
    }
    parent.children[parts.last] = _Node(parts.last, _typeStream)
      ..data = data is Uint8List ? data : Uint8List.fromList(data);
  }

  // Directory order: depth-first, so every node gets an id.
  final nodes = <_Node>[];
  void number(_Node node) {
    node.id = nodes.length;
    nodes.add(node);
    node.children.values.forEach(number);
  }

  number(root);

  // Small streams go to the mini stream, in 64-byte mini sectors.
  final mini = BytesBuilder();
  final miniFat = <int>[];
  final big = <_Node>[];
  for (final node in nodes.where((n) => n.type == _typeStream)) {
    final data = node.data!;
    if (data.length >= _miniStreamCutoff) {
      big.add(node);
      continue;
    }
    if (data.isEmpty) {
      node.start = _endOfChain;
      continue;
    }
    final count = (data.length + _miniSectorSize - 1) ~/ _miniSectorSize;
    node.start = miniFat.length;
    for (var i = 0; i < count; i++) {
      miniFat.add(i == count - 1 ? _endOfChain : miniFat.length + 1);
    }
    mini
      ..add(data)
      ..add(Uint8List(count * _miniSectorSize - data.length));
  }
  final miniStream = mini.takeBytes();

  int sectorsFor(int bytes) => (bytes + _sectorSize - 1) ~/ _sectorSize;
  final directorySectors = sectorsFor(nodes.length * 128);
  final miniFatSectors = sectorsFor(miniFat.length * 4);
  final miniStreamSectors = sectorsFor(miniStream.length);
  var dataSectors = directorySectors + miniFatSectors + miniStreamSectors;
  for (final node in big) {
    dataSectors += sectorsFor(node.data!.length);
  }

  // The FAT describes every sector, its own and the DIFAT's included; the
  // header lists the first 109 FAT sectors, DIFAT sectors the rest.
  var fatSectors = 0;
  var difatSectors = 0;
  while (true) {
    final total = dataSectors + fatSectors + difatSectors;
    final needFat = (total + 127) ~/ 128;
    final needDifat = needFat <= 109 ? 0 : (needFat - 109 + 126) ~/ 127;
    if (needFat == fatSectors && needDifat == difatSectors) break;
    fatSectors = needFat;
    difatSectors = needDifat;
  }

  final fat = List<int>.filled(fatSectors * 128, _freeSect);
  var next = 0;
  int chain(int count) {
    if (count == 0) return _endOfChain;
    final start = next;
    for (var i = 0; i < count; i++) {
      fat[next] = i == count - 1 ? _endOfChain : next + 1;
      next++;
    }
    return start;
  }

  final out = BytesBuilder();
  final directoryStart = chain(directorySectors);
  final miniFatStart = chain(miniFatSectors);
  root
    ..start = chain(miniStreamSectors)
    ..size = miniStream.length;
  for (final node in big) {
    node.start = chain(sectorsFor(node.data!.length));
  }
  final fatStart = next;
  for (var i = 0; i < fatSectors; i++) {
    fat[next++] = _fatSect;
  }
  final difatStart = next;
  for (var i = 0; i < difatSectors; i++) {
    fat[next++] = _difSect;
  }

  // Header.
  final header = ByteData(_sectorSize);
  for (var i = 0; i < 8; i++) {
    header.setUint8(i, _signature[i]);
  }
  header
    ..setUint16(24, 0x003E, Endian.little)
    ..setUint16(26, 3, Endian.little)
    ..setUint16(28, 0xFFFE, Endian.little)
    ..setUint16(30, 9, Endian.little)
    ..setUint16(32, 6, Endian.little)
    ..setUint32(44, fatSectors, Endian.little)
    ..setUint32(48, directoryStart, Endian.little)
    ..setUint32(56, _miniStreamCutoff, Endian.little)
    ..setUint32(
      60,
      miniFatSectors == 0 ? _endOfChain : miniFatStart,
      Endian.little,
    )
    ..setUint32(64, miniFatSectors, Endian.little)
    ..setUint32(
      68,
      difatSectors == 0 ? _endOfChain : difatStart,
      Endian.little,
    )
    ..setUint32(72, difatSectors, Endian.little);
  for (var i = 0; i < 109; i++) {
    header.setUint32(
      76 + i * 4,
      i < fatSectors ? fatStart + i : _freeSect,
      Endian.little,
    );
  }
  out.add(header.buffer.asUint8List());

  // Directory, in the sectors chained first.
  _linkSiblings(root);
  final directory = ByteData(directorySectors * _sectorSize);
  for (var i = 0; i < directorySectors * 4; i++) {
    final at = i * 128;
    if (i >= nodes.length) {
      // Unused entries: no name, no links.
      directory
        ..setUint32(at + 68, _noStream, Endian.little)
        ..setUint32(at + 72, _noStream, Endian.little)
        ..setUint32(at + 76, _noStream, Endian.little);
      continue;
    }
    nodes[i].writeTo(directory, at);
  }
  out.add(directory.buffer.asUint8List());

  final miniFatBytes = ByteData(miniFatSectors * _sectorSize);
  for (var i = 0; i < miniFatSectors * 128; i++) {
    miniFatBytes.setUint32(
      i * 4,
      i < miniFat.length ? miniFat[i] : _freeSect,
      Endian.little,
    );
  }
  out
    ..add(miniFatBytes.buffer.asUint8List())
    ..add(_padded(miniStream));
  for (final node in big) {
    out.add(_padded(node.data!));
  }

  final fatBytes = ByteData(fatSectors * _sectorSize);
  for (var i = 0; i < fat.length; i++) {
    fatBytes.setUint32(i * 4, fat[i], Endian.little);
  }
  out.add(fatBytes.buffer.asUint8List());

  final difatBytes = ByteData(difatSectors * _sectorSize);
  for (var d = 0; d < difatSectors; d++) {
    for (var i = 0; i < 127; i++) {
      final fatIndex = 109 + d * 127 + i;
      difatBytes.setUint32(
        d * _sectorSize + i * 4,
        fatIndex < fatSectors ? fatStart + fatIndex : _freeSect,
        Endian.little,
      );
    }
    difatBytes.setUint32(
      d * _sectorSize + 508,
      d == difatSectors - 1 ? _endOfChain : difatStart + d + 1,
      Endian.little,
    );
  }
  out.add(difatBytes.buffer.asUint8List());
  return out.takeBytes();
}

Uint8List _padded(Uint8List data) {
  final rest = data.length % _sectorSize;
  if (rest == 0) return data;
  return Uint8List(data.length + _sectorSize - rest)..setAll(0, data);
}

/// Links each storage's children into a balanced red-black tree, ordered
/// the way the format compares names: shorter first, then by upper case.
void _linkSiblings(_Node node) {
  final sorted = node.children.values.toList()
    ..sort((a, b) => _compareNames(a.name, b.name));
  var maxDepth = 0;
  _Node? build(int from, int to, int depth) {
    if (from > to) return null;
    final mid = (from + to) ~/ 2;
    final n = sorted[mid]..depth = depth;
    maxDepth = max(maxDepth, depth);
    n
      ..left = build(from, mid - 1, depth + 1)
      ..right = build(mid + 1, to, depth + 1);
    return n;
  }

  node.child = build(0, sorted.length - 1, 0);
  // A tree built this way has its leaves on the last two levels: black
  // everywhere but a red bottom level keeps every path's black count equal.
  for (final n in sorted) {
    n.color = n.depth == maxDepth && maxDepth > 0 ? _red : _black;
    _linkSiblings(n);
  }
}

int _compareNames(String a, String b) {
  if (a.length != b.length) return a.length.compareTo(b.length);
  return a.toUpperCase().compareTo(b.toUpperCase());
}

class _Node {
  _Node(this.name, this.type);

  final String name;
  final int type;
  final Map<String, _Node> children = {};
  Uint8List? data;
  int id = 0;
  int start = 0;
  int? size;
  int depth = 0;
  int color = _black;
  _Node? left;
  _Node? right;
  _Node? child;

  void writeTo(ByteData out, int at) {
    final units = name.codeUnits;
    if (units.length > 31) {
      throw ArgumentError.value(name, 'name', 'longer than 31 characters');
    }
    for (var i = 0; i < units.length; i++) {
      out.setUint16(at + i * 2, units[i], Endian.little);
    }
    out
      ..setUint16(at + 64, (units.length + 1) * 2, Endian.little)
      ..setUint8(at + 66, type)
      ..setUint8(at + 67, type == _typeRoot ? _black : color)
      ..setUint32(at + 68, left?.id ?? _noStream, Endian.little)
      ..setUint32(at + 72, right?.id ?? _noStream, Endian.little)
      ..setUint32(at + 76, child?.id ?? _noStream, Endian.little)
      ..setUint32(
        at + 116,
        type == _typeStorage ? 0 : start,
        Endian.little,
      )
      ..setUint32(
        at + 120,
        type == _typeStream ? data!.length : (size ?? 0),
        Endian.little,
      );
  }
}

/// The streams of the compound file [bytes], by path. Throws a
/// [FormatException] when [bytes] are not a readable compound file.
Map<String, Uint8List> readCompoundFile(Uint8List bytes) {
  if (!isCompoundFile(bytes) || bytes.length < 512) {
    throw const FormatException('Not a compound file');
  }
  final data = ByteData.sublistView(bytes);
  int u32(int at) => data.getUint32(at, Endian.little);

  final sectorSize = 1 << data.getUint16(30, Endian.little);
  final miniSize = 1 << data.getUint16(32, Endian.little);
  if (sectorSize != 512 && sectorSize != 4096) {
    throw const FormatException('Unsupported sector size');
  }
  final cutoff = u32(56);
  final sectorCount = (bytes.length - sectorSize) ~/ sectorSize + 1;
  int offset(int sector) => (sector + 1) * sectorSize;

  // FAT sector locations: 109 in the header, the rest in DIFAT sectors.
  final fatLocations = <int>[
    for (var i = 0; i < 109; i++)
      if (u32(76 + i * 4) case final s when s < _difSect) s,
  ];
  var difat = u32(68);
  for (var guard = 0; difat < _difSect && guard < sectorCount; guard++) {
    final at = offset(difat);
    for (var i = 0; i < sectorSize ~/ 4 - 1; i++) {
      final s = u32(at + i * 4);
      if (s < _difSect) fatLocations.add(s);
    }
    difat = u32(at + sectorSize - 4);
  }
  final fat = <int>[
    for (final s in fatLocations)
      for (var i = 0; i < sectorSize ~/ 4; i++) u32(offset(s) + i * 4),
  ];

  Uint8List readChain(int start, int? length) {
    final out = BytesBuilder(copy: false);
    var sector = start;
    for (var guard = 0; sector < _difSect; guard++) {
      if (guard > fat.length || sector >= fat.length) {
        throw const FormatException('Broken sector chain');
      }
      final at = offset(sector);
      if (at + sectorSize > bytes.length) {
        out.add(Uint8List.sublistView(bytes, at));
      } else {
        out.add(Uint8List.sublistView(bytes, at, at + sectorSize));
      }
      sector = fat[sector];
    }
    final all = out.takeBytes();
    if (length == null) return all;
    if (length > all.length) {
      throw const FormatException('Stream longer than its chain');
    }
    return Uint8List.sublistView(all, 0, length);
  }

  final directory = readChain(u32(48), null);
  final entries = ByteData.sublistView(directory);
  final entryCount = directory.length ~/ 128;
  String nameOf(int id) {
    final at = id * 128;
    final length = entries.getUint16(at + 64, Endian.little);
    final units = [
      for (var i = 0; i < max(0, length ~/ 2 - 1); i++)
        entries.getUint16(at + i * 2, Endian.little),
    ];
    return String.fromCharCodes(units);
  }

  int field(int id, int offset) =>
      entries.getUint32(id * 128 + offset, Endian.little);
  int typeOf(int id) => entries.getUint8(id * 128 + 66);
  int sizeOf(int id) => field(id, 120);

  final miniStream = readChain(field(0, 116), sizeOf(0));
  final miniFatBytes = u32(64) == 0 ? Uint8List(0) : readChain(u32(60), null);
  final miniFat = ByteData.sublistView(miniFatBytes);

  Uint8List readMini(int start, int length) {
    final out = BytesBuilder(copy: false);
    var sector = start;
    for (var guard = 0; sector < _difSect; guard++) {
      final at = sector * miniSize;
      if (guard > miniFatBytes.length ~/ 4 ||
          at + miniSize > miniStream.length) {
        throw const FormatException('Broken mini stream chain');
      }
      out.add(Uint8List.sublistView(miniStream, at, at + miniSize));
      sector = miniFat.getUint32(sector * 4, Endian.little);
    }
    final all = out.takeBytes();
    if (length > all.length) {
      throw const FormatException('Stream longer than its chain');
    }
    return Uint8List.sublistView(all, 0, length);
  }

  final streams = <String, Uint8List>{};
  final seen = <int>{};
  void walk(int id, String prefix) {
    if (id == _noStream || id >= entryCount || !seen.add(id)) return;
    walk(field(id, 68), prefix);
    final name = nameOf(id);
    final type = typeOf(id);
    if (type == _typeStream) {
      final size = sizeOf(id);
      streams['$prefix$name'] = size < cutoff
          ? readMini(field(id, 116), size)
          : readChain(field(id, 116), size);
    } else if (type == _typeStorage) {
      walk(field(id, 76), '$prefix$name/');
    }
    walk(field(id, 72), prefix);
  }

  walk(field(0, 76), '');
  return streams;
}

/// [text] as the format's length-prefixed UTF-16 string: a 4-byte byte
/// count, the characters, then zero padding to a multiple of 4.
List<int> unicodeLengthPrefixed(String text) {
  final units = text.codeUnits;
  final out = ByteData(4 + units.length * 2 + (units.length.isOdd ? 2 : 0))
    ..setUint32(0, units.length * 2, Endian.little);
  for (var i = 0; i < units.length; i++) {
    out.setUint16(4 + i * 2, units[i], Endian.little);
  }
  return out.buffer.asUint8List();
}
