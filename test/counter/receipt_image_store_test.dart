import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/key_data.dart';
import 'package:wallet/core/shared_preference.dart';
import 'package:wallet/counter/application/budget_alerts.dart';
import 'package:wallet/counter/bloc/bloc.dart';
import 'package:wallet/counter/domain/scan_save.dart';
import 'package:wallet/counter/infrastructure/backup_codec.dart';
import 'package:wallet/counter/infrastructure/receipt_image_store.dart';

import '../helpers/helpers.dart';

void main() {
  late Directory temp;
  late ReceiptImageStore store;
  final jpeg = Uint8List.fromList([1, 2, 3]);

  setUp(() {
    temp = Directory.systemTemp.createTempSync('receipts');
    store = ReceiptImageStore(directory: () async => temp);
  });
  tearDown(() => temp.deleteSync(recursive: true));

  test('saves, finds and deletes a photo', () async {
    final name = await store.save(jpeg);
    expect(await (await store.find(name))!.readAsBytes(), jpeg);
    await store.delete(name);
    expect(await store.find(name), isNull);
    // Deleting it again is harmless.
    await store.delete(name);
  });

  test('never leaves its folder', () async {
    final outside = File('${temp.parent.path}/outside.jpg')
      ..writeAsBytesSync(jpeg);
    addTearDown(outside.deleteSync);
    expect(await store.find('../outside.jpg'), isNull);
  });

  group('with entries', () {
    late CounterBloc bloc;

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 50));

    setUp(() async {
      final app = await createTestApp();
      bloc = CounterBloc(
        repository: app.repository,
        categories: app.categories,
        alerts: BudgetAlerts(
          budgets: app.budgets,
          categories: app.categories,
          localization: app.localization,
          currency: app.currency,
          hideAmounts: app.hideAmounts,
        ),
        receiptImages: store,
      );
      addTearDown(bloc.close);
      await settle();
    });

    Future<String> addWithPhoto() async {
      final name = await store.save(jpeg);
      bloc.add(IncomeExpenseEvent(amountCents: -100, receiptImage: name));
      await settle();
      return name;
    }

    test('an edit keeps the photo unless it is removed', () async {
      final name = await addWithPhoto();
      final uuid = bloc.state.entries.single.uuid;

      bloc.add(UpdateIncomeExpenseEvent(uuid: uuid, amountCents: -200));
      await settle();
      expect(bloc.state.entries.single.receiptImage, name);
      expect(await store.find(name), isNotNull);

      bloc.add(UpdateIncomeExpenseEvent(uuid: uuid, receiptImage: ''));
      await settle();
      expect(bloc.state.entries.single.receiptImage, isNull);
      expect(await store.find(name), isNull);
    });

    test('deleting an entry deletes its photo', () async {
      final name = await addWithPhoto();
      bloc.add(RemoveEvent(bloc.state.entries.single.uuid));
      await settle();
      expect(await store.find(name), isNull);
    });

    test('a backup carries the file name', () async {
      final name = await addWithPhoto();
      final bytes = encodeBackup(
        currency: '',
        categories: const [],
        budgets: const [],
        entries: bloc.state.entries,
      );
      expect(decodeBackup(bytes).entries.single.receiptImage, name);
    });
  });

  test('the old scan switch carries over to the new choice', () async {
    await initTestPreferences();
    expect(SingletonSharedPreference.loadScanSave(), ScanSave.amount);
    await initTestPreferences({KeyData.scanTextToDescription: true});
    expect(SingletonSharedPreference.loadScanSave(), ScanSave.text);
    await SingletonSharedPreference.setScanSave(ScanSave.both);
    expect(SingletonSharedPreference.loadScanSave(), ScanSave.both);
  });
}
