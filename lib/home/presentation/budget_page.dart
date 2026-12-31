import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/core/hide_amounts_cubit.dart';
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
          return BlocBuilder<BudgetCubit, List<CategoryBudget>>(
            builder: (context, _) {
              return ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8),
                // The overall budget first; it needs no category.
                itemCount: max(expenses.length, 1) + 1,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return OverallBudgetTile(
                      spentCents: totalSpentThisMonth(
                        context.read<CounterBloc>().state.entries,
                      ),
                    );
                  }
                  if (expenses.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        context.l10n.budgetsEmpty,
                        textAlign: TextAlign.center,
                      ),
                    );
                  }
                  return _BudgetTile(category: expenses[index - 1]);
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
    final budget = context.read<BudgetCubit>().budgetFor(category.uuid);
    return BudgetProgressTile(
      contentPadding: category.isSubcategory
          ? const EdgeInsetsDirectional.only(start: 40, end: 16)
          : null,
      leading: CircleAvatar(
        backgroundColor: category.colorCode != null
            ? Color(category.colorCode!).withValues(alpha: 0.15)
            : cls.surfaceContainerHighest,
        child: CategoryIcon(
          iconCode: category.iconCode ?? 0,
          colorCode: category.colorCode,
        ),
      ),
      title: category.displayName(context.l10n),
      limitCents: budget?.limitCents,
      // A parent's budget covers its subcategories.
      spentCents: spentThisMonth(
        context.read<CounterBloc>().state.entries,
        context.read<CounterCategoryCubit>().withChildren(category.uuid),
      ),
      onTap: () => showBudgetEditor(context, category, budget),
    );
  }
}

/// The limit on all of a month's spending, with [spentCents] of it used.
class OverallBudgetTile extends StatelessWidget {
  const OverallBudgetTile({required this.spentCents, super.key});

  final int spentCents;

  @override
  Widget build(BuildContext context) {
    final cls = Theme.of(context).colorScheme;
    return BudgetProgressTile(
      leading: CircleAvatar(
        backgroundColor: cls.primaryContainer,
        child: Icon(Icons.savings_outlined, color: cls.onPrimaryContainer),
      ),
      title: context.l10n.overallBudget,
      limitCents: context.watch<BudgetCubit>().overall?.limitCents,
      spentCents: spentCents,
      onTap: () => showOverallBudgetEditor(context),
    );
  }
}

/// How much of one budget is used, or an offer to set it.
class BudgetProgressTile extends StatelessWidget {
  const BudgetProgressTile({
    required this.leading,
    required this.title,
    required this.limitCents,
    required this.spentCents,
    required this.onTap,
    this.contentPadding,
    super.key,
  });

  final Widget leading;
  final String title;

  /// Null when no limit is set.
  final int? limitCents;
  final int spentCents;
  final VoidCallback onTap;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    final cls = Theme.of(context).colorScheme;
    final amountText = context.watchAmountText();
    final spent = spentCents;
    final limit = limitCents;

    if (limit == null) {
      return ListTile(
        contentPadding: contentPadding,
        leading: leading,
        title: Text(title),
        subtitle: Text(context.l10n.noLimitSet),
        trailing: const Icon(Icons.add),
        onTap: onTap,
      );
    }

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
        ? context.l10n.budgetOverAmount(amountText(spent - limit))
        : context.l10n.budgetRemainingAmount(amountText(limit - spent));

    return ListTile(
      contentPadding: contentPadding,
      leading: leading,
      title: Row(
        children: [
          Expanded(child: Text(title)),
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
              amountText(spent),
              amountText(limit),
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
      onTap: onTap,
    );
  }
}
