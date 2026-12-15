import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;
import 'package:sqflite_sqlcipher/sqlite_api.dart'
    show Database, DatabaseFactory, OpenDatabaseOptions;

const int appDatabaseSchemaVersion = 4;

class AppDatabase {
  AppDatabase() : _testingFactory = null, _testingPath = null;

  AppDatabase.forTesting({
    required DatabaseFactory factory,
    required String path,
  }) : _testingFactory = factory,
       _testingPath = path;

  static const _databaseFileName = 'yoursavings.db';
  static const _encryptionKeyName = 'yoursavings.database.key.v1';
  static const _secureStorage = FlutterSecureStorage();

  final DatabaseFactory? _testingFactory;
  final String? _testingPath;
  Database? _database;

  Future<Database> open() async {
    if (_database case final database?) return database;

    Future<void> configure(Database database) async {
      await database.execute('PRAGMA foreign_keys = ON');
    }

    Future<void> create(Database database, int version) async {
      await _createSchema(database);
    }

    Future<void> upgrade(
      Database database,
      int oldVersion,
      int newVersion,
    ) async {
      if (oldVersion < 2) {
        await database.execute(
          'ALTER TABLE calendar_events ADD COLUMN color_value INTEGER NOT NULL DEFAULT 0',
        );
        await database.execute('ALTER TABLE tasks ADD COLUMN reminder_at TEXT');
      }
      if (oldVersion < 3) {
        await database.execute(
          'ALTER TABLE metal_price_cache ADD COLUMN previous_price_minor INTEGER',
        );
        await database.execute(
          'ALTER TABLE metal_price_cache ADD COLUMN change_minor INTEGER',
        );
        await database.execute(
          'ALTER TABLE metal_price_cache ADD COLUMN change_percent REAL',
        );
      }
      if (oldVersion < 4) {
        await _createFinanceAccountsTable(database);
        await database.execute(
          'ALTER TABLE transactions ADD COLUMN account_id TEXT REFERENCES finance_accounts(id) ON DELETE SET NULL',
        );
        await database.insert('categories', {
          'id': 'default-12',
          'name': 'Salary',
          'icon_code': 0xe8f9,
          'color_value': 0xff4f8063,
          'is_default': 1,
        }, conflictAlgorithm: sqlcipher.ConflictAlgorithm.ignore);
      }
    }

    if (_testingFactory case final factory?) {
      _database = await factory.openDatabase(
        _testingPath!,
        options: OpenDatabaseOptions(
          version: appDatabaseSchemaVersion,
          onConfigure: configure,
          onCreate: create,
          onUpgrade: upgrade,
        ),
      );
      return _database!;
    }

    final databasePath = path.join(
      await sqlcipher.getDatabasesPath(),
      _databaseFileName,
    );
    _database = await sqlcipher.openDatabase(
      databasePath,
      password: await _loadOrCreateEncryptionKey(),
      version: appDatabaseSchemaVersion,
      onConfigure: configure,
      onCreate: create,
      onUpgrade: upgrade,
    );
    return _database!;
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }

  Future<String> _loadOrCreateEncryptionKey() async {
    final storedKey = await _secureStorage.read(key: _encryptionKeyName);
    if (storedKey != null) return storedKey;

    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final key = base64UrlEncode(bytes);
    await _secureStorage.write(key: _encryptionKeyName, value: key);
    return key;
  }
}

Future<void> _createFinanceAccountsTable(Database database) =>
    database.execute('''
  CREATE TABLE finance_accounts (
    id TEXT PRIMARY KEY,
    kind TEXT NOT NULL CHECK(kind IN ('ewallet', 'bank', 'cash', 'other')),
    name TEXT NOT NULL,
    opening_balance_minor INTEGER NOT NULL DEFAULT 0 CHECK(opening_balance_minor >= 0),
    balance_minor INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    UNIQUE(kind, name)
  )
''');

Future<void> _createSchema(Database database) async {
  await database.execute('''
    CREATE TABLE categories (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL UNIQUE,
      icon_code INTEGER NOT NULL,
      color_value INTEGER NOT NULL,
      is_default INTEGER NOT NULL DEFAULT 0
    )
  ''');
  await _createFinanceAccountsTable(database);
  await database.execute('''
    CREATE TABLE transactions (
      id TEXT PRIMARY KEY,
      type TEXT NOT NULL CHECK(type IN ('income', 'expense')),
      amount_minor INTEGER NOT NULL CHECK(amount_minor > 0),
      category_id TEXT,
      occurred_at TEXT NOT NULL,
      note TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      account_id TEXT,
      FOREIGN KEY(category_id) REFERENCES categories(id) ON DELETE SET NULL,
      FOREIGN KEY(account_id) REFERENCES finance_accounts(id) ON DELETE SET NULL
    )
  ''');
  await database.execute('''
    CREATE TABLE budgets (
      id TEXT PRIMARY KEY,
      cadence TEXT NOT NULL UNIQUE CHECK(cadence IN ('daily', 'weekly', 'monthly')),
      limit_minor INTEGER NOT NULL CHECK(limit_minor >= 0),
      enabled INTEGER NOT NULL DEFAULT 1
    )
  ''');
  await database.execute('''
    CREATE TABLE calendar_events (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      description TEXT,
      starts_at TEXT NOT NULL,
      ends_at TEXT,
      reminder_minutes INTEGER,
      recurrence_rule TEXT
      ,color_value INTEGER NOT NULL DEFAULT 0
    )
  ''');
  await database.execute('''
    CREATE TABLE tasks (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      description TEXT,
      due_at TEXT,
      priority INTEGER NOT NULL DEFAULT 1,
      completed INTEGER NOT NULL DEFAULT 0
      ,reminder_at TEXT
    )
  ''');
  await database.execute('''
    CREATE TABLE cycle_entries (
      id TEXT PRIMARY KEY,
      started_on TEXT NOT NULL,
      ended_on TEXT,
      symptoms_json TEXT,
      notes TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');
  await database.execute('''
    CREATE TABLE journal_entries (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      body TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      mood TEXT,
      tags_json TEXT
    )
  ''');
  await database.execute('''
    CREATE TABLE app_settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )
  ''');
  await database.execute('''
    CREATE TABLE metal_price_cache (
      id TEXT PRIMARY KEY,
      metal TEXT NOT NULL,
      unit TEXT NOT NULL,
      currency_code TEXT NOT NULL,
      price_minor INTEGER NOT NULL,
      previous_price_minor INTEGER,
      change_minor INTEGER,
      change_percent REAL,
      source TEXT NOT NULL,
      observed_at TEXT NOT NULL,
      fetched_at TEXT NOT NULL
    )
  ''');
  await database.execute(
    'CREATE INDEX transactions_occurred_at_idx ON transactions(occurred_at)',
  );
  await database.execute(
    'CREATE INDEX journal_entries_created_at_idx ON journal_entries(created_at)',
  );
  await _seedDefaultCategories(database);
}

Future<void> _seedDefaultCategories(Database database) async {
  const categories = <({String name, int icon, int color})>[
    (name: 'House Rent', icon: 0xe318, color: 0xff67816a),
    (name: 'Food & Groceries', icon: 0xe25a, color: 0xffd08a48),
    (name: 'Household Supplies', icon: 0xe31e, color: 0xff7c8ea1),
    (name: 'Transportation', icon: 0xe1d7, color: 0xff6785a7),
    (name: 'Healthcare', icon: 0xe3f3, color: 0xffb96f6f),
    (name: 'Shopping', icon: 0xe59c, color: 0xff9279a5),
    (name: 'Entertainment', icon: 0xe40f, color: 0xffc27e8c),
    (name: 'Education', icon: 0xe80c, color: 0xff7d8c58),
    (name: 'Utilities', icon: 0xe1ff, color: 0xffc28d55),
    (name: 'Personal Care', icon: 0xe87c, color: 0xffb47891),
    (name: 'Other', icon: 0xe5d3, color: 0xff888888),
    (name: 'Salary', icon: 0xe8f9, color: 0xff4f8063),
  ];
  final batch = database.batch();
  for (var index = 0; index < categories.length; index++) {
    final category = categories[index];
    batch.insert('categories', {
      'id': 'default-${index + 1}',
      'name': category.name,
      'icon_code': category.icon,
      'color_value': category.color,
      'is_default': 1,
    });
  }
  await batch.commit(noResult: true);
}
