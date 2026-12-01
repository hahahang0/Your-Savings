import 'dart:convert';
import 'dart:math';

import 'package:sqflite_sqlcipher/sqlite_api.dart'
    show ConflictAlgorithm, Database;

class JournalRepository {
  const JournalRepository(this.database);
  final Database database;

  Future<List<Map<String, Object?>>> search({
    String query = '',
    String? mood,
    String? tag,
    DateTime? date,
  }) async {
    final filters = <String>[];
    final args = <Object?>[];
    if (query.trim().isNotEmpty) {
      filters.add('(title LIKE ? OR body LIKE ?)');
      args.addAll(['%${query.trim()}%', '%${query.trim()}%']);
    }
    if (mood != null) {
      filters.add('mood = ?');
      args.add(mood);
    }
    if (tag != null) {
      filters.add('tags_json LIKE ?');
      args.add('%"$tag"%');
    }
    if (date != null) {
      final start = DateTime(date.year, date.month, date.day);
      final end = start.add(const Duration(days: 1));
      filters.add('created_at >= ? AND created_at < ?');
      args.addAll([start.toIso8601String(), end.toIso8601String()]);
    }
    return database.query(
      'journal_entries',
      where: filters.isEmpty ? null : filters.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'created_at DESC',
    );
  }

  Future<void> save({
    String? id,
    required String title,
    required String body,
    required DateTime date,
    required String? mood,
    required List<String> tags,
  }) async {
    final now = DateTime.now().toIso8601String();
    await database.insert('journal_entries', {
      'id': id ?? _id(),
      'title': title.trim(),
      'body': body.trim(),
      'created_at': date.toIso8601String(),
      'updated_at': now,
      'mood': mood,
      'tags_json': jsonEncode(tags),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> delete(String id) =>
      database.delete('journal_entries', where: 'id = ?', whereArgs: [id]);
}

String _id() => List<int>.generate(
  16,
  (_) => Random.secure().nextInt(256),
).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
