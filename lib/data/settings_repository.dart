import 'package:sqflite_sqlcipher/sqlite_api.dart'
    show ConflictAlgorithm, Database;

class SettingsRepository {
  const SettingsRepository(this._database);

  final Database _database;

  Future<String?> read(String key) async {
    final rows = await _database.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  }

  Future<void> write(String key, String value) async {
    await _database.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String> readTheme() async => await read('theme') ?? 'naturalLight';

  Future<void> writeTheme(String theme) => write('theme', theme);

  Future<bool> readAppLockEnabled() async =>
      await read('appLockEnabled') == 'true';

  Future<void> writeAppLockEnabled(bool enabled) =>
      write('appLockEnabled', enabled.toString());
}
