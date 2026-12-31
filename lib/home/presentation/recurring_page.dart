import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/counter/cubit/recurring_cubit.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/receipt_parser.dart';
import 'package:wallet/counter/domain/recurring_entry.dart';
import 'package:wallet/counter/presentation/widgets/add_income_expense_dialog.dart';
import 'package:wallet/counter/presentation/widgets/category_builder.dart';
import 'package:wallet/counter/presentation/widgets/category_icon_widget.dart';
import 'package:wallet/l10n/l10n.dart';

/// The transactions that repeat: tap to edit or delete, switch to pause.
class RecurringPage extends StatelessWidget {
  const RecurringPage({super.key});

  static void _open(
    BuildContext context, {
    required bool isMinus,
    RecurringEntry? rule,
  }) =>
      showDialog<void>(
        context: context,
        builder: (_) => IncomeExpenseDialog(
          isMinus: isMinus,
          rule: rule,
          repeats: rule?.repeats ?? Recurrence.monthly,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.recurring)),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'recurring-income',
            onPressed: () => _open(context, isMinus: false),
            icon: const Icon(Icons.add),
            label: Text(l10n.income),
          ),
          const SizedBox(height: 8),
          FloatingActionButton.extended(
            heroTag: 'recurring-expense',
            onPressed: () => _open(context, isMinus: true),
            icon: const Icon(Icons.remove),
            label: Text(l10n.expense),
          ),
        ],
      ),
      body: BlocBuilder<RecurringCubit, List<RecurringEntry>>(
        builder: (context, _) {
          final rules = context.read<RecurringCubit>().active;
          if (rules.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(l10n.recurringEmpty, textAlign: TextAlign.center),
              ),
            );
          }
          return ListView.builder(
            // Room to scroll clear of the buttons.
            padding: const EdgeInsets.only(top: 8, bottom: 160),
            itemCount: rules.length,
            itemBuilder: (context, index) => _RuleTile(
              key: ValueKey(rules[index].uuid),
              rule: rules[index],
              onTap: () => _open(
                context,
                isMinus: rules[index].amountCents < 0,
                rule: rules[index],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RuleTile extends StatelessWidget {
  const _RuleTile({required this.rule, required this.onTap, super.key});

  final RecurringEntry rule;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final symbol = context.watch<CurrencyCubit>().state;
    final description = rule.description;
    final next = DateFormat.yMMMd(Localizations.localeOf(context).languageCode)
        .format(rule.nextAt);
    final repeats = recurrenceLabel(l10n, rule.repeats);
    return CategoryBuilder(
      uuid: rule.categoryUuid,
      builder: (context, category) {
        final name = category?.displayName(l10n);
        return ListTile(
          leading: category?.iconCode == null
              ? const Icon(Icons.repeat)
              : CategoryIcon(
                  iconCode: category!.iconCode!,
                  colorCode: category.colorCode,
                ),
          title: Text(
            '${formatAmount(rule.amountCents, symbol)}'
            '${name == null ? '' : ' : $name'}',
          ),
          subtitle: Text(
            [
              if (description != null) markdownPreview(description),
              '$repeats · ${rule.paused ? l10n.paused : l10n.nextOn(next)}',
            ].join('\n'),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Switch(
            value: !rule.paused,
            onChanged: (on) => context
                .read<RecurringCubit>()
                .setPaused(rule.uuid, paused: !on),
          ),
          onTap: onTap,
        );
      },
    );
  }
}
