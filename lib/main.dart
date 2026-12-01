import 'package:material_ui/material_ui.dart';

import 'app/app_theme.dart';
import 'app/your_savings_app.dart';
import 'data/app_database.dart';
import 'data/settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final database = AppDatabase();
  final connection = await database.open();
  final settings = SettingsRepository(connection);
  final storedTheme = await settings.readTheme();
  final appLockEnabled = await settings.readAppLockEnabled();
  final metalPricesEnabled =
      await settings.read('metalPricesEnabled') == 'true';
  final budgetNotificationsEnabled =
      await settings.read('budgetNotificationsEnabled') == 'true';

  runApp(
    YourSavingsApp(
      database: connection,
      initialTheme: AppThemeChoiceLabel.fromStorage(storedTheme),
      initialAppLockEnabled: appLockEnabled,
      initialMetalPricesEnabled: metalPricesEnabled,
      initialBudgetNotificationsEnabled: budgetNotificationsEnabled,
    ),
  );
}
