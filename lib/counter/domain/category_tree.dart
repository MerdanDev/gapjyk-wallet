import 'package:wallet/counter/domain/counter_category.dart';

/// [categories] as they are shown: each top-level category, in list order,
/// followed by its subcategories in list order. A subcategory whose parent
/// is not in [categories] is shown as top-level.
List<CounterCategory> treeOrder(List<CounterCategory> categories) {
  final uuids = {for (final c in categories) c.uuid};
  final children = <String, List<CounterCategory>>{};
  final roots = <CounterCategory>[];
  for (final c in categories) {
    final parent = c.parentUuid;
    if (parent != null && parent != c.uuid && uuids.contains(parent)) {
      (children[parent] ??= []).add(c);
    } else {
      roots.add(c);
    }
  }
  return [
    for (final root in roots) ...[root, ...?children[root.uuid]],
  ];
}

/// The uuids of [rows] (a [treeOrder] list) after the row at [from] is
/// dragged to [to], as `ReorderableListView.onReorder` reports them (so [to]
/// counts the dragged row still in place). A top-level category moves with
/// its subcategories and lands between two groups; a subcategory moves only
/// among its siblings. Its parent is changed by editing it instead.
List<String> moveInTree(List<CounterCategory> rows, int from, int to) {
  final uuids = [for (final r in rows) r.uuid];
  final inRows = uuids.toSet();
  bool isRoot(CounterCategory c) =>
      c.parentUuid == null || !inRows.contains(c.parentUuid);

  final moved = rows[from];
  final rest = [...rows]..removeAt(from);
  final at = to > from ? to - 1 : to;
  // The row the dragged one is dropped in front of; null at the end.
  final before = at < rest.length ? rest[at] : null;

  if (isRoot(moved)) {
    final groups = <List<CounterCategory>>[];
    for (final r in rows) {
      if (isRoot(r) || groups.isEmpty) {
        groups.add([r]);
      } else {
        groups.last.add(r);
      }
    }
    final own = groups.firstWhere((g) => g.first.uuid == moved.uuid);
    groups.remove(own);
    // Dropped among its own subcategories: it stays where it was.
    if (before != null && before.parentUuid == moved.uuid) return uuids;
    var index = groups.length;
    if (before != null) {
      index = groups.indexWhere((g) => g.any((r) => r.uuid == before.uuid));
      // Dropped inside another group: after that group, not into it.
      if (!isRoot(before)) index++;
    }
    groups.insert(index, own);
    return [for (final g in groups) ...g.map((r) => r.uuid)];
  }

  final parent = moved.parentUuid;
  final siblings = [
    for (final r in rest)
      if (r.parentUuid == parent) r,
  ];
  int newIndex;
  if (before != null && before.parentUuid == parent) {
    newIndex = siblings.indexOf(before);
  } else {
    final parentAt = rest.indexWhere((r) => r.uuid == parent);
    // Above its parent: first; anywhere past its group: last.
    newIndex = before != null && rest.indexOf(before) <= parentAt
        ? 0
        : siblings.length;
  }
  siblings.insert(newIndex, moved);
  final order = siblings.iterator;
  return [
    for (final r in rows)
      if (r.parentUuid == parent) (order..moveNext()).current.uuid else r.uuid,
  ];
}

/// Whether [a] and [b] are the same category kept under different uuids: of
/// the same type under the same parent, and both the same unedited default
/// (same `nameKey`) or both named alike by the user. Two installs seed the
/// defaults separately, so this is how a restored backup finds its copy of
/// "Food & Drinks" on a fresh install.
bool isSameCategory(CounterCategory a, CounterCategory b) {
  if (a.type != b.type || a.parentUuid != b.parentUuid) return false;
  final key = a.nameKey;
  if (key != null || b.nameKey != null) return key == b.nameKey;
  return _normalized(a.name) == _normalized(b.name);
}

String _normalized(String name) =>
    name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
