import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/currency_cubit.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/presentation/widgets/add_income_expense_dialog.dart';
import 'package:wallet/counter/presentation/widgets/category_builder.dart';
import 'package:wallet/counter/presentation/widgets/receipt_photo.dart';
import 'package:wallet/l10n/l10n.dart';

/// Opens the whole of [entry]: its description laid out as Markdown and its
/// receipt photo.
Future<void> showEntryDetails(BuildContext context, IncomeExpense entry) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => EntryDetailsSheet(entry: entry),
    );

class EntryDetailsSheet extends StatelessWidget {
  const EntryDetailsSheet({required this.entry, super.key});

  final IncomeExpense entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final symbol = context.watch<CurrencyCubit>().state;
    final when = DateFormat.yMMMd(Localizations.localeOf(context).languageCode)
        .add_jm()
        .format(entry.occurredAt);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  formatAmount(entry.amountCents, symbol),
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.edit),
                onPressed: () {
                  final navigator = Navigator.of(context)..pop();
                  showDialog<void>(
                    context: navigator.context,
                    builder: (context) => IncomeExpenseDialog(
                      isMinus: entry.amountCents < 0,
                      value: entry,
                    ),
                  );
                },
              ),
            ],
          ),
          CategoryBuilder(
            uuid: entry.categoryUuid,
            builder: (context, category) => Text(
              '${category?.displayName(context.l10n) ?? ''} · $when',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (entry.description != null) ...[
            const SizedBox(height: 16),
            EntryDescription(entry.description!),
          ],
          if (entry.receiptImage != null) ...[
            const SizedBox(height: 16),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ReceiptPhoto(name: entry.receiptImage!, height: 320),
            ),
          ],
        ],
      ),
    );
  }
}

/// A record's description rendered as Markdown.
class EntryDescription extends StatelessWidget {
  const EntryDescription(this.markdown, {super.key});

  final String markdown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MarkdownBody(
      data: markdown,
      selectable: true,
      // A description typed over several lines keeps them.
      softLineBreak: true,
      // Never fetch a picture a description links to.
      imageBuilder: (_, __, alt) => Text(alt ?? ''),
      styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
        // As wide as the content; a wide table scrolls sideways.
        tableColumnWidth: const IntrinsicColumnWidth(),
        tableCellsPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        tableBorder: TableBorder.all(color: theme.colorScheme.outlineVariant),
      ),
    );
  }
}
