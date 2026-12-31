import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/domain/recurring_entry.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';

/// The rules for transactions that repeat, deleted ones included (see
/// [RecurringEntry.deleted]); a screen lists [active].
///
/// [postDue] adds what has come due. Nothing runs while the app is closed:
/// it is called when the app opens or comes back, and catches up.
class RecurringCubit extends Cubit<List<RecurringEntry>> {
  RecurringCubit(
    this._repository, {
    required CounterBloc transactions,
    required CounterCategoryCubit categories,
  })  : _transactions = transactions,
        _categories = categories,
        super(_repository.getRecurringEntries()) {
    _categoriesSubscription =
        categories.stream.listen((_) => _followCategories());
    // Duplicate categories folded at launch take their rules along.
    _followCategories();
  }

  final CounterRepository _repository;
  final CounterBloc _transactions;
  final CounterCategoryCubit _categories;
  late final StreamSubscription<List<CounterCategory>> _categoriesSubscription;

  @override
  Future<void> close() async {
    await _categoriesSubscription.cancel();
    return super.close();
  }

  /// The rules not deleted, the next to come due first, paused ones last.
  List<RecurringEntry> get active => state.where((r) => !r.deleted).toList()
    ..sort((a, b) {
      if (a.paused != b.paused) return a.paused ? 1 : -1;
      return a.nextAt.compareTo(b.nextAt);
    });

  /// Adds a rule whose first occurrence is [first]. One not in the future is
  /// left to the caller, who saves it like any transaction (it may have a
  /// receipt photo); the rule then goes on from the next one.
  void add({
    required int amountCents,
    required Recurrence repeats,
    required DateTime first,
    String? description,
    String? categoryUuid,
  }) {
    final now = DateTime.now();
    final rule = RecurringEntry(
      uuid: const Uuid().v4(),
      amountCents: amountCents,
      description: description,
      categoryUuid: categoryUuid,
      repeats: repeats,
      anchorAt: first,
      nextAt: first,
      createdAt: now,
      updatedAt: now,
    );
    _store([
      ...state,
      if (first.isAfter(now))
        rule
      else
        rule.copyWith(nextAt: rule.firstAfter(now)),
    ]);
  }

  /// Changes a rule from its next occurrence on; what it added already stays.
  Future<void> edit(
    String uuid, {
    required int amountCents,
    required Recurrence repeats,
    required DateTime next,
    String? description,
    String? categoryUuid,
  }) {
    _change(uuid, (rule) {
      final sameSchedule = repeats == rule.repeats && next == rule.nextAt;
      return RecurringEntry(
        uuid: rule.uuid,
        amountCents: amountCents,
        description: description,
        categoryUuid: categoryUuid ?? rule.categoryUuid,
        repeats: repeats,
        // Kept if it can be: "the 31st" may show as the 28th this time.
        anchorAt: sameSchedule ? rule.anchorAt : next,
        nextAt: next,
        paused: rule.paused,
        createdAt: rule.createdAt,
        updatedAt: DateTime.now(),
      );
    });
    return postDue();
  }

  /// Stops a rule, or starts it again from its next occurrence: those missed
  /// while it was paused are not added.
  void setPaused(String uuid, {required bool paused}) {
    final now = DateTime.now();
    _change(
      uuid,
      (rule) => rule.copyWith(
        paused: paused,
        nextAt:
            paused || rule.nextAt.isAfter(now) ? null : rule.firstAfter(now),
        updatedAt: now,
      ),
    );
  }

  void delete(String uuid) => _change(
        uuid,
        (rule) => rule.copyWith(deleted: true, updatedAt: DateTime.now()),
      );

  /// Adds the transactions that have come due, one for every date missed.
  Future<void> postDue() async {
    final now = DateTime.now();
    final entries = <IncomeExpense>[];
    // Which occurrence each rule was at, and where that takes it.
    final moved = <String, (DateTime, DateTime)>{};
    for (final rule in state) {
      final due = rule.dueAt(now);
      if (due.isEmpty) continue;
      moved[rule.uuid] = (rule.nextAt, rule.firstAfter(due.last));
      for (final at in due) {
        entries.add(
          IncomeExpense(
            uuid: rule.entryUuid(at),
            amountCents: rule.amountCents,
            description: rule.description,
            categoryUuid: rule.categoryUuid,
            createdAt: now,
            updatedAt: at,
            editedAt: now,
          ),
        );
      }
    }
    if (entries.isEmpty) return;
    final event = PostRecurringEvent(entries);
    _transactions.add(event);
    // The rules move on only once the transactions are saved: if the app is
    // killed in between, they are added next time, and never twice.
    await event.saved;
    if (isClosed) return;
    _store([
      for (final rule in state)
        switch (moved[rule.uuid]) {
          // Not if it was edited meanwhile.
          (final from, final to) when from == rule.nextAt =>
            rule.copyWith(nextAt: to),
          _ => rule,
        },
    ]);
  }

  /// Replaces every rule with a backup's.
  Future<void> replaceAll(List<RecurringEntry> incoming) {
    _store([...incoming]);
    _followCategories();
    return postDue();
  }

  /// Merges a backup's rules in: per rule the most recent change wins, a
  /// deletion included.
  Future<void> restoreBackup(List<RecurringEntry> incoming) {
    final update = [...state];
    for (final rule in incoming) {
      final index = update.indexWhere((r) => r.uuid == rule.uuid);
      if (index == -1) {
        update.add(rule);
      } else if (rule.updatedAt.isAfter(update[index].updatedAt)) {
        // What was added here up to now is not added again on other dates.
        final reached = update[index].nextAt;
        update[index] = rule.nextAt.isBefore(reached)
            ? rule.copyWith(
                nextAt: rule.firstAfter(
                  reached.subtract(const Duration(microseconds: 1)),
                ),
              )
            : rule;
      }
    }
    _store(update);
    _followCategories();
    return postDue();
  }

  void _change(String uuid, RecurringEntry Function(RecurringEntry) change) =>
      _store([for (final r in state) r.uuid == uuid ? change(r) : r]);

  /// Moves the rules of a merged category to the one it was merged into. A
  /// rule whose category was deleted keeps its uuid: its transactions get
  /// the fallback category, like any other.
  void _followCategories() => _store([
        for (final r in state)
          switch (_categories.resolve(r.categoryUuid)?.uuid) {
            final uuid? when uuid != r.categoryUuid =>
              r.copyWith(categoryUuid: uuid),
            _ => r,
          },
      ]);

  void _store(List<RecurringEntry> rules) {
    if (listEquals(rules, state)) return;
    unawaited(_repository.setRecurringEntries(rules));
    emit(rules);
  }
}
