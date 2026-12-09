import 'package:bloc/bloc.dart';
import 'package:uuid/uuid.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/domain/category_tree.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';

/// The category list. Other state reacts to its changes rather than being
/// called from here: `CounterBloc` reassigns the entries of a deleted or
/// merged category, `TransactionFilterCubit` re-runs search after a rename,
/// and `BudgetCubit` moves or drops the budget of a merged or deleted one.
class CounterCategoryCubit extends Cubit<List<CounterCategory>> {
  CounterCategoryCubit(this._repository) : super([]) {
    var categories = _repository.getCounterCategoryList();
    // Seed default categories on first launch so the user has something to
    // start with. Guarded by a flag so they are not re-created if the user
    // later deletes all of them.
    if (categories.isEmpty &&
        !SingletonSharedPreference.loadDefaultCategoriesSeeded()) {
      categories = buildDefaultCategories();
      _repository.setCounterCategoryList(categories);
      SingletonSharedPreference.setDefaultCategoriesSeeded(value: true);
    } else {
      // Migration: ensure the fallback "Other" categories exist for users who
      // seeded their categories before they were introduced.
      categories = _ensureDefaultCategories(categories);
      // Earlier versions duplicated the defaults when a backup was merged
      // into a fresh install; fold those copies together.
      final folded = _foldDuplicateDefaults(categories);
      if (!identical(folded, categories)) {
        categories = folded;
        _repository.setCounterCategoryList(categories);
      }
    }
    emit(categories);
  }

  final CounterRepository _repository;

  List<CounterCategory>? _indexed;
  Map<String, CounterCategory> _byUuid = const {};
  List<CounterCategory>? _treeOf;
  List<CounterCategory> _tree = const [];

  /// Where a category that is gone now lives: a merged category → the one it
  /// was merged into, a restored or folded duplicate → the copy kept. The
  /// entries and budgets still pointing at it follow it there as soon as the
  /// list changes (or at launch, for duplicates folded then), so the map is
  /// only needed for the session.
  final Map<String, String> _redirects = {};

  /// The category with [uuid], or null. Entries reference their category
  /// only by uuid, so this is how they get its name, icon and colour. A
  /// widget showing one should rebuild on this cubit as well: a rename
  /// changes no entry, so the transaction state stays the same.
  CounterCategory? byUuid(String? uuid) {
    if (uuid == null) return null;
    if (!identical(_indexed, state)) {
      _byUuid = {for (final c in state) c.uuid: c};
      _indexed = state;
    }
    return _byUuid[uuid];
  }

  /// The category [uuid] stands for: itself, or the one it was merged into
  /// (see [_redirects]). Null when it is gone for good.
  CounterCategory? resolve(String? uuid) {
    var current = uuid;
    // A chain is at most a few merges long; the bound guards against a loop.
    for (var hops = 0; current != null && hops < 16; hops++) {
      final category = byUuid(current);
      if (category != null) return category;
      current = _redirects[current];
    }
    return null;
  }

  /// Every category in display order: each top-level category followed by
  /// its subcategories (see [treeOrder]).
  List<CounterCategory> get tree {
    if (!identical(_treeOf, state)) {
      _tree = treeOrder(state);
      _treeOf = state;
    }
    return _tree;
  }

  /// The subcategories of [uuid], in list order.
  List<CounterCategory> childrenOf(String uuid) => [
        for (final c in state)
          if (c.parentUuid == uuid) c,
      ];

  /// [uuid] and its subcategories: what a parent's budget, filter and entry
  /// list cover.
  Set<String> withChildren(String uuid) => {
        uuid,
        for (final c in state)
          if (c.parentUuid == uuid) c.uuid,
      };

  /// Whether [category] is hidden from the pickers: archived itself, or a
  /// subcategory of an archived parent.
  bool isArchived(CounterCategory category) =>
      category.archived || (byUuid(category.parentUuid)?.archived ?? false);

  /// The categories of [type] that can be picked for new entries, in
  /// display order.
  List<CounterCategory> activeOf(CategoryType type) => [
        for (final c in tree)
          if (c.type == type && !isArchived(c)) c,
      ];

  /// Adds the per-type fallback categories if they are missing, persisting the
  /// updated list. Returns the (possibly unchanged) list.
  List<CounterCategory> _ensureDefaultCategories(
    List<CounterCategory> categories,
  ) {
    final missing = <CounterCategory>[];
    for (final type in CategoryType.values) {
      final fallback = defaultCategoryFor(type, categories);
      final present = categories.any((c) => c.uuid == fallback.uuid);
      if (!present) {
        missing.add(fallback);
      }
    }
    if (missing.isEmpty) {
      return categories;
    }
    final updated = [...missing, ...categories];
    _repository.setCounterCategoryList(updated);
    return updated;
  }

  /// [categories] with the copies of one default category (same type,
  /// parent and `nameKey`) folded into one, each folded copy redirected to
  /// the kept one. The fallback "Other" is always the one kept; otherwise
  /// the first. Returns [categories] itself when there is nothing to fold.
  List<CounterCategory> _foldDuplicateDefaults(
    List<CounterCategory> categories,
  ) {
    String? identity(CounterCategory c) => c.nameKey == null
        ? null
        : '${c.type.name}|${c.parentUuid ?? ''}|${c.nameKey}';
    final kept = <String, String>{};
    for (final c in categories) {
      final id = identity(c);
      if (id != null && isFallback(c.uuid)) kept[id] = c.uuid;
    }
    final folded = <String, String>{};
    for (final c in categories) {
      final id = identity(c);
      if (id == null) continue;
      final keep = kept.putIfAbsent(id, () => c.uuid);
      if (keep != c.uuid) folded[c.uuid] = keep;
    }
    if (folded.isEmpty) return categories;
    _redirects.addAll(folded);
    return [
      for (final c in categories)
        if (!folded.containsKey(c.uuid))
          folded.containsKey(c.parentUuid)
              ? c.copyWith(parentUuid: folded[c.parentUuid])
              : c,
    ];
  }

  /// A valid parent for a category of [type] (other than [self]): an
  /// existing top-level category of the same type, or null.
  String? _validParent(String? parentUuid, CategoryType type, {String? self}) {
    final parent = byUuid(parentUuid);
    if (parent == null ||
        parent.uuid == self ||
        parent.type != type ||
        parent.parentUuid != null) {
      return null;
    }
    // One level deep: a category with subcategories can't become one.
    if (self != null && state.any((c) => c.parentUuid == self)) return null;
    return parent.uuid;
  }

  void addCategory({
    required String name,
    required CategoryType type,
    int? colorCode,
    int? iconCode,
    String? parentUuid,
  }) {
    final uuid = const Uuid().v1();
    final now = DateTime.now();
    final categories = [
      ...state,
      CounterCategory(
        uuid: uuid,
        name: name,
        type: type,
        colorCode: colorCode,
        iconCode: iconCode,
        parentUuid: _validParent(parentUuid, type),
        createdAt: now,
        updatedAt: now,
      ),
    ];
    _save(categories);
  }

  /// Edits a category. A non-null [name] is a rename: it replaces the
  /// translated default name for good. A non-null [parentUuid] makes it a
  /// subcategory of that one; [clearParent] makes it top-level.
  void updateCategory({
    required String uuid,
    String? name,
    int? colorCode,
    int? iconCode,
    String? parentUuid,
    bool clearParent = false,
  }) {
    final element = byUuid(uuid);
    if (element == null) return;
    final parent = parentUuid == null
        ? null
        : _validParent(parentUuid, element.type, self: uuid);
    _replace(
      element.copyWith(
        name: name,
        // A user-chosen name no longer follows the app's language.
        clearNameKey: name != null,
        colorCode: colorCode,
        iconCode: iconCode,
        parentUuid: parent,
        clearParent: clearParent,
        updatedAt: DateTime.now(),
      ),
    );
  }

  /// Hides [uuid] (and its subcategories) from the pickers. Its entries
  /// keep it, so they keep their label. The "Other" fallbacks can't be
  /// archived: entries without a category land there.
  void archiveCategory(String uuid) => _setArchived(uuid, archived: true);

  void unarchiveCategory(String uuid) => _setArchived(uuid, archived: false);

  void _setArchived(String uuid, {required bool archived}) {
    final element = byUuid(uuid);
    if (element == null || element.archived == archived) return;
    if (archived && isFallback(uuid)) return;
    _replace(element.copyWith(archived: archived, updatedAt: DateTime.now()));
  }

  void _replace(CounterCategory category) {
    _save([
      for (final c in state)
        if (c.uuid == category.uuid) category else c,
    ]);
  }

  /// Whether [uuid] is one of the per-type "Other" fallbacks, which entries
  /// fall back to and which therefore can't be deleted.
  static bool isFallback(String uuid) =>
      uuid == kDefaultExpenseCategoryUuid || uuid == kDefaultIncomeCategoryUuid;

  /// Removes [uuid]; its entries fall back to "Other". Its subcategories
  /// become top-level, archived if it was.
  void deleteCategory({required String uuid}) {
    // Deleting a fallback "Other" category was a no-op in effect (its entries
    // were reassigned to a fresh copy of it, and it was re-added next launch)
    // but silently dropped its budget.
    if (isFallback(uuid)) return;
    final doomed = byUuid(uuid);
    if (doomed == null) return;
    final now = DateTime.now();
    _save([
      for (final c in state)
        if (c.uuid == uuid)
          ...[]
        else if (c.parentUuid == uuid)
          c.copyWith(
            clearParent: true,
            archived: c.archived || doomed.archived,
            updatedAt: now,
          )
        else
          c,
    ]);
  }

  /// Whether [sourceUuid] can be merged into [targetUuid]: both exist, are
  /// of one type, the source is not a fallback, and the result stays one
  /// level deep.
  bool canMerge(String sourceUuid, String targetUuid) {
    final source = byUuid(sourceUuid);
    final target = byUuid(targetUuid);
    if (source == null ||
        target == null ||
        source.uuid == target.uuid ||
        isFallback(source.uuid) ||
        source.type != target.type) {
      return false;
    }
    // Into one of its own subcategories, or subcategories under a
    // subcategory.
    if (target.parentUuid == source.uuid) return false;
    if (target.parentUuid != null && childrenOf(source.uuid).isNotEmpty) {
      return false;
    }
    return true;
  }

  /// Merges [sourceUuid] into [targetUuid]: its entries and budget (unless
  /// the target has one) move to the target, its subcategories go under the
  /// target, and it is removed.
  void mergeCategory({required String sourceUuid, required String targetUuid}) {
    if (!canMerge(sourceUuid, targetUuid)) return;
    final now = DateTime.now();
    _redirects[sourceUuid] = targetUuid;
    _save([
      for (final c in state)
        if (c.uuid == sourceUuid)
          ...[]
        else if (c.parentUuid == sourceUuid)
          c.copyWith(parentUuid: targetUuid, updatedAt: now)
        else
          c,
    ]);
  }

  /// Puts the categories [uuids] in that order, in the slots they held; the
  /// rest keep their places. Ordering one type leaves the other alone.
  void reorder(List<String> uuids) {
    final moving = [
      for (final uuid in uuids)
        if (byUuid(uuid) case final c?) c,
    ];
    final slots = {for (final c in moving) c.uuid};
    if (slots.length != moving.length) return;
    final next = moving.iterator;
    final update = [
      for (final c in state)
        if (slots.contains(c.uuid)) (next..moveNext()).current else c,
    ];
    _save(update);
  }

  /// Replaces every category with [categories] (a restore in "replace"
  /// mode), keeping the fallback "Other" categories that entries rely on.
  void replaceAll(List<CounterCategory> categories) {
    _save(_foldDuplicateDefaults(_ensureDefaultCategories([...categories])));
  }

  /// Merges a backup's [incoming] categories into the list. A backup
  /// category is the local one with its uuid or, failing that, its twin
  /// ([isSameCategory]): a fresh install seeds its own copies of the
  /// defaults, and an older one did so under random uuids. A twin is
  /// redirected to the local copy, so the backup's entries and budgets land
  /// there instead of on a duplicate. Of the two, the later change wins;
  /// for a twin, so does the backup over a local copy never edited (a fresh
  /// seed).
  void restoreBackup(List<CounterCategory> incoming) {
    final categories = [...state];
    // Parents first, so a subcategory meets its parent already matched.
    final ordered = [
      ...incoming.where((c) => c.parentUuid == null),
      ...incoming.where((c) => c.parentUuid != null),
    ];
    for (final raw in ordered) {
      final parent = raw.parentUuid;
      final category = parent != null && _redirects.containsKey(parent)
          ? raw.copyWith(parentUuid: _redirects[parent])
          : raw;
      var index = categories.indexWhere((c) => c.uuid == category.uuid);
      final isTwin = index == -1;
      if (isTwin) {
        index = categories.indexWhere((c) => isSameCategory(c, category));
        if (index == -1) {
          categories.add(category);
          continue;
        }
      }
      final local = categories[index];
      if (isTwin) _redirects[category.uuid] = local.uuid;
      final newer = category.updatedAt.isAfter(local.updatedAt);
      final pristine = !local.updatedAt.isAfter(local.createdAt);
      if (newer || (isTwin && pristine)) {
        categories[index] = category.copyWith(uuid: local.uuid);
      }
    }
    _save(_foldDuplicateDefaults(categories));
  }

  void _save(List<CounterCategory> categories) {
    _repository.setCounterCategoryList(categories);
    emit(categories);
  }
}
