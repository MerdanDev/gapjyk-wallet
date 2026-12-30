import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/domain/receipt_parser.dart';
import 'package:wallet/counter/presentation/widgets/add_income_expense_dialog.dart';
import 'package:wallet/counter/presentation/widgets/category_builder.dart';
import 'package:wallet/counter/presentation/widgets/category_icon_widget.dart';
import 'package:wallet/counter/presentation/widgets/delete_dialog.dart';
import 'package:wallet/counter/presentation/widgets/entry_details_sheet.dart';
import 'package:wallet/l10n/l10n.dart';

class IncomeExpenseWidget extends StatelessWidget {
  const IncomeExpenseWidget({required this.element, super.key});

  final IncomeExpense element;

  @override
  Widget build(BuildContext context) {
    final symbol = context.watch<CurrencyCubit>().state;
    final theme = Theme.of(context);
    final when = DateFormat.yMMMd(Localizations.localeOf(context).languageCode)
        .add_jm()
        .format(element.updatedAt);
    return Dismissible(
      key: Key(element.uuid),
      background: ColoredBox(
        color: Colors.red.withValues(alpha: 0.4),
      ),
      confirmDismiss: (direction) async {
        final result = await showDialog<bool>(
          context: context,
          builder: (context) {
            return const DeleteDialog();
          },
        );
        return result;
      },
      onDismissed: (direction) {
        context.read<CounterBloc>().add(
              RemoveEvent(element.uuid),
            );
      },
      child: ListTile(
        onTap: () => showEntryDetails(context, element),
        leading: element.amountCents > 0
            ? const Icon(
                Icons.arrow_upward_rounded,
                color: Colors.greenAccent,
              )
            : const Icon(
                Icons.arrow_downward_rounded,
                color: Colors.redAccent,
              ),
        title: CategoryBuilder(
          uuid: element.categoryUuid,
          builder: (context, category) => Row(
            children: [
              if (category?.iconCode != null) ...[
                CategoryIcon(
                  iconCode: category!.iconCode!,
                  colorCode: category.colorCode,
                  size: 18,
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  '${formatAmount(element.amountCents, symbol)}'
                  ' : ${category?.displayName(context.l10n) ?? ''}',
                ),
              ),
            ],
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    when,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (element.receiptImage != null) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.receipt_long,
                    size: 14,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ],
            ),
            if (element.description != null)
              Text(
                markdownPreview(element.description!),
                maxLines: 3,
              ),
          ],
        ),
        trailing: IconButton(
          onPressed: () {
            showDialog<void>(
              context: context,
              builder: (context) {
                return IncomeExpenseDialog(
                  isMinus: element.amountCents < 0,
                  value: element,
                );
              },
            );
          },
          icon: const Icon(Icons.edit),
        ),
      ),
    );
  }
}
