import 'package:material_ui/material_ui.dart';
import 'package:local_auth/local_auth.dart';
import 'package:sqflite_sqlcipher/sqlite_api.dart' show Database;

import '../data/settings_repository.dart';
import '../services/notification_service.dart';
import 'app_shell.dart';
import 'app_theme.dart';

class YourSavingsApp extends StatefulWidget {
  const YourSavingsApp({
    required this.database,
    required this.initialTheme,
    required this.initialAppLockEnabled,
    required this.initialMetalPricesEnabled,
    required this.initialBudgetNotificationsEnabled,
    super.key,
  });

  final Database database;
  final AppThemeChoice initialTheme;
  final bool initialAppLockEnabled;
  final bool initialMetalPricesEnabled;
  final bool initialBudgetNotificationsEnabled;

  @override
  State<YourSavingsApp> createState() => _YourSavingsAppState();
}

class _YourSavingsAppState extends State<YourSavingsApp>
    with WidgetsBindingObserver {
  late final SettingsRepository _settings = SettingsRepository(widget.database);
  final LocalAuthentication _localAuthentication = LocalAuthentication();
  final NotificationService _notifications = NotificationService();
  late AppThemeChoice _theme = widget.initialTheme;
  late bool _appLockEnabled = widget.initialAppLockEnabled;
  late bool _metalPricesEnabled = widget.initialMetalPricesEnabled;
  late bool _budgetNotificationsEnabled =
      widget.initialBudgetNotificationsEnabled;
  late bool _locked = widget.initialAppLockEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_appLockEnabled &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden)) {
      setState(() => _locked = true);
    }
  }

  Future<bool> _authenticate() async {
    try {
      final supported = await _localAuthentication.isDeviceSupported();
      if (!supported) return false;
      return await _localAuthentication.authenticate(
        localizedReason: 'Unlock YourSavings',
        persistAcrossBackgrounding: true,
      );
    } on LocalAuthException {
      return false;
    }
  }

  Future<bool> _setAppLock(bool enabled) async {
    if (enabled) {
      if (!await _authenticate()) return false;
    } else if (_appLockEnabled && !await _authenticate()) {
      return false;
    }

    await _settings.writeAppLockEnabled(enabled);
    if (mounted) {
      setState(() {
        _appLockEnabled = enabled;
        if (!enabled) _locked = false;
      });
    }
    return true;
  }

  Future<void> _setTheme(AppThemeChoice theme) async {
    await _settings.writeTheme(theme.name);
    if (mounted) setState(() => _theme = theme);
  }

  Future<void> _setMetalPricesEnabled(bool enabled) async {
    await _settings.write('metalPricesEnabled', enabled.toString());
    if (mounted) setState(() => _metalPricesEnabled = enabled);
  }

  Future<bool> _setBudgetNotificationsEnabled(bool enabled) async {
    if (enabled && !await _notifications.requestPermission()) return false;
    await _settings.write('budgetNotificationsEnabled', enabled.toString());
    if (!enabled) await _notifications.cancel('budget-approach');
    if (mounted) setState(() => _budgetNotificationsEnabled = enabled);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'YourSavings',
      debugShowCheckedModeBanner: false,
      theme: themeFor(
        _theme == AppThemeChoice.dark ? AppThemeChoice.naturalLight : _theme,
      ),
      darkTheme: themeFor(AppThemeChoice.dark),
      themeMode: _theme == AppThemeChoice.dark
          ? ThemeMode.dark
          : ThemeMode.light,
      home: _locked
          ? AppLockScreen(onUnlock: _unlock)
          : AppShell(
              database: widget.database,
              notifications: _notifications,
              selectedTheme: _theme,
              appLockEnabled: _appLockEnabled,
              metalPricesEnabled: _metalPricesEnabled,
              budgetNotificationsEnabled: _budgetNotificationsEnabled,
              onThemeChanged: _setTheme,
              onAppLockChanged: _setAppLock,
              onMetalPricesChanged: _setMetalPricesEnabled,
              onBudgetNotificationsChanged: _setBudgetNotificationsEnabled,
            ),
    );
  }

  Future<void> _unlock() async {
    if (await _authenticate() && mounted) setState(() => _locked = false);
  }
}

class AppLockScreen extends StatelessWidget {
  const AppLockScreen({required this.onUnlock, super.key});

  final Future<void> Function() onUnlock;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 48,
                  color: colors.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  'YourSavings is locked',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Authenticate with your device to view your private data.',
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: onUnlock,
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: const Text('Unlock'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
