import 'dart:math';

import 'package:sqflite_sqlcipher/sqlite_api.dart'
    show ConflictAlgorithm, Database, Transaction;

enum EntryKind { income, expense }

class FinanceSnapshot {
  const FinanceSnapshot({
    required this.incomeMinor,
    required this.expenseMinor,
    required this.todayMinor,
    required this.weekMinor,
    required this.monthMinor,
    required this.byCategory,
    required this.recent,
    required this.budgets,
    required this.accounts,
  });

  final int incomeMinor;
  final int expenseMinor;
  final int todayMinor;
  final int weekMinor;
  final int monthMinor;
  final Map<String, int> byCategory;
  final List<Map<String, Object?>> recent;
  final List<Map<String, Object?>> budgets;
  final List<Map<String, Object?>> accounts;
}

class FinanceRepository {
  const FinanceRepository(this.database);

  final Database database;

  Future<List<Map<String, Object?>>> categories() => database.query(
    'categories',
    orderBy: 'is_default DESC, name COLLATE NOCASE',
  );

  Future<void> saveCategory({
    String? id,
    required String name,
    required int iconCode,
    required int colorValue,
  }) async {
    final categoryId = id ?? _id();
    await database.insert(
      'categories',
      {
        'id': categoryId,
        'name': name.trim(),
        'icon_code': iconCode,
        'color_value': colorValue,
        'is_default': 0,
      },
      conflictAlgorithm: id == null
          ? ConflictAlgorithm.abort
          : ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCustomCategory(String id) async {
    await database.delete(
      'categories',
      where: 'id = ? AND is_default = 0',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, Object?>>> accounts() => database.query(
    'finance_accounts',
    orderBy: "CASE kind WHEN 'bank' THEN 0 WHEN 'ewallet' THEN 1 WHEN 'cash' THEN 2 ELSE 3 END, name COLLATE NOCASE",
  );

  Future<String> saveAccount({
    String? id,
    required String kind,
    required String name,
    required int openingBalanceMinor,
  }) async {
    final normalizedName = name.trim();
    final now = DateTime.now().toIso8601String();
    final accountId = id ?? _id();
    await database.transaction((txn) async {
      if (id == null) {
        await txn.insert('finance_accounts', {
          'id': accountId,
          'kind': kind,
          'name': normalizedName,
          'opening_balance_minor': openingBalanceMinor,
          'balance_minor': openingBalanceMinor,
          'created_at': now,
          'updated_at': now,
        });
      } else {
        final rows = await txn.query(
          'finance_accounts',
          columns: ['opening_balance_minor', 'balance_minor'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty) throw StateError('Account no longer exists.');
        final previousOpening = (rows.single['opening_balance_minor'] as num)
            .toInt();
        final currentBalance = (rows.single['balance_minor'] as num).toInt();
        await txn.update(
          'finance_accounts',
          {
            'kind': kind,
            'name': normalizedName,
            'opening_balance_minor': openingBalanceMinor,
            'balance_minor':
                currentBalance + openingBalanceMinor - previousOpening,
            'updated_at': now,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
    return accountId;
  }

  Future<void> deleteAccount(String id) =>
      database.delete('finance_accounts', where: 'id = ?', whereArgs: [id]);

  Future<List<Map<String, Object?>>> transactions({
    EntryKind? kind,
    String? categoryId,
    DateTime? start,
    DateTime? end,
  }) async {
    final filters = <String>[];
    final args = <Object?>[];
    if (kind != null) {
      filters.add('t.type = ?');
      args.add(kind.name);
    }
    if (categoryId != null) {
      filters.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (start != null) {
      filters.add('t.occurred_at >= ?');
      args.add(_dateStart(start));
    }
    if (end != null) {
      filters.add('t.occurred_at < ?');
      args.add(_dateStart(end.add(const Duration(days: 1))));
    }
    return database.rawQuery('''
      SELECT t.*, c.name AS category_name, c.icon_code, c.color_value,
             a.name AS account_name, a.kind AS account_kind
      FROM transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      LEFT JOIN finance_accounts a ON a.id = t.account_id
      ${filters.isEmpty ? '' : 'WHERE ${filters.join(' AND ')}'}
      ORDER BY t.occurred_at DESC, t.created_at DESC
    ''', args);
  }

  Future<void> saveTransaction({
    String? id,
    required EntryKind kind,
    required int amountMinor,
    required String? categoryId,
    required DateTime occurredAt,
    String? accountId,
    String? note,
  }) async {
    final now = DateTime.now().toIso8601String();
    await database.transaction((txn) async {
      final existing = id == null
          ? null
          : await txn.query(
              'transactions',
              where: 'id = ?',
              whereArgs: [id],
              limit: 1,
            );
      if (existing != null && existing.isNotEmpty) {
        await _changeAccountBalance(
          txn,
          existing.single['account_id'] as String?,
          _signedAmount(
            existing.single['type']! as String,
            (existing.single['amount_minor'] as num).toInt(),
          ),
          reverse: true,
        );
      }
      final transactionId = id ?? _id();
      await txn.insert('transactions', {
        'id': transactionId,
        'type': kind.name,
        'amount_minor': amountMinor,
        'category_id': categoryId,
        'account_id': accountId,
        'occurred_at': occurredAt.toIso8601String(),
        'note': note?.trim().isEmpty ?? true ? null : note!.trim(),
        'created_at': existing?.firstOrNull?['created_at'] ?? now,
        'updated_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _changeAccountBalance(
        txn,
        accountId,
        _signedAmount(kind.name, amountMinor),
      );
    });
  }

  Future<void> deleteTransaction(String id) =>
      database.transaction((txn) async {
        final rows = await txn.query(
          'transactions',
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty) return;
        await _changeAccountBalance(
          txn,
          rows.single['account_id'] as String?,
          _signedAmount(
            rows.single['type']! as String,
            (rows.single['amount_minor'] as num).toInt(),
          ),
          reverse: true,
        );
        await txn.delete('transactions', where: 'id = ?', whereArgs: [id]);
      });

  Future<void> _changeAccountBalance(
    Transaction transaction,
    String? accountId,
    int signedAmount, {
    bool reverse = false,
  }) async {
    if (accountId == null) return;
    await transaction.rawUpdate(
      'UPDATE finance_accounts SET balance_minor = balance_minor + ?, updated_at = ? WHERE id = ?',
      [
        reverse ? -signedAmount : signedAmount,
        DateTime.now().toIso8601String(),
        accountId,
      ],
    );
  }

  int _signedAmount(String type, int amountMinor) =>
      type == EntryKind.income.name ? amountMinor : -amountMinor;

  Future<void> setBudget({
    required String cadence,
    required int limitMinor,
    required bool enabled,
  }) async {
    await database.insert('budgets', {
      'id': 'budget-$cadence',
      'cadence': cadence,
      'limit_minor': limitMinor,
      'enabled': enabled ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, Object?>>> budgets() => database.query(
    'budgets',
    orderBy: "CASE cadence WHEN 'daily' THEN 0 WHEN 'weekly' THEN 1 ELSE 2 END",
  );

  Future<FinanceSnapshot> snapshot({DateTime? now}) async {
    final current = now ?? DateTime.now();
    final firstOfMonth = DateTime(current.year, current.month);
    final monday = DateTime(
      current.year,
      current.month,
      current.day - (current.weekday - DateTime.monday),
    );
    final allTotals = await database.rawQuery('''
      SELECT type, SUM(amount_minor) AS amount
      FROM transactions GROUP BY type
    ''');
    int total(String type) {
      for (final row in allTotals) {
        if (row['type'] == type) return (row['amount'] as num?)?.toInt() ?? 0;
      }
      return 0;
    }

    Future<int> expensesFrom(DateTime date) async {
      final rows = await database.rawQuery(
        "SELECT COALESCE(SUM(amount_minor), 0) AS amount FROM transactions WHERE type = 'expense' AND occurred_at >= ?",
        [_dateStart(date)],
      );
      return (rows.single['amount'] as num).toInt();
    }

    final categoryRows = await database.rawQuery(
      '''
      SELECT COALESCE(c.name, 'Other') AS name, SUM(t.amount_minor) AS amount
      FROM transactions t LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.type = 'expense' AND t.occurred_at >= ?
      GROUP BY COALESCE(c.name, 'Other') ORDER BY amount DESC
    ''',
      [_dateStart(firstOfMonth)],
    );
    final recent = await database.rawQuery('''
      SELECT t.*, c.name AS category_name, c.icon_code, c.color_value,
             a.name AS account_name, a.kind AS account_kind
      FROM transactions t LEFT JOIN categories c ON c.id = t.category_id
      LEFT JOIN finance_accounts a ON a.id = t.account_id
      ORDER BY t.occurred_at DESC LIMIT 5
    ''');
    return FinanceSnapshot(
      incomeMinor: total('income'),
      expenseMinor: total('expense'),
      todayMinor: await expensesFrom(
        DateTime(current.year, current.month, current.day),
      ),
      weekMinor: await expensesFrom(monday),
      monthMinor: await expensesFrom(firstOfMonth),
      byCategory: {
        for (final row in categoryRows)
          row['name'] as String: (row['amount'] as num).toInt(),
      },
      recent: recent,
      budgets: await budgets(),
      accounts: await accounts(),
    );
  }

  Future<int> spentForCadence(String cadence, {DateTime? now}) async {
    final current = now ?? DateTime.now();
    final start = switch (cadence) {
      'daily' => DateTime(current.year, current.month, current.day),
      'weekly' => DateTime(
        current.year,
        current.month,
        current.day - (current.weekday - DateTime.monday),
      ),
      'monthly' => DateTime(current.year, current.month),
      _ => throw ArgumentError.value(cadence, 'cadence'),
    };
    final rows = await database.rawQuery(
      "SELECT COALESCE(SUM(amount_minor), 0) AS amount FROM transactions WHERE type = 'expense' AND occurred_at >= ?",
      [_dateStart(start)],
    );
    return (rows.single['amount'] as num).toInt();
  }
}

String formatNpr(int amountMinor) {
  final major = amountMinor.abs() ~/ 100;
  final cents = (amountMinor.abs() % 100).toString().padLeft(2, '0');
  final digits = major.toString();
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write(',');
    grouped.write(digits[i]);
  }
  return '${amountMinor < 0 ? '-' : ''}Rs. $grouped.$cents';
}

String _id() {
  final random = Random.secure();
  return List<int>.generate(
    16,
    (_) => random.nextInt(256),
  ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
}

String _dateStart(DateTime date) =>
    DateTime(date.year, date.month, date.day).toIso8601String();
