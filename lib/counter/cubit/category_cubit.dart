import 'package:bloc/bloc.dart';
import 'package:uuid/uuid.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';

class CounterCategoryCubit extends Cubit<List<CounterCategory>> {
  factory CounterCategoryCubit() => instance;
  CounterCategoryCubit._internal() : super([]) {
    var categories = CounterRepository.getCounterCategoryList();
    // Seed default categories on first launch so the user has something to
    // start with. Guarded by a flag so they are not re-created if the user
    // later deletes all of them.
    if (categories.isEmpty &&
        !SingletonSharedPreference.loadDefaultCategoriesSeeded()) {
      categories = buildDefaultCategories();
      CounterRepository.setCounterCategoryList(categories);
      SingletonSharedPreference.setDefaultCategoriesSeeded(value: true);
    } else {
      // Migration: ensure the fallback "Other" categories exist for users who
      // seeded their categories before they were introduced.
      categories = _ensureDefaultCategories(categories);
    }
    emit(categories);
  }

  static CounterCategoryCubit instance = CounterCategoryCubit._internal();

  List<CounterCategory>? _indexed;
  Map<String, CounterCategory> _byUuid = const {};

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

  /// Adds the per-type fallback categories if they are missing, persisting the
  /// updated list. Returns the (possibly unchanged) list.
  static List<CounterCategory> _ensureDefaultCategories(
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
    CounterRepository.setCounterCategoryList(updated);
    return updated;
  }

  void addCategory({
    required String name,
    required CategoryType type,
    int? colorCode,
    int? iconCode,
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
        createdAt: now,
        updatedAt: now,
      ),
    ];
    CounterRepository.setCounterCategoryList(categories);
    emit(categories);
  }

  /// Edits a category. A non-null [name] is a rename: it replaces the
  /// translated default name for good.
  void updateCategory({
    required String uuid,
    String? name,
    int? colorCode,
    int? iconCode,
  }) {
    final now = DateTime.now();
    final element = state.firstWhere(
      (element) => element.uuid == uuid,
    );
    final index = state.indexWhere((element) => element.uuid == uuid);
    final update = [...state]
      ..removeAt(index)
      ..insert(
        index,
        element.copyWith(
          name: name,
          // A user-chosen name no longer follows the app's language.
          clearNameKey: name != null,
          colorCode: colorCode,
          iconCode: iconCode,
          updatedAt: now,
        ),
      );
    CounterRepository.setCounterCategoryList(update);
    emit(update);
    // Search matches category names, so re-run it against the new name.
    CounterBloc.instance.add(CategoriesChanged());
  }

  /// Whether [uuid] is one of the per-type "Other" fallbacks, which entries
  /// fall back to and which therefore can't be deleted.
  static bool isFallback(String uuid) =>
      uuid == kDefaultExpenseCategoryUuid || uuid == kDefaultIncomeCategoryUuid;

  void deleteCategory({required String uuid}) {
    // Deleting a fallback "Other" category was a no-op in effect (its entries
    // were reassigned to a fresh copy of it, and it was re-added next launch)
    // but silently dropped its budget.
    if (isFallback(uuid)) return;
    final update = [...state]..removeWhere((element) => element.uuid == uuid);
    CounterRepository.setCounterCategoryList(update);
    CounterBloc.instance.add(CategoryDelete(uuid: uuid));
    // Drop any monthly budget tied to the removed category so it doesn't
    // linger as an orphan.
    BudgetCubit.instance.removeBudget(uuid);
    emit(update);
  }

  /// Replaces every category with [categories] (a restore in "replace"
  /// mode), keeping the fallback "Other" categories that entries rely on.
  void replaceAll(List<CounterCategory> categories) {
    final update = _ensureDefaultCategories([...categories]);
    CounterRepository.setCounterCategoryList(update);
    emit(update);
  }

  List<CounterCategory> restoreBackup(List<CounterCategory> categoryList) {
    final categories = [...state];
    final updateList = <CounterCategory>[];

    for (final category in categoryList) {
      final elements = state.where(
        (element) => element.uuid == category.uuid,
      );
      final compare = elements.firstOrNull?.updatedAt.compareTo(
        category.updatedAt,
      );
      if (compare != null && compare != 0) {
        final element = elements.first;

        final index = state.indexWhere(
          (element) => element.uuid == category.uuid,
        );
        categories
          ..removeAt(index)
          ..insert(
            index,
            compare > 0 ? element : category,
          );
        updateList.add(compare > 0 ? element : category);
      } else if (compare == null) {
        categories.add(category);
      }
    }
    CounterRepository.setCounterCategoryList(categories);
    emit(categories);
    return updateList;
  }
}
