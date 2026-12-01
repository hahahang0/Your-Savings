import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yoursavings/data/app_database.dart';
import 'package:yoursavings/features/journal/journal_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test(
    'stores, edits, searches, filters, and deletes journal entries locally',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'yoursavings_journal_',
      );
      final appDatabase = AppDatabase.forTesting(
        factory: databaseFactoryFfi,
        path: path.join(temporaryDirectory.path, 'test.db'),
      );
      addTearDown(() async {
        await appDatabase.close();
        await temporaryDirectory.delete(recursive: true);
      });
      final database = await appDatabase.open();
      final repository = JournalRepository(database);

      await repository.save(
        id: 'entry-one',
        title: 'A quiet morning',
        body: 'Coffee and a walk.',
        date: DateTime(2026, 11, 30, 8),
        mood: 'Calm',
        tags: ['wellbeing', 'morning'],
      );
      await repository.save(
        id: 'entry-two',
        title: 'A busy afternoon',
        body: 'Meetings and errands.',
        date: DateTime(2026, 12, 1, 15),
        mood: 'Okay',
        tags: ['work'],
      );

      final matches = await repository.search(
        query: 'quiet',
        mood: 'Calm',
        tag: 'wellbeing',
        date: DateTime(2026, 11, 30),
      );
      expect(matches, hasLength(1));
      expect(matches.single['title'], 'A quiet morning');

      await repository.save(
        id: 'entry-one',
        title: 'Edited entry',
        body: 'Updated on a different date.',
        date: DateTime(2026, 12, 2, 10),
        mood: 'Happy',
        tags: ['personal'],
      );
      expect(await repository.search(date: DateTime(2026, 11, 30)), isEmpty);
      final edited = await repository.search(
        mood: 'Happy',
        tag: 'personal',
        date: DateTime(2026, 12, 2),
      );
      expect(edited.single['title'], 'Edited entry');

      await repository.delete('entry-one');
      expect(await repository.search(), hasLength(1));
    },
  );
}
