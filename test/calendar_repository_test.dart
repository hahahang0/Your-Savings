import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yoursavings/data/app_database.dart';
import 'package:yoursavings/features/calendar/calendar_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory temporaryDirectory;
  late AppDatabase appDatabase;
  late CalendarRepository repository;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'yoursavings_calendar_',
    );
    appDatabase = AppDatabase.forTesting(
      factory: databaseFactoryFfi,
      path: path.join(temporaryDirectory.path, 'test.db'),
    );
    repository = CalendarRepository(await appDatabase.open());
  });

  tearDown(() async {
    await appDatabase.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('recurring events repeat from their start date', () async {
    await repository.saveEvent(
      id: 'weekly-event',
      title: 'Walk',
      description: '',
      startsAt: DateTime(2026, 11, 1, 9),
      recurrence: 'Weekly',
      colorValue: 0xff123456,
    );

    expect(await repository.entriesForDay(DateTime(2026, 10, 25)), isEmpty);
    expect(
      (await repository.entriesForDay(DateTime(2026, 11, 8))).single['title'],
      'Walk',
    );
    expect(await repository.entriesForDay(DateTime(2026, 11, 9)), isEmpty);
  });

  test('tasks are due on their selected date and can be completed', () async {
    final id = await repository.saveTask(
      title: 'Submit form',
      description: 'Online',
      dueAt: DateTime(2026, 12, 4, 16),
      priority: 3,
      completed: false,
    );

    expect(await repository.entriesForDay(DateTime(2026, 12, 3)), isEmpty);
    expect(
      (await repository.entriesForDay(DateTime(2026, 12, 4))).single['id'],
      id,
    );
    await repository.setTaskCompleted(id, true);
    expect(await repository.entriesForDay(DateTime(2026, 12, 4)), isEmpty);
    expect((await repository.tasks()).single['completed'], 1);
  });

  test('saves reminder offsets and event colors', () async {
    await repository.saveEvent(
      id: 'reminded-event',
      title: 'Appointment',
      description: '',
      startsAt: DateTime(2026, 12, 5, 10),
      reminderAt: DateTime(2026, 12, 5, 9, 30),
      recurrence: 'Never',
      colorValue: 0xffabcdef,
    );
    final saved = (await repository.events()).single;
    expect(saved['reminder_minutes'], 30);
    expect(saved['color_value'], 0xffabcdef);
  });
}
