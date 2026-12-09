import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/cubit/saved_filters_cubit.dart';
import 'package:wallet/counter/cubit/transaction_filter_cubit.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/date_filter.dart';
import 'package:wallet/counter/domain/transaction_criteria.dart';
import 'package:wallet/counter/presentation/widgets/category_icon_widget.dart';
import 'package:wallet/l10n/l10n.dart';

/// Asks for a range of days and shows it. Nothing changes when dismissed.
Future<void> pickCustomRange(BuildContext context) async {
  final filter = context.read<TransactionFilterCubit>();
  final now = DateTime.now();
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(2000),
    lastDate: DateTime(now.year + 10),
    initialDateRange: filter.state.customRange,
  );
  if (range != null) filter.changeCustomRange(range);
}

/// "Dec 1 – Dec 7", with the years when the range is not all this year.
String formatDateRange(DateTimeRange range, String locale) {
  final thisYear = DateTime.now().year;
  final format = range.start.year == thisYear && range.end.year == thisYear
      ? DateFormat.MMMd(locale)
      : DateFormat.yMMMd(locale);
  return '${format.format(range.start)} – ${format.format(range.end)}';
}

/// "≥ 10.00", "≤ 50.00" or "10.00 – 50.00", with the currency.
String formatAmountRange(int? min, int? max, String symbol) {
  if (min != null && max != null) {
    return '${formatCents(min)} – ${formatAmount(max, symbol)}';
  }
  if (min != null) return '≥ ${formatAmount(min, symbol)}';
  return '≤ ${formatAmount(max!, symbol)}';
}

/// Opens the filter sheet: kind, categories, amount and saved filters.
Future<void> showTransactionFilterSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => const TransactionFilterSheet(),
  );
}

/// The app bar's filter button, marked while kind, category or amount
/// filters are on.
class FilterButton extends StatelessWidget {
  const FilterButton({super.key});

  @override
  Widget build(BuildContext context) {
    final active = context.select(
      (TransactionFilterCubit c) => !c.state.criteria.isEmpty,
    );
    return IconButton(
      tooltip: context.l10n.filters,
      onPressed: () => showTransactionFilterSheet(context),
      icon: Badge(
        isLabelVisible: active,
        smallSize: 8,
        child: const Icon(Icons.filter_list),
      ),
    );
  }
}

/// One chip per filter in force beyond a preset period: the custom range
/// (tap to change it) and each criterion, each with a remove button.
/// Nothing when no such filter is on.
class ActiveFilterBar extends StatelessWidget {
  const ActiveFilterBar({super.key});

  /// Whether [state] has anything for this bar to show.
  static bool showsFor(TransactionFilterState state) =>
      state.dateFilter == DateFilter.custom || !state.criteria.isEmpty;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final filter = context.read<TransactionFilterCubit>();
    final state = context.watch<TransactionFilterCubit>().state;
    final categories = context.watch<CounterCategoryCubit>();
    final symbol = context.watch<CurrencyCubit>().state;
    final criteria = state.criteria;
    final range = state.customRange;

    final chips = <Widget>[
      if (state.dateFilter == DateFilter.custom && range != null)
        InputChip(
          avatar: const Icon(Icons.date_range),
          label: Text(formatDateRange(range, l10n.localeName)),
          onPressed: () => pickCustomRange(context),
          onDeleted: () => filter.changeDateFilter(DateFilter.all),
        ),
      if (criteria.kind != null)
        InputChip(
          label: Text(
            criteria.kind == EntryKind.income ? l10n.income : l10n.expense,
          ),
          onDeleted: () =>
              filter.changeCriteria(criteria.copyWith(clearKind: true)),
        ),
      for (final uuid in criteria.categoryUuids)
        if (categories.byUuid(uuid) case final CounterCategory category)
          InputChip(
            avatar: category.iconCode == null
                ? null
                : CategoryIcon(
                    iconCode: category.iconCode!,
                    colorCode: category.colorCode,
                  ),
            label: Text(category.displayName(l10n)),
            onDeleted: () => filter.changeCriteria(
              criteria.copyWith(
                categoryUuids: {...criteria.categoryUuids}..remove(uuid),
              ),
            ),
          ),
      if (criteria.minCents != null || criteria.maxCents != null)
        InputChip(
          label: Text(
            formatAmountRange(criteria.minCents, criteria.maxCents, symbol),
          ),
          onDeleted: () => filter.changeCriteria(
            criteria.copyWith(clearMin: true, clearMax: true),
          ),
        ),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => chips[i],
      ),
    );
  }
}

/// Edits the kind, category and amount filters as a draft: they apply on
/// "Show results". Also lists the saved filters and saves the draft (with the
/// current period) under a name.
class TransactionFilterSheet extends StatefulWidget {
  const TransactionFilterSheet({super.key});

  @override
  State<TransactionFilterSheet> createState() => _TransactionFilterSheetState();
}

class _TransactionFilterSheetState extends State<TransactionFilterSheet> {
  late TransactionCriteria _draft =
      context.read<TransactionFilterCubit>().state.criteria;
  late final TextEditingController _min =
      TextEditingController(text: _amountText(_draft.minCents));
  late final TextEditingController _max =
      TextEditingController(text: _amountText(_draft.maxCents));

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  static String _amountText(int? cents) =>
      cents == null ? '' : formatCents(cents);

  /// A typed amount in cents; null when blank or unreadable. Accepts a comma
  /// as the decimal separator, as many keyboards offer only that.
  static int? _parseAmount(String text) {
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    return value == null ? null : toCents(value.abs());
  }

  /// The draft with the amount fields read in; a reversed range is swapped.
  TransactionCriteria _criteria() {
    var min = _parseAmount(_min.text);
    var max = _parseAmount(_max.text);
    if (min != null && max != null && min > max) (min, max) = (max, min);
    return _draft.copyWith(
      minCents: min,
      clearMin: min == null,
      maxCents: max,
      clearMax: max == null,
    );
  }

  void _setKind(EntryKind? kind) {
    setState(() {
      final categories = context.read<CounterCategoryCubit>();
      // A category of the other kind would match nothing.
      _draft = _draft
          .copyWith(kind: kind, clearKind: kind == null)
          .withCategoriesWhere(
            (uuid) =>
                kind == null || _kindOf(categories.byUuid(uuid)?.type) == kind,
          );
    });
  }

  static EntryKind? _kindOf(CategoryType? type) => switch (type) {
        CategoryType.income => EntryKind.income,
        CategoryType.expense => EntryKind.expense,
        null => null,
      };

  void _toggleCategory(String uuid, {required bool on}) {
    final next = {..._draft.categoryUuids};
    on ? next.add(uuid) : next.remove(uuid);
    setState(() => _draft = _draft.copyWith(categoryUuids: next));
  }

  void _clear() {
    _min.clear();
    _max.clear();
    setState(() => _draft = TransactionCriteria.none);
  }

  void _apply() {
    context.read<TransactionFilterCubit>().changeCriteria(_criteria());
    Navigator.pop(context);
  }

  Future<void> _save() async {
    final filter = context.read<TransactionFilterCubit>();
    final saved = context.read<SavedFiltersCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final savedMessage = context.l10n.filterSaved;
    final name = await _askName(context);
    if (name == null || name.trim().isEmpty) return;
    filter.changeCriteria(_criteria());
    await saved.save(name, filter.state);
    messenger.showSnackBar(SnackBar(content: Text(savedMessage)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final kind = _draft.kind;
    final cubit = context.watch<CounterCategoryCubit>();
    // Display order; archived categories only while picked, so they can
    // still be unpicked.
    final categories = cubit.tree
        .where(
          (c) =>
              (kind == null || _kindOf(c.type) == kind) &&
              (!cubit.isArchived(c) || _draft.categoryUuids.contains(c.uuid)),
        )
        .toList();
    final saved = context.watch<SavedFiltersCubit>().state;
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(text, style: theme.textTheme.titleSmall),
        );

    return Padding(
      // Keeps the amount fields above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(l10n.filters, style: theme.textTheme.titleLarge),
                ),
                TextButton(onPressed: _clear, child: Text(l10n.filterClear)),
              ],
            ),
            if (saved.isNotEmpty) ...[
              heading(l10n.savedFilters),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in saved)
                    InputChip(
                      avatar: const Icon(Icons.bookmark_outline),
                      label: Text(f.name),
                      onPressed: () {
                        context.read<TransactionFilterCubit>().applySaved(f);
                        Navigator.pop(context);
                      },
                      onDeleted: () =>
                          context.read<SavedFiltersCubit>().delete(f.id),
                    ),
                ],
              ),
            ],
            heading(l10n.filterType),
            SegmentedButton<_KindChoice>(
              segments: [
                ButtonSegment(
                  value: _KindChoice.all,
                  label: Text(l10n.filterAll),
                ),
                ButtonSegment(
                  value: _KindChoice.income,
                  label: Text(l10n.income),
                ),
                ButtonSegment(
                  value: _KindChoice.expense,
                  label: Text(l10n.expense),
                ),
              ],
              selected: {_KindChoice.of(kind)},
              onSelectionChanged: (value) => _setKind(value.first.kind),
            ),
            if (categories.isNotEmpty) ...[
              heading(l10n.categories),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in categories)
                    FilterChip(
                      avatar: c.iconCode == null ||
                              _draft.categoryUuids.contains(c.uuid)
                          ? null
                          : CategoryIcon(
                              iconCode: c.iconCode!,
                              colorCode: c.colorCode,
                            ),
                      label: Text(c.displayName(l10n)),
                      selected: _draft.categoryUuids.contains(c.uuid),
                      onSelected: (on) => _toggleCategory(c.uuid, on: on),
                    ),
                ],
              ),
            ],
            heading(l10n.filterAmount),
            Row(
              children: [
                Expanded(child: _amountField(_min, l10n.filterMin)),
                const SizedBox(width: 12),
                Expanded(child: _amountField(_max, l10n.filterMax)),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: Text(l10n.saveFilter),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _apply,
                    child: Text(l10n.filterShow),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _amountField(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    );
  }

  Future<String?> _askName(BuildContext context) => showDialog<String>(
        context: context,
        builder: (_) => const _FilterNameDialog(),
      );
}

/// Asks for the name to save a filter under.
class _FilterNameDialog extends StatefulWidget {
  const _FilterNameDialog();

  @override
  State<_FilterNameDialog> createState() => _FilterNameDialogState();
}

class _FilterNameDialogState extends State<_FilterNameDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.saveFilter),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: context.l10n.filterName,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(context.l10n.save),
        ),
      ],
    );
  }
}

/// The type selector's options; [all] stands for no kind filter.
enum _KindChoice {
  all(null),
  income(EntryKind.income),
  expense(EntryKind.expense);

  const _KindChoice(this.kind);

  final EntryKind? kind;

  static _KindChoice of(EntryKind? kind) =>
      values.firstWhere((c) => c.kind == kind);
}
