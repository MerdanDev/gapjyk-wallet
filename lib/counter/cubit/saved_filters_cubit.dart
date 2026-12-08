import 'package:bloc/bloc.dart';
import 'package:uuid/uuid.dart';
import 'package:wallet/counter/cubit/transaction_filter_cubit.dart';
import 'package:wallet/counter/domain/transaction_criteria.dart';
import 'package:wallet/counter/infrastructure/counter_repository.dart';

/// The filters the user saved by name, in the order they were saved. Applying
/// one is [TransactionFilterCubit.applySaved]'s job.
class SavedFiltersCubit extends Cubit<List<SavedFilter>> {
  SavedFiltersCubit(this._repository) : super(_repository.getSavedFilters());

  final CounterRepository _repository;

  /// Saves the period and criteria of [filters] as [name]. A filter already
  /// saved under that name is replaced, so saving again updates it.
  Future<void> save(String name, TransactionFilterState filters) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final existing = state.where((f) => f.name == trimmed).firstOrNull;
    final saved = SavedFilter(
      id: existing?.id ?? const Uuid().v4(),
      name: trimmed,
      dateFilter: filters.dateFilter,
      customRange: filters.customRange,
      criteria: filters.criteria,
    );
    await _store([
      for (final f in state) f.id == saved.id ? saved : f,
      if (existing == null) saved,
    ]);
  }

  Future<void> delete(String id) =>
      _store(state.where((f) => f.id != id).toList());

  Future<void> _store(List<SavedFilter> filters) async {
    emit(filters);
    await _repository.setSavedFilters(filters);
  }
}
