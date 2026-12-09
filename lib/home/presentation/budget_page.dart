import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/cubit/budget_cubit.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_budget.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/presentation/widgets/budget_editor.dart';
import 'package:wallet/counter/presentation/widgets/category_icon_widget.dart';
import 'package:wallet/l10n/l10n.dart';

/// Lists expense categories with their monthly budget progress and lets the
/// user set, edit or clear a per-category limit.
class BudgetPage extends StatelessWidget {
  const BudgetPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.budgets),
      ),
      // Rebuild when categories change (add/remove/rename) and when any budget
      // changes; spent amounts are read live from the CounterBloc on build.
      body: BlocBuilder<CounterCategoryCubit, List<CounterCategory>>(
        builder: (context, _) {
          // Display order, subcategories under their parent; archived ones
          // take no new spending, so they need no budget.
          final expenses = context
              .read<CounterCategoryCubit>()
              .activeOf(CategoryType.expense);
          if (expenses.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  context.l10n.budgetsEmpty,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return BlocBuilder<BudgetCubit, List<CategoryBudget>>(
            builder: (context, _) {
              return ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: expenses.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  return _BudgetTile(category: expenses[index]);
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _BudgetTile extends StatelessWidget {
  const _BudgetTile({required this.category});

  final CounterCategory category;

  @override
  Widget build(BuildContext context) {
    final cls = Theme.of(context).colorScheme;
    final symbol = context.read<CurrencyCubit>().state;
    final budget = context.read<BudgetCubit>().budgetFor(category.uuid);
    final entries = context.read<CounterBloc>().state.entries;
    // A parent's budget covers its subcategories.
    final spent = spentThisMonth(
      entries,
      context.read<CounterCategoryCubit>().withChildren(category.uuid),
    );

    final leading = CircleAvatar(
      backgroundColor: category.colorCode != null
          ? Color(category.colorCode!).withValues(alpha: 0.15)
          : cls.surfaceContainerHighest,
      child: CategoryIcon(
        iconCode: category.iconCode ?? 0,
        colorCode: category.colorCode,
      ),
    );

    final indent = category.isSubcategory
        ? const EdgeInsetsDirectional.only(start: 40, end: 16)
        : null;

    if (budget == null) {
      return ListTile(
        contentPadding: indent,
        leading: leading,
        title: Text(category.displayName(context.l10n)),
        subtitle: Text(context.l10n.noLimitSet),
        trailing: const Icon(Icons.add),
        onTap: () => showBudgetEditor(context, category, null),
      );
    }

    final limit = budget.limitCents;
    final ratio = limit <= 0 ? 0.0 : spent / limit;
    final over = spent > limit;
    final Color barColor;
    if (over) {
      barColor = cls.error;
    } else if (ratio >= 0.8) {
      barColor = Colors.orange;
    } else {
      barColor = cls.primary;
    }

    final remainingLabel = over
        ? context.l10n.budgetOverAmount(formatAmount(spent - limit, symbol))
        : context.l10n
            .budgetRemainingAmount(formatAmount(limit - spent, symbol));

    return ListTile(
      contentPadding: indent,
      leading: leading,
      title: Row(
        children: [
          Expanded(child: Text(category.displayName(context.l10n))),
          Text(
            '${(ratio * 100).round()}%',
            style: TextStyle(
              color: over ? cls.error : cls.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: cls.surfaceContainerHighest,
              color: barColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.budgetSpentOfLimit(
              formatAmount(spent, symbol),
              formatAmount(limit, symbol),
            ),
            softWrap: true,
          ),
          Text(
            remainingLabel,
            softWrap: true,
            style: TextStyle(color: over ? cls.error : null),
          ),
        ],
      ),
      isThreeLine: true,
      onTap: () => showBudgetEditor(context, category, budget),
    );
  }
}
