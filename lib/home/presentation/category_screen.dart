import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/category_tree.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/presentation/income_expense_screen.dart';
import 'package:wallet/counter/presentation/widgets/add_category_dialog.dart';
import 'package:wallet/counter/presentation/widgets/category_icon_widget.dart';
import 'package:wallet/l10n/l10n.dart';

/// Manages the categories, a tab per type: add, edit, nest as
/// subcategories, drag to reorder, archive (by swiping), merge, and delete
/// an archived one for good.
class CategoryScreen extends StatelessWidget {
  const CategoryScreen({super.key});

  static const _types = [CategoryType.expense, CategoryType.income];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DefaultTabController(
      length: _types.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.categories),
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.expense),
              Tab(text: l10n.income),
            ],
          ),
        ),
        floatingActionButton: Builder(
          // Below the controller, to add to the tab being shown.
          builder: (context) => FloatingActionButton(
            onPressed: () => showCategoryDialog(
              context,
              type: _types[DefaultTabController.of(context).index],
            ),
            child: const Icon(Icons.add),
          ),
        ),
        body: TabBarView(
          children: [for (final type in _types) _CategoryList(type: type)],
        ),
      ),
    );
  }
}

/// Opens the add/edit dialog: a new category of [type] (under [parent] if
/// given), or [value] to edit.
Future<void> showCategoryDialog(
  BuildContext context, {
  required CategoryType type,
  CounterCategory? value,
  CounterCategory? parent,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => AddCounterCategoryDialog(
      isMinus: type == CategoryType.expense,
      value: value,
      parent: parent,
    ),
  );
}

class _CategoryList extends StatelessWidget {
  const _CategoryList({required this.type});

  final CategoryType type;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<CounterCategoryCubit, List<CounterCategory>>(
      builder: (context, _) {
        final cubit = context.read<CounterCategoryCubit>();
        final rows = cubit.activeOf(type);
        final archived = [
          for (final c in cubit.tree)
            if (c.type == type && cubit.isArchived(c)) c,
        ];
        return ReorderableListView.builder(
          // The handle is the trailing icon, so a long press still scrolls
          // and a swipe still archives.
          buildDefaultDragHandles: false,
          // Clear of the add button.
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: rows.length,
          onReorder: (from, to) => cubit.reorder(moveInTree(rows, from, to)),
          itemBuilder: (context, index) => _CategoryTile(
            key: ValueKey(rows[index].uuid),
            category: rows[index],
            index: index,
          ),
          header: rows.length > 1
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    l10n.reorderCategoriesHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              : null,
          footer: archived.isEmpty
              ? null
              : ExpansionTile(
                  key: const Key('archived-categories'),
                  leading: const Icon(Icons.archive_outlined),
                  title: Text(l10n.archivedCategories(archived.length)),
                  children: [
                    for (final c in archived)
                      _CategoryTile(key: ValueKey(c.uuid), category: c),
                  ],
                ),
        );
      },
    );
  }
}

enum _Action { edit, addSubcategory, merge, archive, unarchive, delete }

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, this.index, super.key});

  final CounterCategory category;

  /// The row in the reorderable list; null in the archived section.
  final int? index;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<CounterCategoryCubit>();
    final isFallback = CounterCategoryCubit.isFallback(category.uuid);
    final archived = cubit.isArchived(category);
    final actions = [
      _Action.edit,
      if (!archived && !category.isSubcategory) _Action.addSubcategory,
      if (!isFallback) _Action.merge,
      if (category.archived)
        _Action.unarchive
      else if (!archived && !isFallback)
        _Action.archive,
      if (archived && !isFallback) _Action.delete,
    ];

    final tile = ListTile(
      contentPadding: category.isSubcategory
          ? const EdgeInsetsDirectional.only(start: 48, end: 8)
          : const EdgeInsetsDirectional.only(start: 16, end: 8),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<IncomeExpenseScreen>(
          builder: (_) => IncomeExpenseScreen(category: category),
        ),
      ),
      leading: category.iconCode != null
          ? CategoryIcon(
              iconCode: category.iconCode!,
              colorCode: category.colorCode,
            )
          : null,
      title: Text(category.displayName(l10n)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopupMenuButton<_Action>(
            onSelected: (action) => _run(context, action),
            itemBuilder: (context) => [
              for (final action in actions)
                PopupMenuItem(value: action, child: Text(_label(l10n, action))),
            ],
          ),
          if (index != null)
            ReorderableDragStartListener(
              index: index!,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_handle),
              ),
            ),
        ],
      ),
    );

    // The "Other" fallbacks can't be archived or deleted; a subcategory of
    // an archived parent comes back with it.
    final canSwipe = !isFallback && (category.archived || !archived);
    if (!canSwipe) return tile;
    return Dismissible(
      key: Key('dismiss-${category.uuid}'),
      direction: DismissDirection.endToStart,
      background: ColoredBox(
        color: archived
            ? Colors.red.withValues(alpha: 0.4)
            : Colors.amber.withValues(alpha: 0.4),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Icon(
              archived ? Icons.delete_outline : Icons.archive_outlined,
            ),
          ),
        ),
      ),
      // Archiving can be undone; deleting asks first.
      confirmDismiss: (_) async =>
          !archived || await _confirmDelete(context, category),
      onDismissed: (_) => archived
          ? cubit.deleteCategory(uuid: category.uuid)
          : _archive(context, category),
      child: tile,
    );
  }

  static String _label(AppLocalizations l10n, _Action action) =>
      switch (action) {
        _Action.edit => l10n.edit,
        _Action.addSubcategory => l10n.addSubcategory,
        _Action.merge => l10n.mergeInto,
        _Action.archive => l10n.archive,
        _Action.unarchive => l10n.unarchive,
        _Action.delete => l10n.delete,
      };

  Future<void> _run(BuildContext context, _Action action) async {
    final cubit = context.read<CounterCategoryCubit>();
    switch (action) {
      case _Action.edit:
        await showCategoryDialog(
          context,
          type: category.type,
          value: category,
        );
      case _Action.addSubcategory:
        await showCategoryDialog(
          context,
          type: category.type,
          parent: category,
        );
      case _Action.merge:
        await _merge(context, category);
      case _Action.archive:
        _archive(context, category);
      case _Action.unarchive:
        cubit.unarchiveCategory(category.uuid);
      case _Action.delete:
        if (await _confirmDelete(context, category)) {
          cubit.deleteCategory(uuid: category.uuid);
        }
    }
  }

  static void _archive(BuildContext context, CounterCategory category) {
    final cubit = context.read<CounterCategoryCubit>()
      ..archiveCategory(category.uuid);
    final l10n = context.l10n;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.categoryArchived(category.displayName(l10n))),
          // With an action it would otherwise stay until dismissed.
          persist: false,
          action: SnackBarAction(
            label: l10n.undo,
            onPressed: () => cubit.unarchiveCategory(category.uuid),
          ),
        ),
      );
  }

  static Future<bool> _confirmDelete(
    BuildContext context,
    CounterCategory category,
  ) async {
    final l10n = context.l10n;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        content: Text(
          l10n.deleteCategoryConfirm(category.displayName(l10n)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// Asks which category to merge [source] into, confirms, and merges.
  static Future<void> _merge(
    BuildContext context,
    CounterCategory source,
  ) async {
    final cubit = context.read<CounterCategoryCubit>();
    final l10n = context.l10n;
    final targets = [
      for (final c in cubit.activeOf(source.type))
        if (cubit.canMerge(source.uuid, c.uuid)) c,
    ];
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.noMergeTargets)));
      return;
    }
    final target = await showDialog<CounterCategory>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.mergeCategoryTitle(source.displayName(l10n))),
        children: [
          for (final c in targets)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, c),
              padding: EdgeInsets.fromLTRB(
                c.isSubcategory ? 56 : 24,
                8,
                24,
                8,
              ),
              child: Row(
                children: [
                  CategoryIcon(
                    iconCode: c.iconCode ?? Icons.category.codePoint,
                    colorCode: c.colorCode,
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: Text(c.displayName(l10n))),
                ],
              ),
            ),
        ],
      ),
    );
    if (target == null || !context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.merge),
        content: Text(
          l10n.mergeCategoryConfirm(
            source.displayName(l10n),
            target.displayName(l10n),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.mergeAction),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      cubit.mergeCategory(sourceUuid: source.uuid, targetUuid: target.uuid);
    }
  }
}
