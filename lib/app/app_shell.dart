import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:sqflite_sqlcipher/sqlite_api.dart' show Database;

import '../features/calendar/calendar_screen.dart';
import '../features/finance/finance_screens.dart';
import '../features/finance/finance_repository.dart';
import '../features/journal/journal_screen.dart';
import '../features/metals/metal_price_screen.dart';
import '../features/period/period_screen.dart';
import '../services/notification_service.dart';
import 'app_theme.dart';

typedef ThemeChange = Future<void> Function(AppThemeChoice theme);
typedef AppLockChange = Future<bool> Function(bool enabled);

class AppShell extends StatefulWidget {
  const AppShell({
    required this.database,
    required this.notifications,
    required this.selectedTheme,
    required this.appLockEnabled,
    required this.metalPricesEnabled,
    required this.budgetNotificationsEnabled,
    required this.onThemeChanged,
    required this.onAppLockChanged,
    required this.onMetalPricesChanged,
    required this.onBudgetNotificationsChanged,
    super.key,
  });

  final Database database;
  final NotificationService notifications;
  final AppThemeChoice selectedTheme;
  final bool appLockEnabled;
  final bool metalPricesEnabled;
  final bool budgetNotificationsEnabled;
  final ThemeChange onThemeChanged;
  final AppLockChange onAppLockChanged;
  final Future<void> Function(bool enabled) onMetalPricesChanged;
  final Future<bool> Function(bool enabled) onBudgetNotificationsChanged;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  int _financeRevision = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('YourSavings'),
        actions: [
          if (widget.metalPricesEnabled)
            IconButton(
              tooltip: 'Gold and silver rates',
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => MetalPriceScreen(database: widget.database),
                ),
              ),
              icon: const Icon(Icons.workspace_premium_outlined),
            ),
          IconButton(
            tooltip: 'Settings',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(child: _screenForIndex()),
      bottomNavigationBar: BottomAppBar(
        padding: EdgeInsets.zero,
        height: 76,
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: _navItem(
                        0,
                        Icons.space_dashboard_outlined,
                        'Home',
                      ),
                    ),
                    Expanded(
                      child: _navItem(
                        1,
                        Icons.receipt_long_outlined,
                        'Expenses',
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 66,
                child: Center(
                  child: FloatingActionButton(
                    heroTag: 'add-finance-entry',
                    tooltip: 'Add income or expense',
                    onPressed: _addFinanceEntry,
                    child: const Icon(Icons.add_rounded, size: 30),
                  ),
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: _navItem(
                        2,
                        Icons.calendar_month_outlined,
                        'Calendar',
                      ),
                    ),
                    Expanded(
                      child: _navItem(3, Icons.water_drop_outlined, 'Period'),
                    ),
                    Expanded(
                      child: _navItem(4, Icons.menu_book_outlined, 'Journal'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(int index, IconData icon, String label) {
    final selected = _selectedIndex == index;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: () => setState(() => _selectedIndex = index),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 21,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 9,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addFinanceEntry() async {
    setState(() => _selectedIndex = 1);
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    final saved = await showFinanceTransactionEditor(context, widget.database);
    if (saved == true && mounted) {
      setState(() => _financeRevision++);
      await _checkBudgetNotification();
    }
  }

  Future<void> _checkBudgetNotification() async {
    if (!widget.budgetNotificationsEnabled) return;
    final repository = FinanceRepository(widget.database);
    var warning = false;
    for (final budget in await repository.budgets()) {
      if (budget['enabled'] != 1) continue;
      final cadence = budget['cadence']! as String;
      final limit = (budget['limit_minor'] as num).toInt();
      if (limit > 0 &&
          await repository.spentForCadence(cadence) >= limit * .8) {
        warning = true;
        break;
      }
    }
    if (warning) {
      await widget.notifications.show(
        key: 'budget-approach',
        title: 'YourSavings budget update',
        body: 'You are nearing or over one of your spending limits.',
      );
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          selectedTheme: widget.selectedTheme,
          appLockEnabled: widget.appLockEnabled,
          metalPricesEnabled: widget.metalPricesEnabled,
          budgetNotificationsEnabled: widget.budgetNotificationsEnabled,
          onThemeChanged: widget.onThemeChanged,
          onAppLockChanged: widget.onAppLockChanged,
          onMetalPricesChanged: widget.onMetalPricesChanged,
          onBudgetNotificationsChanged: widget.onBudgetNotificationsChanged,
        ),
      ),
    );
  }

  Widget _screenForIndex() => switch (_selectedIndex) {
    0 => DashboardScreen(
      key: ValueKey('dashboard-$_financeRevision'),
      database: widget.database,
    ),
    1 => FinanceScreen(
      key: ValueKey('finance-$_financeRevision'),
      database: widget.database,
      notifications: widget.notifications,
      budgetNotificationsEnabled: widget.budgetNotificationsEnabled,
      onDataChanged: () {},
    ),
    2 => CalendarScreen(
      database: widget.database,
      notifications: widget.notifications,
    ),
    3 => PeriodScreen(
      database: widget.database,
      notifications: widget.notifications,
    ),
    _ => JournalScreen(database: widget.database),
  };
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    required this.selectedTheme,
    required this.appLockEnabled,
    required this.metalPricesEnabled,
    required this.budgetNotificationsEnabled,
    required this.onThemeChanged,
    required this.onAppLockChanged,
    required this.onMetalPricesChanged,
    required this.onBudgetNotificationsChanged,
    super.key,
  });

  final AppThemeChoice selectedTheme;
  final bool appLockEnabled;
  final bool metalPricesEnabled;
  final bool budgetNotificationsEnabled;
  final ThemeChange onThemeChanged;
  final AppLockChange onAppLockChanged;
  final Future<void> Function(bool enabled) onMetalPricesChanged;
  final Future<bool> Function(bool enabled) onBudgetNotificationsChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AppThemeChoice _theme = widget.selectedTheme;
  late bool _lockEnabled = widget.appLockEnabled;
  late bool _metalPricesEnabled = widget.metalPricesEnabled;
  late bool _budgetNotificationsEnabled = widget.budgetNotificationsEnabled;
  bool _savingLock = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<AppThemeChoice>(
                  value: _theme,
                  isExpanded: true,
                  items: AppThemeChoice.values
                      .map(
                        (theme) => DropdownMenuItem(
                          value: theme,
                          child: Text(theme.label),
                        ),
                      )
                      .toList(),
                  onChanged: (theme) {
                    if (theme == null) return;
                    setState(() => _theme = theme);
                    unawaited(widget.onThemeChanged(theme));
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.notifications_outlined),
              title: const Text('Budget reminders'),
              subtitle: const Text(
                'Show a private local notification when spending nears a budget limit.',
              ),
              value: _budgetNotificationsEnabled,
              onChanged: _changeBudgetNotifications,
            ),
          ),
          const SizedBox(height: 24),
          Text('Privacy', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.enhanced_encryption_outlined),
                  title: Text('Encrypted on-device storage'),
                  subtitle: Text(
                    'Personal records use an encrypted database. Its key stays in secure device storage.',
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                SwitchListTile(
                  secondary: const Icon(Icons.fingerprint_rounded),
                  title: const Text('App lock'),
                  subtitle: const Text(
                    'Ask for device authentication when reopening the app.',
                  ),
                  value: _lockEnabled,
                  onChanged: _savingLock ? null : _changeLock,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Optional prices',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.workspace_premium_outlined),
              title: const Text('Gold and silver prices'),
              subtitle: const Text(
                'Manual refresh only. Published Nepal rates are cached on this device.',
              ),
              value: _metalPricesEnabled,
              onChanged: (enabled) async {
                setState(() => _metalPricesEnabled = enabled);
                await widget.onMetalPricesChanged(enabled);
              },
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'YourSavings stores cycle and journal content only in the encrypted database on this device. Removing the app or losing the device can remove your records; local export and restore are planned for a later phase.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _changeLock(bool enabled) async {
    setState(() => _savingLock = true);
    final updated = await widget.onAppLockChanged(enabled);
    if (!mounted) return;
    setState(() {
      _savingLock = false;
      if (updated) _lockEnabled = enabled;
    });
    if (!updated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Device authentication was not completed. The lock setting was not changed.',
          ),
        ),
      );
    }
  }

  Future<void> _changeBudgetNotifications(bool enabled) async {
    final updated = await widget.onBudgetNotificationsChanged(enabled);
    if (!mounted) return;
    setState(() => _budgetNotificationsEnabled = updated && enabled);
    if (!updated && enabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Notification permission was not granted.'),
        ),
      );
    }
  }
}
