import 'dart:convert';
import 'dart:math';

import 'package:sqflite_sqlcipher/sqlite_api.dart'
    show ConflictAlgorithm, Database;

class PeriodRepository {
  const PeriodRepository(this.database);
  final Database database;

  Future<List<Map<String, Object?>>> entries() =>
      database.query('cycle_entries', orderBy: 'started_on DESC');

  Future<void> save({
    String? id,
    required DateTime startedOn,
    DateTime? endedOn,
    required List<String> symptoms,
    required String notes,
  }) => database.insert('cycle_entries', {
    'id': id ?? _id(),
    'started_on': _date(startedOn),
    'ended_on': endedOn == null ? null : _date(endedOn),
    'symptoms_json': jsonEncode(symptoms),
    'notes': notes.trim().isEmpty ? null : notes.trim(),
    'created_at': DateTime.now().toIso8601String(),
    'updated_at': DateTime.now().toIso8601String(),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> delete(String id) =>
      database.delete('cycle_entries', where: 'id = ?', whereArgs: [id]);
}

String _date(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String _id() => List<int>.generate(
  16,
  (_) => Random.secure().nextInt(256),
).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
