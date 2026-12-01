import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yoursavings/data/app_database.dart';
import 'package:yoursavings/features/period/period_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test(
    'period records can be corrected and removed in the local database',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'yoursavings_period_',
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
      final repository = PeriodRepository(database);

      await repository.save(
        id: 'period-one',
        startedOn: DateTime(2026, 11, 1),
        endedOn: DateTime(2026, 11, 5),
        symptoms: ['Cramps'],
        notes: 'Initial note',
      );
      await repository.save(
        id: 'period-one',
        startedOn: DateTime(2026, 11, 2),
        endedOn: DateTime(2026, 11, 6),
        symptoms: ['Headache'],
        notes: 'Corrected dates',
      );

      final rows = await repository.entries();
      expect(rows, hasLength(1));
      expect(rows.single['started_on'], '2026-11-02');
      expect(rows.single['ended_on'], '2026-11-06');
      expect(rows.single['symptoms_json'], '["Headache"]');
      expect(rows.single['notes'], 'Corrected dates');

      await repository.delete('period-one');
      expect(await repository.entries(), isEmpty);
    },
  );
}
