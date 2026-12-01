import 'dart:math';

import 'package:sqflite_sqlcipher/sqlite_api.dart'
    show ConflictAlgorithm, Database;

class CalendarRepository {
  const CalendarRepository(this.database);
  final Database database;

  Future<List<Map<String, Object?>>> events() =>
      database.query('calendar_events', orderBy: 'starts_at');

  Future<List<Map<String, Object?>>> tasks({bool includeCompleted = true}) =>
      database.query(
        'tasks',
        where: includeCompleted ? null : 'completed = 0',
        orderBy: 'completed, due_at, priority DESC',
      );

  Future<String> saveEvent({
    String? id,
    required String title,
    required String description,
    required DateTime startsAt,
    DateTime? endsAt,
    DateTime? reminderAt,
    required String recurrence,
    required int colorValue,
  }) async {
    final eventId = id ?? _id();
    await database.insert('calendar_events', {
      'id': eventId,
      'title': title.trim(),
      'description': description.trim().isEmpty ? null : description.trim(),
      'starts_at': startsAt.toIso8601String(),
      'ends_at': endsAt?.toIso8601String(),
      'reminder_minutes': reminderAt == null
          ? null
          : startsAt.difference(reminderAt).inMinutes,
      'recurrence_rule': recurrence == 'Never' ? null : recurrence,
      'color_value': colorValue,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return eventId;
  }

  Future<void> deleteEvent(String id) =>
      database.delete('calendar_events', where: 'id = ?', whereArgs: [id]);

  Future<String> saveTask({
    String? id,
    required String title,
    required String description,
    DateTime? dueAt,
    DateTime? reminderAt,
    required int priority,
    required bool completed,
  }) async {
    final taskId = id ?? _id();
    await database.insert('tasks', {
      'id': taskId,
      'title': title.trim(),
      'description': description.trim().isEmpty ? null : description.trim(),
      'due_at': dueAt?.toIso8601String(),
      'reminder_at': reminderAt?.toIso8601String(),
      'priority': priority,
      'completed': completed ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return taskId;
  }

  Future<void> setTaskCompleted(String id, bool completed) => database.update(
    'tasks',
    {'completed': completed ? 1 : 0},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> deleteTask(String id) =>
      database.delete('tasks', where: 'id = ?', whereArgs: [id]);

  Future<List<Map<String, Object?>>> entriesForDay(DateTime day) async {
    final allEvents = await events();
    final allTasks = await tasks(includeCompleted: false);
    return [
      ...allEvents
          .where((event) => _eventOccursOn(event, day))
          .map((event) => {...event, 'entry_kind': 'event'}),
      ...allTasks
          .where((task) {
            final dueAt = task['due_at'] as String?;
            return dueAt != null && _sameDate(DateTime.parse(dueAt), day);
          })
          .map((task) => {...task, 'entry_kind': 'task'}),
    ];
  }
}

bool _eventOccursOn(Map<String, Object?> event, DateTime day) {
  final startsAt = DateTime.parse(event['starts_at']! as String);
  final recurrence = event['recurrence_rule'] as String?;
  if (recurrence == null) return _sameDate(startsAt, day);
  if (_dateOnly(day).isBefore(_dateOnly(startsAt))) return false;
  return switch (recurrence) {
    'Daily' => true,
    'Weekly' => startsAt.weekday == day.weekday,
    'Monthly' => startsAt.day == day.day,
    _ => false,
  };
}

bool _sameDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

String _id() => List<int>.generate(
  16,
  (_) => Random.secure().nextInt(256),
).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
