import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:yoursavings/data/app_database.dart';
import 'package:yoursavings/services/notification_service.dart';
import 'package:yoursavings/app/app_shell.dart';
import 'package:yoursavings/app/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  testWidgets('navigation opens the planned feature sections', (tester) async {
    final database = (await tester.runAsync(_testDatabase))!;
    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(
          database: database,
          notifications: NotificationService(),
          selectedTheme: AppThemeChoice.naturalLight,
          appLockEnabled: false,
          metalPricesEnabled: false,
          budgetNotificationsEnabled: false,
          onThemeChanged: (_) async {},
          onAppLockChanged: (_) async => true,
          onMetalPricesChanged: (_) async {},
          onBudgetNotificationsChanged: (_) async => true,
        ),
      ),
    );
    await _pumpDatabase(tester);
    expect(find.text('Your finances'), findsOneWidget);

    await tester.tap(find.text('Expenses').last);
    await tester.pump(const Duration(milliseconds: 600));
    await _pumpDatabase(tester);
    expect(find.text('A fresh start'), findsOneWidget);

    await tester.tap(find.text('Calendar').last);
    await tester.pump(const Duration(milliseconds: 600));
    await _pumpDatabase(tester);
    expect(find.text('Nothing planned for this day.'), findsOneWidget);

    await tester.tap(find.text('Period').last);
    await tester.pump(const Duration(milliseconds: 600));
    await _pumpDatabase(tester);
    expect(find.text('Cycle care'), findsOneWidget);

    await tester.tap(find.text('Journal'));
    await tester.pump(const Duration(milliseconds: 600));
    await _pumpDatabase(tester);
    expect(find.text('A quiet place to write'), findsOneWidget);
    await tester.runAsync(database.close);
  });

  testWidgets('theme selection calls the settings callback', (tester) async {
    final database = (await tester.runAsync(_testDatabase))!;
    AppThemeChoice? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(
          database: database,
          notifications: NotificationService(),
          selectedTheme: AppThemeChoice.naturalLight,
          appLockEnabled: false,
          metalPricesEnabled: false,
          budgetNotificationsEnabled: false,
          onThemeChanged: (theme) async => selected = theme,
          onAppLockChanged: (_) async => true,
          onMetalPricesChanged: (_) async {},
          onBudgetNotificationsChanged: (_) async => true,
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<AppThemeChoice>));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Feminine').last);
    await tester.pump(const Duration(milliseconds: 600));

    expect(selected, AppThemeChoice.feminine);
    await tester.runAsync(database.close);
  });

  testWidgets('center add button opens the income and expense form', (
    tester,
  ) async {
    final database = (await tester.runAsync(_testDatabase))!;
    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(
          database: database,
          notifications: NotificationService(),
          selectedTheme: AppThemeChoice.naturalLight,
          appLockEnabled: false,
          metalPricesEnabled: false,
          budgetNotificationsEnabled: false,
          onThemeChanged: (_) async {},
          onAppLockChanged: (_) async => true,
          onMetalPricesChanged: (_) async {},
          onBudgetNotificationsChanged: (_) async => true,
        ),
      ),
    );
    await tester.tap(find.byTooltip('Add income or expense'));
    await tester.pump(const Duration(milliseconds: 300));
    await _pumpDatabase(tester);
    await tester.pumpAndSettle();
    expect(find.text('Add transaction'), findsOneWidget);
    expect(find.text('Where is this money?'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    expect(find.text('Salary'), findsWidgets);
    await tester.runAsync(database.close);
  });
}

Future<Database> _testDatabase() async {
  final temporaryDirectory = await Directory.systemTemp.createTemp(
    'yoursavings_widget_',
  );
  final instance = AppDatabase.forTesting(
    factory: databaseFactoryFfi,
    path: path.join(temporaryDirectory.path, 'test.db'),
  );
  final database = await instance.open();
  addTearDown(() async {
    await instance.close();
    await temporaryDirectory.delete(recursive: true);
  });
  return database;
}

Future<void> _pumpDatabase(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 250)),
  );
  await tester.pump();
}
