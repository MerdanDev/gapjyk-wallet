import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/l10n/l10n.dart';

/// Prompts the user for [category]'s monthly limit and persists it via
/// [BudgetCubit]. Pre-fills the field from [existing] when editing. A blank or
/// zero value clears the budget (the cubit treats `<= 0` as "remove"); input
/// that doesn't parse keeps the dialog open with an error instead.
///
/// Shared by the Budgets page and the charts page so both edit budgets the
/// same way.
Future<void> showBudgetEditor(
  BuildContext context,
  CounterCategory category,
  CategoryBudget? existing,
) =>
    _showEditor(
      context,
      id: category.uuid,
      title: category.displayName(context.l10n),
      existing: existing,
    );

/// [showBudgetEditor] for the limit on all of a month's spending.
Future<void> showOverallBudgetEditor(BuildContext context) => _showEditor(
      context,
      id: overallBudgetId,
      title: context.l10n.overallBudget,
      existing: context.read<BudgetCubit>().overall,
    );

Future<void> _showEditor(
  BuildContext context, {
  required String id,
  required String title,
  required CategoryBudget? existing,
}) async {
  // Read before the dialog: the context may be gone once it closes.
  final budgets = context.read<BudgetCubit>();
  final controller = TextEditingController(
    text: existing != null ? _trimZeros(existing.limitCents) : '',
  );
  final result = await showDialog<int>(
    context: context,
    builder: (context) {
      String? error;
      return StatefulBuilder(
        builder: (context, setState) {
          void submit() {
            final value = parseBudgetLimit(controller.text);
            if (value == null) {
              setState(() => error = context.l10n.invalidAmount);
              return;
            }
            Navigator.pop<int>(context, value);
          }

          return AlertDialog(
            title: Text(title),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              // Comma too: ru/tk keyboards offer it as the decimal key.
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
              ],
              onChanged: (_) {
                if (error != null) setState(() => error = null);
              },
              onSubmitted: (_) => submit(),
              decoration: InputDecoration(
                labelText: context.l10n.monthlyLimit,
                border: const OutlineInputBorder(),
                suffixText: context.read<CurrencyCubit>().state,
                errorText: error,
              ),
            ),
            actions: [
              if (existing != null)
                TextButton(
                  // A limit of 0 clears the budget.
                  onPressed: () => Navigator.pop<int>(context, 0),
                  child: Text(
                    context.l10n.removeBudget,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.l10n.cancel),
              ),
              FilledButton(
                onPressed: submit,
                child: Text(context.l10n.save),
              ),
            ],
          );
        },
      );
    },
  );
  if (result == null) return;
  // A zero/blank limit clears the budget; the cubit treats <= 0 as "remove".
  budgets.setBudget(categoryUuid: id, limitCents: result);
}

/// Parses the budget field into cents. Blank means 0 (clear the budget); `,`
/// is accepted as the decimal separator. Returns null for input that isn't a
/// single number, e.g. `1.2.3` — which used to fall back to 0 and silently
/// delete the existing budget.
@visibleForTesting
int? parseBudgetLimit(String input) {
  final text = input.trim().replaceAll(',', '.');
  if (text.isEmpty) return 0;
  final value = double.tryParse(text);
  if (value == null || value.isNaN || value.isInfinite || value < 0) {
    return null;
  }
  return toCents(value);
}

/// Renders a limit without empty cents, so editing shows `50` not `50.00`.
String _trimZeros(int cents) =>
    cents % 100 == 0 ? '${cents ~/ 100}' : formatCents(cents);
