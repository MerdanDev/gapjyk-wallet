import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/domain/income_expense.dart';
import 'package:wallet/l10n/l10n.dart';

/// Deletes [entry] at once and offers Undo for a few seconds.
void deleteEntryWithUndo(BuildContext context, IncomeExpense entry) {
  // The row that asked is gone by the time these are needed.
  final bloc = context.read<CounterBloc>()
    ..add(RemoveEvent(entry.uuid, undoable: true));
  final l10n = context.l10n;
  final shown =
      (ScaffoldMessenger.of(context)..hideCurrentSnackBar()).showSnackBar(
    SnackBar(
      content: Text(l10n.transactionDeleted),
      duration: const Duration(seconds: 6),
      // With an action it would otherwise stay until dismissed.
      persist: false,
      action: SnackBarAction(
        label: l10n.undo,
        onPressed: () => bloc.add(UndoRemoveEvent(entry)),
      ),
    ),
  );
  unawaited(
    shown.closed.then((reason) {
      if (reason != SnackBarClosedReason.action && !bloc.isClosed) {
        bloc.add(RemoveFinalEvent(entry));
      }
    }),
  );
}
