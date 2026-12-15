import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yoursavings/data/app_database.dart';
import 'package:yoursavings/features/finance/finance_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory temporaryDirectory;
  late AppDatabase appDatabase;
  late FinanceRepository repository;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'yoursavings_finance_',
    );
    appDatabase = AppDatabase.forTesting(
      factory: databaseFactoryFfi,
      path: path.join(temporaryDirectory.path, 'test.db'),
    );
    repository = FinanceRepository(await appDatabase.open());
  });

  tearDown(() async {
    await appDatabase.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('formats NPR amounts consistently', () {
    expect(formatNpr(150000), 'Rs. 1,500.00');
    expect(formatNpr(99), 'Rs. 0.99');
    expect(formatNpr(-123456), '-Rs. 1,234.56');
  });

  test('creates, edits, and deletes custom categories', () async {
    await repository.saveCategory(
      id: 'custom-food',
      name: 'Coffee',
      iconCode: 0xe0f4,
      colorValue: 0xff123456,
    );
    await repository.saveCategory(
      id: 'custom-food',
      name: 'Coffee and tea',
      iconCode: 0xe0f4,
      colorValue: 0xff654321,
    );

    var categories = await repository.categories();
    final custom = categories.singleWhere((row) => row['id'] == 'custom-food');
    expect(custom['name'], 'Coffee and tea');
    expect(custom['is_default'], 0);

    await repository.deleteCustomCategory('custom-food');
    categories = await repository.categories();
    expect(categories, hasLength(12));
    await repository.deleteCustomCategory('default-1');
    expect(await repository.categories(), hasLength(12));
  });

  test(
    'tracks balances across multiple accounts and transaction changes',
    () async {
      final bankId = await repository.saveAccount(
        kind: 'bank',
        name: 'NIC Asia',
        openingBalanceMinor: 100000000,
      );
      final walletId = await repository.saveAccount(
        kind: 'ewallet',
        name: 'eSewa',
        openingBalanceMinor: 1000000,
      );
      final salary = (await repository.categories()).singleWhere(
        (row) => row['name'] == 'Salary',
      );

      await repository.saveTransaction(
        id: 'salary-one',
        kind: EntryKind.income,
        amountMinor: 2500000,
        categoryId: salary['id']! as String,
        occurredAt: DateTime(2026, 12, 2),
        accountId: bankId,
      );
      await repository.saveTransaction(
        kind: EntryKind.income,
        amountMinor: 500000,
        categoryId: salary['id']! as String,
        occurredAt: DateTime(2026, 12, 2),
        accountId: walletId,
      );
      var accounts = await repository.accounts();
      expect(
        accounts.singleWhere((row) => row['id'] == bankId)['balance_minor'],
        102500000,
      );
      expect(
        accounts.singleWhere((row) => row['id'] == walletId)['balance_minor'],
        1500000,
      );

      await repository.saveTransaction(
        id: 'salary-one',
        kind: EntryKind.income,
        amountMinor: 3000000,
        categoryId: salary['id']! as String,
        occurredAt: DateTime(2026, 12, 2),
        accountId: walletId,
      );
      accounts = await repository.accounts();
      expect(
        accounts.singleWhere((row) => row['id'] == bankId)['balance_minor'],
        100000000,
      );
      expect(
        accounts.singleWhere((row) => row['id'] == walletId)['balance_minor'],
        4500000,
      );

      final bankRows = await repository.transactions(kind: EntryKind.income);
      expect(
        bankRows.singleWhere(
          (row) => row['id'] == 'salary-one',
        )['account_name'],
        'eSewa',
      );
      await repository.deleteTransaction('salary-one');
      accounts = await repository.accounts();
      expect(
        accounts.singleWhere((row) => row['id'] == walletId)['balance_minor'],
        1500000,
      );

      await repository.saveAccount(
        id: bankId,
        kind: 'bank',
        name: 'NIC Asia',
        openingBalanceMinor: 105000000,
      );
      accounts = await repository.accounts();
      expect(
        accounts.singleWhere((row) => row['id'] == bankId)['balance_minor'],
        105000000,
      );
    },
  );

  test('calculates all-time, daily, weekly, and monthly totals', () async {
    final now = DateTime(2026, 12, 2, 12);
    await repository.saveTransaction(
      kind: EntryKind.income,
      amountMinor: 200000,
      categoryId: null,
      occurredAt: now,
    );
    await repository.saveTransaction(
      kind: EntryKind.expense,
      amountMinor: 25000,
      categoryId: 'default-2',
      occurredAt: DateTime(2026, 12, 2, 8),
      note: 'Groceries',
    );
    await repository.saveTransaction(
      kind: EntryKind.expense,
      amountMinor: 30000,
      categoryId: 'default-1',
      occurredAt: DateTime(2026, 12, 1, 9),
    );
    await repository.saveTransaction(
      kind: EntryKind.expense,
      amountMinor: 90000,
      categoryId: null,
      occurredAt: DateTime(2026, 11, 30, 9),
    );

    final snapshot = await repository.snapshot(now: now);
    expect(snapshot.incomeMinor, 200000);
    expect(snapshot.expenseMinor, 145000);
    expect(snapshot.todayMinor, 25000);
    expect(snapshot.weekMinor, 145000);
    expect(snapshot.monthMinor, 55000);
    expect(snapshot.byCategory['Food & Groceries'], 25000);
    expect(snapshot.byCategory['House Rent'], 30000);
  });

  test('keeps daily, weekly, and monthly limits independent', () async {
    final now = DateTime(2026, 12, 2, 12);
    await repository.saveTransaction(
      kind: EntryKind.expense,
      amountMinor: 12500,
      categoryId: null,
      occurredAt: now,
    );
    await repository.setBudget(
      cadence: 'daily',
      limitMinor: 10000,
      enabled: true,
    );
    await repository.setBudget(
      cadence: 'weekly',
      limitMinor: 50000,
      enabled: false,
    );

    expect(await repository.spentForCadence('daily', now: now), 12500);
    expect(await repository.spentForCadence('weekly', now: now), 12500);
    expect(await repository.spentForCadence('monthly', now: now), 12500);
    final budgets = await repository.budgets();
    expect(budgets, hasLength(2));
    expect(budgets.first['cadence'], 'daily');
    expect(budgets.first['enabled'], 1);
    expect(budgets.last['cadence'], 'weekly');
    expect(budgets.last['enabled'], 0);
  });
}
