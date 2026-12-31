import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/cubit/category_cubit.dart';
import 'package:wallet/counter/cubit/recurring_cubit.dart';
import 'package:wallet/counter/domain/amount_input.dart';
import 'package:wallet/counter/domain/category_display_name.dart';
import 'package:wallet/counter/domain/counter_category.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/counter/domain/recurring_entry.dart';
import 'package:wallet/counter/infrastructure/receipt_image_store.dart';
import 'package:wallet/counter/infrastructure/receipt_scanner_service.dart';
import 'package:wallet/counter/presentation/widgets/add_category_dialog.dart';
import 'package:wallet/counter/presentation/widgets/category_icon_widget.dart';
import 'package:wallet/counter/presentation/widgets/delete_dialog.dart';
import 'package:wallet/counter/presentation/widgets/receipt_photo.dart';
import 'package:wallet/l10n/l10n.dart';

/// "Every month"; [recurrence] null is "Never".
String recurrenceLabel(AppLocalizations l10n, Recurrence? recurrence) =>
    switch (recurrence) {
      null => l10n.repeatNever,
      Recurrence.daily => l10n.repeatDaily,
      Recurrence.weekly => l10n.repeatWeekly,
      Recurrence.monthly => l10n.repeatMonthly,
      Recurrence.yearly => l10n.repeatYearly,
    };

/// Adds a transaction, or edits one ([IncomeExpenseDialog.value]) or the rule
/// for one that repeats ([IncomeExpenseDialog.rule]).
class IncomeExpenseDialog extends StatefulWidget {
  const IncomeExpenseDialog({
    required this.isMinus,
    this.value,
    this.rule,
    this.repeats,
    super.key,
  }) : assert(value == null || rule == null, 'edits one thing');

  final bool isMinus;
  final IncomeExpense? value;
  final RecurringEntry? rule;

  /// The repetition picked at first for a new transaction.
  final Recurrence? repeats;

  /// Builds the receipt scanner. Swappable so tests can scan without a camera.
  @visibleForTesting
  static ReceiptScannerService Function() scannerFactory =
      ReceiptScannerService.new;

  @override
  State<IncomeExpenseDialog> createState() => _IncomeExpenseDialogState();
}

class _IncomeExpenseDialogState extends State<IncomeExpenseDialog> {
  final TextEditingController mainController = TextEditingController();
  final TextEditingController secondaryController = TextEditingController();
  final TextEditingController descriptionController = TextEditingController();
  CounterCategory? category;
  final categoryTextController = TextEditingController();
  final ReceiptScannerService _scanner = IncomeExpenseDialog.scannerFactory();
  bool _scanning = false;
  bool _saving = false;

  /// A photo scanned in this dialog, written to disk only on save.
  Uint8List? _newPhoto;

  /// The photo the entry already has, until it is removed here.
  late String? _savedPhoto = widget.value?.receiptImage;

  /// Shown under the amount when save is pressed without a usable amount.
  String? _amountError;

  void _clearAmountError(String _) {
    if (_amountError != null) setState(() => _amountError = null);
  }

  /// The transaction's editable time (stored as `updatedAt`). Defaults to now
  /// for a new entry, or the existing value when editing.
  late DateTime _when;

  late Recurrence? _repeats = widget.rule?.repeats ?? widget.repeats;

  Future<void> _pickRepeats() async {
    final picked = await showDialog<(Recurrence?,)>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.repeat),
        children: [
          // A rule always repeats; to end it there is delete.
          for (final option in [
            if (widget.rule == null) null,
            ...Recurrence.values,
          ])
            ListTile(
              title: Text(recurrenceLabel(context.l10n, option)),
              trailing: option == _repeats ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context, (option,)),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _repeats = picked.$1;
      // Only something that repeats can start in the future.
      final now = DateTime.now();
      if (_repeats == null && _when.isAfter(now)) _when = now;
    });
  }

  Future<void> _deleteRule() async {
    final recurring = context.read<RecurringCubit>();
    final navigator = Navigator.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (_) => const DeleteDialog(),
    );
    if (!(sure ?? false)) return;
    recurring.delete(widget.rule!.uuid);
    navigator.pop();
  }

  /// Opens the Material date picker then the time picker, combining both into
  /// [_when]. Cancelling either step leaves the current value unchanged.
  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // A rule's next date can't be moved into the past.
    final earliest = widget.rule == null ? DateTime(2000) : today;
    final latest = _repeats == null ? now : DateTime(now.year + 10);
    final date = await showDatePicker(
      context: context,
      initialDate: _when,
      // Earlier of 2000 and the entry's own date, later of today and its own
      // date: the picker asserts initialDate is within range, so a
      // future-dated entry (e.g. from a restored backup) or one before 2000
      // crashed the date picker when edited.
      firstDate: _when.isBefore(earliest) ? _when : earliest,
      lastDate: _when.isAfter(latest) ? _when : latest,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when),
    );
    if (!mounted) return;
    setState(() {
      _when = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _when.hour,
        time?.minute ?? _when.minute,
      );
    });
  }

  /// Explains that scanning is beta and how to take a good-quality photo.
  Future<void> _showScanInfo() async {
    final l10n = context.l10n;
    final tips = [l10n.scanTip1, l10n.scanTip2, l10n.scanTip3, l10n.scanTip4];
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Row(
            children: [
              Expanded(child: Text(l10n.scanReceipt)),
              Chip(
                label: Text(l10n.scanBetaBadge),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.scanBetaNotice),
                const SizedBox(height: 16),
                Text(
                  l10n.scanTipsTitle,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                for (final tip in tips)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('•  '),
                        Expanded(child: Text(tip)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.close),
            ),
          ],
        );
      },
    );
  }

  /// Asks the user for a capture source, then runs OCR and pre-fills the form.
  Future<void> _scanReceipt() async {
    if (_scanning) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: Text(context.l10n.scanFromCamera),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: Text(context.l10n.scanFromGallery),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        );
      },
    );
    if (source == null) return;

    setState(() => _scanning = true);
    try {
      final result = await _scanner.scan(source);
      if (!mounted || result == null) return;
      setState(() {
        if (result.amountCents != null) {
          final (whole, fraction) = splitAmount(result.amountCents!);
          mainController.text = whole;
          secondaryController.text = fraction;
        }
        // The full receipt text is long and noisy, so it goes into the
        // description only when the user chose that in settings.
        final save = SingletonSharedPreference.loadScanSave();
        if (save.savesText) {
          final existing = descriptionController.text.trim();
          descriptionController.text = existing.isEmpty
              ? result.markdown
              : '$existing\n\n${result.markdown}';
        }
        if (save.savesPhoto) _newPhoto = result.photo;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.scanFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> onSubmit(String value) async {
    if (_saving) return;
    final description = descriptionController.text;
    final amount = parseAmount(mainController.text, secondaryController.text);
    // A missing or zero amount used to close the dialog without saving,
    // silently dropping whatever else was entered.
    if (amount == null || amount == 0) {
      setState(() => _amountError = context.l10n.invalidAmount);
      return;
    }
    final bloc = context.read<CounterBloc>();
    final navigator = Navigator.of(context);
    final cents = widget.isMinus ? -amount : amount;
    final repeats = _repeats;
    final rule = widget.rule;
    if (rule != null || (repeats != null && widget.value == null)) {
      final recurring = context.read<RecurringCubit>();
      final text = description.trim().isEmpty ? null : description;
      if (rule != null) {
        unawaited(
          recurring.edit(
            rule.uuid,
            amountCents: cents,
            repeats: repeats!,
            next: _when,
            description: text,
            categoryUuid: category?.uuid,
          ),
        );
        navigator.pop();
        return;
      }
      final later = _when.isAfter(DateTime.now());
      recurring.add(
        amountCents: cents,
        repeats: repeats!,
        first: _when,
        description: text,
        categoryUuid: category?.uuid,
      );
      if (later) {
        navigator.pop();
        return;
      }
      // Its first occurrence is this transaction, saved below as usual.
    }
    String? receiptImage;
    if (_newPhoto != null) {
      _saving = true;
      final messenger = ScaffoldMessenger.of(context);
      final failed = context.l10n.receiptPhotoNotSaved;
      try {
        receiptImage = await context.read<ReceiptImageStore>().save(_newPhoto!);
      } on Object {
        // Out of space, say: the record matters more than its photo.
        messenger.showSnackBar(SnackBar(content: Text(failed)));
      }
    } else if (_savedPhoto == null && widget.value?.receiptImage != null) {
      receiptImage = '';
    }
    if (widget.value != null) {
      bloc.add(
        UpdateIncomeExpenseEvent(
          uuid: widget.value!.uuid,
          amountCents: cents,
          // Passed as-is: an emptied field clears the description.
          description: description,
          category: category,
          updatedAt: _when,
          receiptImage: receiptImage,
        ),
      );
    } else {
      bloc.add(
        IncomeExpenseEvent(
          amountCents: cents,
          description: description.isNotEmpty ? description : null,
          category: category,
          updatedAt: _when,
          receiptImage: receiptImage,
        ),
      );
    }
    if (mounted) navigator.pop();
  }

  @override
  void initState() {
    final value = widget.value;
    final rule = widget.rule;
    final amountCents = value?.amountCents ?? rule?.amountCents;
    if (amountCents != null) {
      final (whole, fraction) = splitAmount(amountCents);
      mainController.text = whole;
      secondaryController.text = fraction;
      // The live category object: the dropdown matches its selection by
      // equality.
      category = context
          .read<CounterCategoryCubit>()
          .byUuid(value?.categoryUuid ?? rule?.categoryUuid);
    }
    descriptionController.text = value?.description ?? rule?.description ?? '';
    _when = value?.updatedAt ?? rule?.nextAt ?? DateTime.now();
    super.initState();
  }

  var _categoryTextSet = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The shown name is translated, and localizations aren't reachable from
    // initState.
    if (!_categoryTextSet) {
      _categoryTextSet = true;
      categoryTextController.text = category?.displayName(context.l10n) ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          actions: [
            if (widget.rule != null)
              IconButton(
                tooltip: context.l10n.delete,
                onPressed: _deleteRule,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: SizedBox(
          width: MediaQuery.of(context).size.width,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: ElevatedButton(
              onPressed: () {
                onSubmit('');
              },
              child: Text(context.l10n.save),
            ),
          ),
        ),
        resizeToAvoidBottomInset: false,
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // A rule has no receipt: each time brings its own.
            if (widget.rule == null)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _scanning ? null : _scanReceipt,
                      icon: _scanning
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.document_scanner),
                      label: Text(
                        _scanning
                            ? context.l10n.scanningReceipt
                            : context.l10n.scanReceipt,
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.l10n.scanInfo,
                    onPressed: _showScanInfo,
                    icon: const Icon(Icons.info_outline),
                  ),
                ],
              ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: mainController,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 40,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    onChanged: _clearAmountError,
                    decoration: InputDecoration(
                      hintText: '0',
                      errorText: _amountError,
                      prefixIcon: widget.isMinus
                          ? const Icon(
                              Icons.remove,
                              color: Colors.redAccent,
                              size: 30,
                            )
                          : const Icon(
                              Icons.add,
                              color: Colors.greenAccent,
                              size: 30,
                            ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.primary,
                          width: 3,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.onPrimary,
                          width: 3,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: secondaryController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    maxLength: 2,
                    style: const TextStyle(
                      fontSize: 40,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    onChanged: _clearAmountError,
                    decoration: InputDecoration(
                      hintText: '00',
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.primary,
                          width: 3,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.onPrimary,
                          width: 3,
                        ),
                      ),
                    ),
                    onSubmitted: onSubmit,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            BlocBuilder<CounterCategoryCubit, List<CounterCategory>>(
              builder: (context, _) {
                final cubit = context.read<CounterCategoryCubit>();
                final type =
                    widget.isMinus ? CategoryType.expense : CategoryType.income;
                return DropdownMenu<CounterCategory>(
                  width: width - 40,
                  controller: categoryTextController,
                  initialSelection: category,
                  inputDecorationTheme: InputDecorationTheme(
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(
                        color: Theme.of(context).colorScheme.primary,
                        width: 3,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(
                        color: Theme.of(context).colorScheme.onPrimary,
                        width: 3,
                      ),
                    ),
                  ),
                  onSelected: (value) {
                    setState(() {
                      category = value;
                    });
                  },
                  leadingIcon: category != null && category!.iconCode != null
                      ? CategoryIcon(
                          iconCode: category!.iconCode!,
                          colorCode: category!.colorCode,
                        )
                      : IconButton(
                          onPressed: () {
                            showDialog<void>(
                              context: context,
                              builder: (context) {
                                return AddCounterCategoryDialog(
                                  isMinus: widget.isMinus,
                                );
                              },
                            );
                          },
                          icon: const Icon(Icons.add),
                        ),
                  // Display order, without archived categories (but with
                  // the entry's own, so editing it keeps it).
                  dropdownMenuEntries: cubit.tree
                      .where(
                        (element) =>
                            element.type == type &&
                            (!cubit.isArchived(element) ||
                                element.uuid == category?.uuid),
                      )
                      .map(
                        (e) => DropdownMenuEntry(
                          value: e,
                          label: e.displayName(context.l10n),
                          // Subcategories sit indented under their parent.
                          leadingIcon: e.iconCode != null
                              ? Padding(
                                  padding: EdgeInsetsDirectional.only(
                                    start: e.isSubcategory ? 24 : 0,
                                  ),
                                  child: CategoryIcon(
                                    iconCode: e.iconCode!,
                                    colorCode: e.colorCode,
                                  ),
                                )
                              : null,
                          trailingIcon: IconButton(
                            onPressed: () {
                              showDialog<void>(
                                context: context,
                                builder: (context) {
                                  return AddCounterCategoryDialog(
                                    isMinus: widget.isMinus,
                                    value: e,
                                  );
                                },
                              );
                            },
                            icon: const Icon(Icons.edit),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.rule == null
                    ? context.l10n.dateTime
                    : context.l10n.nextDate,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickWhen,
              icon: const Icon(Icons.event),
              label: Text(
                DateFormat.yMMMd(Localizations.localeOf(context).languageCode)
                    .add_jm()
                    .format(_when),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                alignment: Alignment.centerLeft,
              ),
            ),
            if (widget.value == null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickRepeats,
                icon: const Icon(Icons.repeat),
                label: Text(
                  '${context.l10n.repeat}: '
                  '${recurrenceLabel(context.l10n, _repeats)}',
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  alignment: Alignment.centerLeft,
                ),
              ),
            ],
            const SizedBox(height: 20),
            TextField(
              controller: descriptionController,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.send,
              maxLines: 5,
              style: const TextStyle(
                fontSize: 20,
              ),
              decoration: InputDecoration(
                hintText: context.l10n.description,
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                    width: 3,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.onPrimary,
                    width: 3,
                  ),
                ),
              ),
              onSubmitted: onSubmit,
            ),
            if (_newPhoto != null || _savedPhoto != null) ...[
              const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: _newPhoto != null
                        ? ReceiptThumbnail(image: MemoryImage(_newPhoto!))
                        : ReceiptPhoto(name: _savedPhoto!),
                  ),
                  IconButton(
                    tooltip: context.l10n.removeReceiptPhoto,
                    onPressed: () => setState(() {
                      _newPhoto = null;
                      _savedPhoto = null;
                    }),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ],
            // Room to scroll clear of the save button.
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }
}
