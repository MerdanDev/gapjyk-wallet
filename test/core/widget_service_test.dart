import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/app/app_dependencies.dart';
import 'package:wallet/core/widget_period_cubit.dart';
import 'package:wallet/counter/counter.dart';
import 'package:wallet/counter/domain/date_filter.dart';

import '../helpers/helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('home_widget');

  late AppDependencies app;
  late Map<String, Object?> saved;
  late List<String> updated;

  setUp(() async {
    saved = {};
    updated = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments as Map?;
      if (call.method == 'saveWidgetData') {
        saved[args!['id'] as String] = args['data'];
      } else if (call.method == 'updateWidget') {
        updated.add(args!['qualifiedAndroidName'] as String);
      }
      return null;
    });
    app = await createTestApp();
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> add(int cents, DateTime at) async {
    app.bloc.add(IncomeExpenseEvent(amountCents: cents, updatedAt: at));
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  test('income and expense follow the chosen period, the balance does not',
      () async {
    final now = DateTime.now();
    await add(5000, now);
    await add(-2000, now);
    await add(-700, DateTime(now.year - 1, now.month, 15));

    await app.widgets.sync();
    expect(saved['balance'], contains('23'));
    expect(saved['income'], contains('50'));
    expect(saved['expense'], contains('20'));
    expect(saved['period_label'], 'This month');
    expect(
      saved['period_end'],
      '${DateTime(now.year, now.month + 1).millisecondsSinceEpoch}',
    );

    await app.widgetPeriod.change(DateFilter.all);
    await app.widgets.sync();
    expect(saved['balance'], contains('23'));
    expect(saved['expense'], contains('27'));
    expect(saved['period_label'], 'All time');
    expect(saved['period_end'], '');
  });

  test('hidden amounts are hidden on the widgets too', () async {
    await app.hideAmounts.toggle();
    await app.widgets.sync();
    for (final key in [
      'balance', 'income', 'expense', 'zero', //
      'chart_income', 'chart_expense',
    ]) {
      expect(saved[key], contains('••••'), reason: key);
    }
    await app.hideAmounts.toggle();
    await app.widgets.sync();
    expect(saved['zero'], startsWith('0.00'));
  });

  test('pushes again only when something shown changes', () async {
    await app.widgets.sync();
    expect(updated, hasLength(5));
    await app.widgets.sync();
    expect(updated, hasLength(5));
  });

  test('the period defaults to this month and is remembered', () async {
    expect(app.widgetPeriod.state, DateFilter.month);
    await app.widgetPeriod.change(DateFilter.week);
    expect(WidgetPeriodCubit().state, DateFilter.week);
  });

  test('the native widgets read every key that is saved', () async {
    // Without expenses first: drawing a chart needs a folder the test host
    // lacks, and then nothing of the chart widget is saved.
    await app.widgets.sync();
    await add(-2000, DateTime.now());
    await app.widgets.sync();
    final kotlin = Directory('android/app/src/main/kotlin')
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.readAsStringSync())
        .join();
    // The label of the icon-only income button is not shown on either side.
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final key in saved.keys.toSet()..remove('add_income')) {
      expect(kotlin, contains('"$key"'));
    }
    for (final provider in updated) {
      // In full: a development build's app id is not the classes' package.
      const package = 'dev.merdan.wallet.';
      expect(provider, startsWith(package));
      final name = provider.substring(package.length);
      expect(kotlin, matches(RegExp('class $name ?:')));
      expect(manifest, contains('android:name=".$name"'));
    }
  });

  test('the chart widgets name the month in the language of the app', () async {
    await app.localization.changeLocale('tk');
    await app.widgets.sync();
    expect(saved['chart_title'], contains('${DateTime.now().year}'));
    expect(saved['budget_title'], startsWith('Býujetler · '));
  });
}
