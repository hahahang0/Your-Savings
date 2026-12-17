import 'package:material_ui/material_ui.dart';

import 'app/app_theme.dart';
import 'app/your_savings_app.dart';
import 'data/app_database.dart';
import 'data/settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const YourSavingsBootstrap());
}

class YourSavingsBootstrap extends StatefulWidget {
  const YourSavingsBootstrap({super.key});

  @override
  State<YourSavingsBootstrap> createState() => _YourSavingsBootstrapState();
}

class _YourSavingsBootstrapState extends State<YourSavingsBootstrap> {
  YourSavingsApp? _app;
  Object? _startupError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    setState(() {
      _loading = true;
      _startupError = null;
    });

    final database = AppDatabase();
    try {
      final connection = await database.open();
      final settings = SettingsRepository(connection);
      final storedTheme = await settings.readTheme();
      final appLockEnabled = await settings.readAppLockEnabled();
      final metalPricesEnabled =
          await settings.read('metalPricesEnabled') == 'true';
      final budgetNotificationsEnabled =
          await settings.read('budgetNotificationsEnabled') == 'true';

      if (!mounted) {
        await database.close();
        return;
      }
      setState(() {
        _app = YourSavingsApp(
          database: connection,
          initialTheme: AppThemeChoiceLabel.fromStorage(storedTheme),
          initialAppLockEnabled: appLockEnabled,
          initialMetalPricesEnabled: metalPricesEnabled,
          initialBudgetNotificationsEnabled: budgetNotificationsEnabled,
        );
        _loading = false;
      });
    } catch (error) {
      try {
        await database.close();
      } catch (_) {
        // Keep the initialization error visible so the user can retry.
      }
      if (mounted) {
        setState(() {
          _startupError = error;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_app case final app?) return app;

    return MaterialApp(
      title: 'YourSavings',
      debugShowCheckedModeBanner: false,
      theme: themeFor(AppThemeChoice.naturalLight),
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: _loading
                  ? const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 18),
                        Text('Opening your private data…'),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline_rounded, size: 42),
                        const SizedBox(height: 14),
                        Text(
                          'YourSavings could not open its local data.',
                          style: Theme.of(context).textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Please retry. If this continues, share this error: $_startupError',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: _initialize,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
