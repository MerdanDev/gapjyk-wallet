import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/receipt_parser.dart';
import 'package:wallet/counter/presentation/widgets/category_builder.dart';
import 'package:wallet/l10n/l10n.dart';

class CategorySelectScreen extends StatefulWidget {
  const CategorySelectScreen({required this.category, super.key});

  final CounterCategory category;
  @override
  State<CategorySelectScreen> createState() => _CategorySelectScreenState();
}

class _CategorySelectScreenState extends State<CategorySelectScreen> {
  final Set<String> selectedItems = {};
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.category.displayName(context.l10n)),
      ),
      body: BlocBuilder<CounterBloc, CounterState>(
        builder: (context, state) {
          // Entries of this category's type that sit in some other
          // category. (It used to list uncategorized entries, but migration
          // gives every entry a category, so the screen was always empty.)
          final isIncome = widget.category.type == CategoryType.income;
          final data = state.entries
              .where(
                (e) =>
                    (isIncome ? e.amountCents > 0 : e.amountCents < 0) &&
                    e.categoryUuid != widget.category.uuid,
              )
              .toList()
            ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
          final symbol = context.watch<CurrencyCubit>().state;
          return ListView.builder(
            itemBuilder: (context, index) {
              final element = data[index];
              final selected = selectedItems.any((e) => e == element.uuid);
              return ListTile(
                leading: IconButton(
                  onPressed: () {
                    if (selected) {
                      selectedItems.remove(element.uuid);
                    } else {
                      selectedItems.add(element.uuid);
                    }
                    setState(() {});
                  },
                  icon: Icon(
                    selected
                        ? Icons.check_box_outlined
                        : Icons.check_box_outline_blank_outlined,
                  ),
                ),
                selected: selected,
                title: CategoryBuilder(
                  uuid: element.categoryUuid,
                  builder: (context, category) => Text(
                    '${formatAmount(element.amountCents, symbol)}'
                    ' : ${category?.displayName(context.l10n) ?? ''}',
                  ),
                ),
                subtitle: element.description != null
                    ? Text(
                        markdownPreview(element.description!),
                        maxLines: 3,
                      )
                    : null,
              );
            },
            itemCount: data.length,
          );
        },
      ),
      floatingActionButton: selectedItems.isNotEmpty
          ? FloatingActionButton(
              onPressed: () {
                context.read<CounterBloc>().add(
                      SelectUpdateCategory(
                        uuids: selectedItems.toList(),
                        category: widget.category,
                      ),
                    );
                // Back to the category, which now lists the moved entries.
                Navigator.pop(context);
              },
              child: const Icon(Icons.add),
            )
          : null,
    );
  }
}
