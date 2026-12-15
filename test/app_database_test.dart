import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yoursavings/data/app_database.dart';
import 'package:yoursavings/data/settings_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test(
    'creates local schema and keeps settings across database reopen',
    () async {
      final tempDirectory = await Directory.systemTemp.createTemp(
        'yoursavings_db_',
      );
      addTearDown(() => tempDirectory.delete(recursive: true));
      final databasePath = path.join(tempDirectory.path, 'test.db');
      final database = AppDatabase.forTesting(
        factory: databaseFactoryFfi,
        path: databasePath,
      );

      final connection = await database.open();
      final tables = await connection.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      expect(
        tables.map((row) => row['name']),
        containsAll([
          'categories',
          'transactions',
          'budgets',
          'finance_accounts',
          'calendar_events',
          'tasks',
          'cycle_entries',
          'journal_entries',
          'app_settings',
          'metal_price_cache',
        ]),
      );
      final categories = await connection.query('categories');
      expect(categories, hasLength(12));
      expect(categories.first['is_default'], 1);
      await SettingsRepository(connection).writeTheme('dark');
      await database.close();

      final reopenedDatabase = AppDatabase.forTesting(
        factory: databaseFactoryFfi,
        path: databasePath,
      );
      final reopened = await reopenedDatabase.open();
      expect(await SettingsRepository(reopened).readTheme(), 'dark');
      expect(await reopened.query('cycle_entries'), isEmpty);
      await reopenedDatabase.close();
    },
  );

  test(
    'migrates event, task, and metal cache tables from schema version 1',
    () async {
      final tempDirectory = await Directory.systemTemp.createTemp(
        'yoursavings_migration_',
      );
      addTearDown(() => tempDirectory.delete(recursive: true));
      final databasePath = path.join(tempDirectory.path, 'legacy.db');
      final legacy = await databaseFactoryFfi.openDatabase(
        databasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (database, _) async {
            await database.execute('''
            CREATE TABLE categories (
              id TEXT PRIMARY KEY, name TEXT NOT NULL UNIQUE,
              icon_code INTEGER NOT NULL, color_value INTEGER NOT NULL,
              is_default INTEGER NOT NULL DEFAULT 0
            )
          ''');
            await database.insert('categories', {
              'id': 'default-1',
              'name': 'Other',
              'icon_code': 0,
              'color_value': 0,
              'is_default': 1,
            });
            await database.execute('''
            CREATE TABLE transactions (
              id TEXT PRIMARY KEY, type TEXT NOT NULL, amount_minor INTEGER NOT NULL,
              category_id TEXT, occurred_at TEXT NOT NULL, note TEXT,
              created_at TEXT NOT NULL, updated_at TEXT NOT NULL
            )
          ''');
            await database.execute('''
            CREATE TABLE calendar_events (
              id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT,
              starts_at TEXT NOT NULL, ends_at TEXT, reminder_minutes INTEGER,
              recurrence_rule TEXT
            )
          ''');
            await database.execute('''
            CREATE TABLE tasks (
              id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT,
              due_at TEXT, priority INTEGER NOT NULL DEFAULT 1,
              completed INTEGER NOT NULL DEFAULT 0
            )
          ''');
            await database.execute('''
            CREATE TABLE metal_price_cache (
              id TEXT PRIMARY KEY, metal TEXT NOT NULL, unit TEXT NOT NULL,
              currency_code TEXT NOT NULL, price_minor INTEGER NOT NULL,
              source TEXT NOT NULL, observed_at TEXT NOT NULL,
              fetched_at TEXT NOT NULL
            )
          ''');
            await database.insert('calendar_events', {
              'id': 'old-event',
              'title': 'Existing event',
              'starts_at': '2026-12-01T09:00:00',
            });
          },
        ),
      );
      await legacy.close();

      final migratedDatabase = AppDatabase.forTesting(
        factory: databaseFactoryFfi,
        path: databasePath,
      );
      final database = await migratedDatabase.open();
      addTearDown(migratedDatabase.close);
      final eventColumns = await database.rawQuery(
        'PRAGMA table_info(calendar_events)',
      );
      final taskColumns = await database.rawQuery('PRAGMA table_info(tasks)');
      final priceColumns = await database.rawQuery(
        'PRAGMA table_info(metal_price_cache)',
      );
      expect(eventColumns.map((row) => row['name']), contains('color_value'));
      expect(taskColumns.map((row) => row['name']), contains('reminder_at'));
      expect(
        priceColumns.map((row) => row['name']),
        containsAll(['previous_price_minor', 'change_minor', 'change_percent']),
      );
      expect(
        (await database.query('calendar_events')).single['title'],
        'Existing event',
      );
    },
  );
}
