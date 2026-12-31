import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/application/budget_alerts.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/default_categories.dart';
import 'package:wallet/counter/domain/entry_deletion.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';
import 'package:wallet/counter/infrastructure/receipt_image_store.dart';

part 'event.dart';
part 'state.dart';

/// Every transaction: loading, adding, editing, deleting and restoring them.
///
/// What the main page lists (date filter and search) is
/// `TransactionFilterCubit`'s job, and the budget alerts are [BudgetAlerts]'s.
/// Reacts to the category list rather than being called by it: a deleted
/// category's entries move to the fallback.
class CounterBloc extends Bloc<CounterEvent, CounterState> {
  CounterBloc({
    required CounterRepository repository,
    required CounterCategoryCubit categories,
    required BudgetAlerts alerts,
    required ReceiptImageStore receiptImages,
  })  : _repository = repository,
        _categories = categories,
        _alerts = alerts,
        _receiptImages = receiptImages,
        super(const CounterState(entries: <IncomeExpense>[], loading: true)) {
    on<InitEvent>((event, emit) {
      _load();
      emit(_loaded());
    });
    on<IncomeExpenseEvent>((event, emit) {
      final now = DateTime.now();
      final category = event.category ??
          defaultCategoryFor(
            event.amountCents < 0 ? CategoryType.expense : CategoryType.income,
            _categories.state,
          );
      _alerts.check(_entries, () {
        _entries.add(
          IncomeExpense(
            uuid: event.uuid,
            amountCents: event.amountCents,
            categoryUuid: category.uuid,
            description: event.description,
            createdAt: now,
            // User-editable "time" maps to updatedAt; falls back to now.
            updatedAt: event.updatedAt ?? now,
            editedAt: now,
            receiptImage: event.receiptImage,
          ),
        );
      });
      _save();
      emit(_loaded());
    });

    on<PostRecurringEvent>((event, emit) {
      final known = {for (final e in _entries) e.uuid, ..._deletions.keys};
      final entries = _withDefaultCategories([
        for (final e in event.entries)
          if (!known.contains(e.uuid)) e,
      ]);
      if (entries.isNotEmpty) {
        _alerts.check(_entries, () => _entries.addAll(entries));
        _save();
        emit(_loaded());
      }
      event._saved.complete();
    });

    on<UpdateIncomeExpenseEvent>(
      (event, emit) {
        final now = DateTime.now();
        final index = _entries.indexWhere((e) => e.uuid == event.uuid);
        // Gone already (e.g. deleted while its edit dialog was open): nothing
        // to update. firstWhere used to throw here.
        if (index == -1) return;
        final element = _entries[index];
        // Built directly rather than via copyWith, which can't set a field
        // back to null — an emptied description must actually clear.
        final description = event.description == null
            ? element.description
            : (event.description!.trim().isEmpty ? null : event.description);
        final receiptImage = event.receiptImage == null
            ? element.receiptImage
            : (event.receiptImage!.isEmpty ? null : event.receiptImage);
        if (receiptImage != element.receiptImage) _deletePhoto(element);
        _alerts.check(_entries, () {
          _entries[index] = IncomeExpense(
            uuid: element.uuid,
            amountCents: event.amountCents ?? element.amountCents,
            categoryUuid: event.category?.uuid ?? element.categoryUuid,
            description: description,
            createdAt: element.createdAt,
            // Edited "time" is updatedAt; createdAt is left untouched.
            updatedAt: event.updatedAt ?? now,
            editedAt: now,
            receiptImage: receiptImage,
          );
        });
        _save();
        emit(_loaded());
      },
    );

    on<SelectUpdateCategory>(
      (event, emit) {
        final now = DateTime.now();
        _alerts.check(_entries, () {
          for (final uuid in event.uuids) {
            final index = _entries.indexWhere((e) => e.uuid == uuid);
            // Skip entries deleted since they were selected.
            if (index == -1) continue;
            // updatedAt is the transaction's picked time, so recategorizing
            // must leave it alone or the entry would jump to today.
            _entries[index] = _entries[index].copyWith(
              categoryUuid: event.category.uuid,
              editedAt: now,
            );
          }
        });
        _save();
        emit(_loaded());
      },
    );

    on<RemoveEvent>(
      (event, emit) {
        final index = _entries.indexWhere((e) => e.uuid == event.uuid);
        if (index == -1) return;
        final removed = _entries.removeAt(index);
        if (!event.undoable) _deletePhoto(removed);
        _deletions[event.uuid] = DateTime.now();
        _save();
        _saveDeletions();
        emit(_loaded());
      },
    );

    on<UndoRemoveEvent>((event, emit) {
      if (_entries.any((e) => e.uuid == event.entry.uuid)) return;
      _deletions.remove(event.entry.uuid);
      // Edited now: a backup made in between holds its delete marker, and
      // merging that must not delete it again.
      _entries.addAll(
        _withDefaultCategories([
          event.entry.copyWith(editedAt: DateTime.now()),
        ]),
      );
      _save();
      _saveDeletions();
      emit(_loaded());
    });

    on<RemoveFinalEvent>((event, emit) {
      final photo = event.entry.receiptImage;
      // Back by another way, such as a restore.
      if (_entries.any((e) => e.receiptImage == photo)) return;
      _deletePhoto(event.entry);
    });

    on<CategoriesChanged>((event, emit) {
      // A merged category's entries follow it; a deleted one's take the
      // fallback, so they keep a label.
      final checked = _withDefaultCategories(_entries);
      if (listEquals(checked, _entries)) return;
      _entries
        ..clear()
        ..addAll(checked);
      _save();
      emit(_loaded());
    });

    on<RestoreBackUp>(
      (event, emit) {
        // An entry whose category isn't in the backup (e.g. a row edited by
        // hand) gets the fallback category, like everywhere else in the app.
        final incoming = _withDefaultCategories(event.list);
        if (event.replace) {
          _entries
            ..clear()
            ..addAll(incoming);
          // The backup's markers join ours; an entry it holds is back.
          for (final d in event.deletions) {
            _markDeleted(d.uuid, d.deletedAt);
          }
          for (final e in incoming) {
            _deletions.remove(e.uuid);
          }
        } else {
          _merge(incoming, event.deletions);
        }
        _save();
        _saveDeletions();
        emit(_loaded());
      },
    );

    on<RestorePreUpdateBackup>((event, emit) {
      final backup = _repository.getIncomeExpenseBackup();
      if (backup == null) {
        return;
      }
      // Its entries may embed categories that are no longer in the list.
      _categories.restoreBackup(
        _repository.getIncomeExpenseBackupCategories(),
      );
      _entries
        ..clear()
        ..addAll(_withDefaultCategories(backup));
      for (final e in backup) {
        _deletions.remove(e.uuid);
      }
      _save();
      _saveDeletions();
      // The snapshot has served its purpose; drop it so it can't later
      // overwrite newer data and the restore option disappears.
      unawaited(_repository.clearIncomeExpenseBackup());
      emit(_loaded());
    });

    _categoriesSubscription =
        categories.stream.listen((_) => add(CategoriesChanged()));
    add(InitEvent());
  }

  final CounterRepository _repository;
  final CounterCategoryCubit _categories;
  final BudgetAlerts _alerts;
  final ReceiptImageStore _receiptImages;
  late final StreamSubscription<Object?> _categoriesSubscription;

  /// The working copy of every entry, in entry order. Each change emits an
  /// unmodifiable copy as [CounterState.entries].
  final List<IncomeExpense> _entries = [];

  /// When each deleted entry was deleted, by uuid. See [EntryDeletion].
  final Map<String, DateTime> _deletions = {};

  /// The delete markers, for a backup to carry.
  List<EntryDeletion> get deletions => [
        for (final MapEntry(key: uuid, value: at) in _deletions.entries)
          EntryDeletion(uuid: uuid, deletedAt: at),
      ];

  @override
  Future<void> close() async {
    await _categoriesSubscription.cancel();
    return super.close();
  }

  /// Reads the stored entries, giving any without a known category the
  /// fallback, and runs the one-time title→category migration.
  void _load() {
    final migrationDone =
        SingletonSharedPreference.loadTitleCategoryMigrationDone();

    // Before the title→category migration first rewrites the store, keep a
    // one-time snapshot of the original raw JSON as a recovery net for
    // upgrading users (who never see onboarding again).
    if (!migrationDone) {
      final raw = SingletonSharedPreference.loadIncomeExpenseList();
      if (raw != null && raw.isNotEmpty) {
        SingletonSharedPreference.setIncomeExpenseBackup(raw);
      }
    }

    for (final d in _repository.getEntryDeletions()) {
      _deletions[d.uuid] = d.deletedAt;
    }
    final stored = _repository.getIncomeExpenseList();
    // Entries without a (known) category get the type-appropriate fallback so
    // the list always has a label. (Legacy `title` text is already folded
    // into the description by IncomeExpense.fromMap.)
    final withCategories = _withDefaultCategories(stored);
    _entries.addAll(withCategories);
    // Persist a clean store on the first migrated launch (drops legacy
    // `title` keys, folds them into descriptions, fills default categories),
    // and on any later launch that still had to fill a gap.
    if (!migrationDone || !listEquals(withCategories, stored)) _save();
    if (!migrationDone) {
      SingletonSharedPreference.setTitleCategoryMigrationDone(value: true);
    }
  }

  void _save() => unawaited(_repository.setIncomeExpenseList(_entries));

  void _deletePhoto(IncomeExpense entry) {
    final name = entry.receiptImage;
    if (name != null) unawaited(_receiptImages.delete(name));
  }

  void _saveDeletions() => unawaited(_repository.setEntryDeletions(deletions));

  /// Records that [uuid] was deleted at [at], keeping the later of two
  /// markers for the same entry.
  void _markDeleted(String uuid, DateTime at) {
    final known = _deletions[uuid];
    if (known == null || at.isAfter(known)) _deletions[uuid] = at;
  }

  /// Merges a backup's [incoming] entries and [deletions] into ours. Per
  /// uuid, the most recent change wins, a deletion included: an entry comes
  /// back only if it was edited after it was deleted, and a deletion removes
  /// an entry only if it was not edited since. On a tie the local copy of an
  /// entry stays, and a deletion beats an edit.
  void _merge(List<IncomeExpense> incoming, List<EntryDeletion> deletions) {
    for (final item in incoming) {
      final deletedAt = _deletions[item.uuid];
      if (deletedAt != null) {
        if (!item.lastEditAt.isAfter(deletedAt)) continue;
        _deletions.remove(item.uuid);
      }
      final index = _entries.indexWhere((e) => e.uuid == item.uuid);
      if (index == -1) {
        _entries.add(item);
      } else if (item.lastEditAt.isAfter(_entries[index].lastEditAt)) {
        _entries[index] = item;
      }
    }
    for (final d in deletions) {
      final index = _entries.indexWhere((e) => e.uuid == d.uuid);
      if (index != -1) {
        // Edited here after it was deleted there: keep it.
        if (_entries[index].lastEditAt.isAfter(d.deletedAt)) continue;
        _deletePhoto(_entries.removeAt(index));
      }
      _markDeleted(d.uuid, d.deletedAt);
    }
  }

  /// The state after a change: every entry plus the all-time balance.
  CounterState _loaded() => CounterState(
        entries: List<IncomeExpense>.unmodifiable(_entries),
        loading: false,
        balanceCents: _entries.fold(0, (sum, e) => sum + e.amountCents),
      );

  /// Returns [items] with every entry whose category was merged into
  /// another (or was a duplicate folded into its twin) moved there, and
  /// every entry with no category, or one missing from the category list,
  /// assigned the type-appropriate fallback, so the list always has a label.
  List<IncomeExpense> _withDefaultCategories(List<IncomeExpense> items) {
    final cubit = _categories;
    return items.map((e) {
      if (cubit.byUuid(e.categoryUuid) != null) return e;
      final category = cubit.resolve(e.categoryUuid) ??
          defaultCategoryFor(
            e.amountCents < 0 ? CategoryType.expense : CategoryType.income,
            cubit.state,
          );
      return e.copyWith(categoryUuid: category.uuid);
    }).toList();
  }
}
