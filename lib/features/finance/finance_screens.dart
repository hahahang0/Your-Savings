import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_sqlcipher/sqlite_api.dart' show Database;

import '../../services/notification_service.dart';
import 'finance_repository.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({required this.database, super.key});
  final Database database;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final FinanceRepository _repo = FinanceRepository(widget.database);
  late Future<FinanceSnapshot> _snapshot = _repo.snapshot();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<FinanceSnapshot>(
      future: _snapshot,
      builder: (context, result) {
        if (result.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (result.hasError) {
          return const Center(
            child: Text('Could not load your finance summary.'),
          );
        }
        final data = result.data!;
        return RefreshIndicator(
          onRefresh: () async => setState(() => _snapshot = _repo.snapshot()),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
            children: [
              Text(
                'Your finances',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              _BalanceCard(
                income: data.incomeMinor,
                expenses: data.expenseMinor,
              ),
              const SizedBox(height: 18),
              Text(
                'Spending at a glance',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _MetricCard(
                    label: 'Today',
                    amount: data.todayMinor,
                    icon: Icons.today_rounded,
                  ),
                  _MetricCard(
                    label: 'This week',
                    amount: data.weekMinor,
                    icon: Icons.date_range_rounded,
                  ),
                  _MetricCard(
                    label: 'This month',
                    amount: data.monthMinor,
                    icon: Icons.calendar_month_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _BudgetOverview(
                budgets: data.budgets,
                spent: {
                  'daily': data.todayMinor,
                  'weekly': data.weekMinor,
                  'monthly': data.monthMinor,
                },
              ),
              if (data.accounts.isNotEmpty) ...[
                const SizedBox(height: 18),
                _AccountBalances(accounts: data.accounts),
              ],
              if (data.byCategory.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'This month by category',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                _CategoryChart(values: data.byCategory),
              ],
              const SizedBox(height: 20),
              Text(
                'Income and expenses',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              _IncomeExpenseChart(
                income: data.incomeMinor,
                expenses: data.expenseMinor,
              ),
              const SizedBox(height: 20),
              Text(
                'Recent activity',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              if (data.recent.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Text('Your saved transactions will appear here.'),
                  ),
                )
              else
                ...data.recent.map(
                  (row) => _TransactionTile(row: row, onTap: null),
                ),
            ],
          ),
        );
      },
    );
  }
}

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({
    required this.database,
    required this.notifications,
    required this.budgetNotificationsEnabled,
    required this.onDataChanged,
    super.key,
  });
  final Database database;
  final NotificationService notifications;
  final bool budgetNotificationsEnabled;
  final VoidCallback onDataChanged;

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  late final FinanceRepository _repo = FinanceRepository(widget.database);
  EntryKind? _kind;
  String? _categoryId;
  DateTimeRange? _range;
  late Future<List<Map<String, Object?>>> _rows = _load();

  Future<List<Map<String, Object?>>> _load() => _repo.transactions(
    kind: _kind,
    categoryId: _categoryId,
    start: _range?.start,
    end: _range?.end,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<EntryKind?>(
                  segments: const [
                    ButtonSegment(value: null, label: Text('All')),
                    ButtonSegment(value: EntryKind.expense, label: Text('Out')),
                    ButtonSegment(value: EntryKind.income, label: Text('In')),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (value) => setState(() {
                    _kind = value.first;
                    _rows = _load();
                  }),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Filter by date',
                      onPressed: _selectRange,
                      icon: Icon(
                        _range == null
                            ? Icons.date_range_outlined
                            : Icons.filter_alt_rounded,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Manage accounts',
                      onPressed: _manageAccounts,
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                    ),
                    IconButton(
                      tooltip: 'Manage categories',
                      onPressed: _manageCategories,
                      icon: const Icon(Icons.category_outlined),
                    ),
                    IconButton(
                      tooltip: 'Spending limits',
                      onPressed: _editBudgets,
                      icon: const Icon(Icons.tune_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),
          FutureBuilder<List<Map<String, Object?>>>(
            future: _rows,
            builder: (context, result) {
              if (result.connectionState != ConnectionState.done) {
                return const Expanded(
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (result.hasError) {
                return Expanded(
                  child: Center(
                    child: Text('Could not load transactions: ${result.error}'),
                  ),
                );
              }
              final rows = result.data!;
              if (rows.isEmpty) return const Expanded(child: _EmptyFinance());
              return Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _TransactionTile(
                    row: rows[index],
                    onTap: () => _editTransaction(rows[index]),
                    onDelete: () => _deleteTransaction(rows[index]),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _reload() async {
    setState(() => _rows = _load());
    widget.onDataChanged();
  }

  Future<void> _editTransaction(Map<String, Object?>? row) async {
    final saved = await showFinanceTransactionEditor(
      context,
      widget.database,
      initial: row,
    );
    if (saved == true) {
      await _reload();
      await _checkBudgetWarnings();
    }
  }

  Future<void> _deleteTransaction(Map<String, Object?> row) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete transaction?'),
        content: const Text('This removes the entry from your device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _repo.deleteTransaction(row['id']! as String);
      await widget.notifications.cancel('budget-approach');
      await _reload();
      await _checkBudgetWarnings();
    }
  }

  Future<void> _selectRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _range,
    );
    setState(() {
      _range = picked;
      _rows = _load();
    });
  }

  Future<void> _manageCategories() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CategoryManager(database: widget.database),
    );
    await _reload();
  }

  Future<void> _manageAccounts() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AccountManager(repository: _repo),
    );
    await _reload();
  }

  Future<void> _editBudgets() async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _BudgetEditor(repository: _repo),
    );
    if (changed == true) {
      await _reload();
      await _checkBudgetWarnings();
    }
  }

  Future<void> _checkBudgetWarnings() async {
    if (!widget.budgetNotificationsEnabled) {
      await widget.notifications.cancel('budget-approach');
      return;
    }
    final budgets = await _repo.budgets();
    var hasWarning = false;
    for (final budget in budgets.where((item) => item['enabled'] == 1)) {
      final cadence = budget['cadence']! as String;
      final spent = await _repo.spentForCadence(cadence);
      final limit = (budget['limit_minor'] as num).toInt();
      if (limit > 0 && spent >= limit * .8) hasWarning = true;
    }
    if (hasWarning) {
      await widget.notifications.show(
        key: 'budget-approach',
        title: 'YourSavings budget update',
        body: 'You are nearing or over one of your spending limits.',
      );
    } else {
      await widget.notifications.cancel('budget-approach');
    }
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.income, required this.expenses});
  final int income;
  final int expenses;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Current balance',
            style: TextStyle(color: colors.onPrimaryContainer),
          ),
          const SizedBox(height: 4),
          Text(
            formatNpr(income - expenses),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _BalanceDetail(
                  label: 'Income',
                  amount: income,
                  icon: Icons.south_west_rounded,
                ),
              ),
              Expanded(
                child: _BalanceDetail(
                  label: 'Expenses',
                  amount: expenses,
                  icon: Icons.north_east_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BalanceDetail extends StatelessWidget {
  const _BalanceDetail({
    required this.label,
    required this.amount,
    required this.icon,
  });
  final String label;
  final int amount;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 16),
      const SizedBox(width: 5),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            Text(
              formatNpr(amount),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ],
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.amount,
    required this.icon,
  });
  final String label;
  final int amount;
  final IconData icon;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: (MediaQuery.sizeOf(context).width - 56) / 2,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 10),
            Text(label),
            Text(
              formatNpr(amount),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BudgetOverview extends StatelessWidget {
  const _BudgetOverview({required this.budgets, required this.spent});
  final List<Map<String, Object?>> budgets;
  final Map<String, int> spent;
  @override
  Widget build(BuildContext context) {
    final enabled = budgets.where((row) => row['enabled'] == 1).toList();
    if (enabled.isEmpty) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.savings_outlined),
          title: const Text('Set a spending limit'),
          subtitle: const Text(
            'Choose daily, weekly, or monthly limits when you’re ready.',
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Spending limits', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        ...enabled.map((row) {
          final cadence = row['cadence']! as String;
          final limit = (row['limit_minor'] as num).toInt();
          final current = spent[cadence] ?? 0;
          final ratio = limit == 0 ? 0.0 : (current / limit).clamp(0.0, 1.0);
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${cadence[0].toUpperCase()}${cadence.substring(1)}',
                        ),
                      ),
                      Text('${formatNpr(current)} / ${formatNpr(limit)}'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: ratio),
                  const SizedBox(height: 5),
                  Text(
                    current > limit
                        ? 'Over by ${formatNpr(current - limit)}'
                        : '${formatNpr(limit - current)} remaining',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _AccountBalances extends StatelessWidget {
  const _AccountBalances({required this.accounts});
  final List<Map<String, Object?>> accounts;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Money by account',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          for (final account in accounts)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(_accountIcon(account['kind']! as String)),
              title: Text(account['name']! as String),
              trailing: Text(
                formatNpr((account['balance_minor'] as num).toInt()),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    ),
  );
}

IconData _accountIcon(String kind) => switch (kind) {
  'bank' => Icons.account_balance_outlined,
  'ewallet' => Icons.account_balance_wallet_outlined,
  'cash' => Icons.payments_outlined,
  _ => Icons.savings_outlined,
};

class _CategoryChart extends StatelessWidget {
  const _CategoryChart({required this.values});
  final Map<String, int> values;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final entries = values.entries.take(6).toList();
    final palette = [
      colors.primary,
      colors.tertiary,
      colors.secondary,
      colors.error,
      colors.primaryContainer,
      colors.tertiaryContainer,
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            SizedBox(
              width: 130,
              height: 130,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: 32,
                  sections: [
                    for (var i = 0; i < entries.length; i++)
                      PieChartSectionData(
                        value: entries[i].value.toDouble(),
                        color: palette[i],
                        title: '',
                        radius: 22,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < entries.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: palette[i],
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              entries[i].key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(formatNpr(entries[i].value)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IncomeExpenseChart extends StatelessWidget {
  const _IncomeExpenseChart({required this.income, required this.expenses});
  final int income;
  final int expenses;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final maxY = (income > expenses ? income : expenses).toDouble();
    return Card(
      child: SizedBox(
        height: 160,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 18, 18, 12),
          child: BarChart(
            BarChartData(
              maxY: maxY <= 0 ? 100 : maxY * 1.2,
              barGroups: [
                BarChartGroupData(
                  x: 0,
                  barRods: [
                    BarChartRodData(
                      toY: income.toDouble(),
                      color: colors.primary,
                      width: 34,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ],
                ),
                BarChartGroupData(
                  x: 1,
                  barRods: [
                    BarChartRodData(
                      toY: expenses.toDouble(),
                      color: colors.tertiary,
                      width: 34,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ],
                ),
              ],
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (value, _) => Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(value == 0 ? 'Income' : 'Expenses'),
                    ),
                  ),
                ),
              ),
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
            ),
          ),
        ),
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.row,
    required this.onTap,
    this.onDelete,
  });
  final Map<String, Object?> row;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  @override
  Widget build(BuildContext context) {
    final isIncome = row['type'] == 'income';
    final amount = (row['amount_minor'] as num).toInt();
    final color = row['color_value'] is num
        ? Color((row['color_value'] as num).toInt())
        : Theme.of(context).colorScheme.primary;
    final icon = _categoryIcon((row['icon_code'] as num?)?.toInt());
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: .13),
          child: Icon(icon, color: color),
        ),
        title: Text((row['category_name'] as String?) ?? 'Other'),
        subtitle: Text(
          '${DateTime.parse(row['occurred_at']! as String).toLocal().toString().split(' ').first}${(row['account_name'] as String?) == null ? '' : ' · ${row['account_name']}'}${(row['note'] as String?)?.isNotEmpty == true ? ' · ${row['note']}' : ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${isIncome ? '+' : '−'}${formatNpr(amount)}',
              style: TextStyle(
                color: isIncome ? Colors.green.shade700 : null,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (onDelete != null)
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'delete') onDelete?.call();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

IconData _categoryIcon(int? codePoint) {
  if (codePoint == Icons.home_outlined.codePoint) return Icons.home_outlined;
  if (codePoint == Icons.home.codePoint) return Icons.home;
  if (codePoint == Icons.restaurant_outlined.codePoint) {
    return Icons.restaurant_outlined;
  }
  if (codePoint == Icons.fastfood.codePoint) return Icons.fastfood;
  if (codePoint == Icons.horizontal_distribute.codePoint) {
    return Icons.horizontal_distribute;
  }
  if (codePoint == Icons.shopping_bag_outlined.codePoint) {
    return Icons.shopping_bag_outlined;
  }
  if (codePoint == Icons.directions_car_outlined.codePoint) {
    return Icons.directions_car_outlined;
  }
  if (codePoint == Icons.directions_car.codePoint) return Icons.directions_car;
  if (codePoint == Icons.favorite_outline.codePoint) {
    return Icons.favorite_outline;
  }
  if (codePoint == Icons.school_outlined.codePoint) {
    return Icons.school_outlined;
  }
  if (codePoint == Icons.bolt_outlined.codePoint) return Icons.bolt_outlined;
  if (codePoint == Icons.mode_edit_outline.codePoint) {
    return Icons.mode_edit_outline;
  }
  if (codePoint == Icons.shopping_cart.codePoint) return Icons.shopping_cart;
  if (codePoint == Icons.movie_filter.codePoint) return Icons.movie_filter;
  if (codePoint == Icons.brightness_medium_sharp.codePoint) {
    return Icons.brightness_medium_sharp;
  }
  if (codePoint == Icons.double_arrow.codePoint) return Icons.double_arrow;
  if (codePoint == Icons.comment_sharp.codePoint) return Icons.comment_sharp;
  if (codePoint == Icons.sort_by_alpha.codePoint) return Icons.sort_by_alpha;
  return Icons.category_outlined;
}

class _EmptyFinance extends StatelessWidget {
  const _EmptyFinance();
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 48,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text('A fresh start', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text(
            'Add your first income or expense to see your finances take shape.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class _TransactionEditor extends StatefulWidget {
  const _TransactionEditor({required this.database, required this.initial});
  final Database database;
  final Map<String, Object?>? initial;
  @override
  State<_TransactionEditor> createState() => _TransactionEditorState();
}

class _TransactionEditorState extends State<_TransactionEditor> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.initial == null
        ? ''
        : (((widget.initial!['amount_minor'] as num).toInt()) / 100)
              .toStringAsFixed(2),
  );
  late final _note = TextEditingController(
    text: widget.initial?['note'] as String? ?? '',
  );
  late EntryKind _kind = widget.initial?['type'] == 'income'
      ? EntryKind.income
      : EntryKind.expense;
  String? _category;
  late DateTime _date = widget.initial == null
      ? DateTime.now()
      : DateTime.parse(widget.initial!['occurred_at']! as String);
  late final Future<List<Map<String, Object?>>> _categories = FinanceRepository(
    widget.database,
  ).categories();
  List<Map<String, Object?>> _categoryRows = const [];
  late Future<List<Map<String, Object?>>> _accounts = FinanceRepository(
    widget.database,
  ).accounts();
  String? _accountId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _accountId = widget.initial?['account_id'] as String?;
    _category = widget.initial?['category_id'] as String?;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      12,
      20,
      MediaQuery.viewInsetsOf(context).bottom + 20,
    ),
    child: Form(
      key: _form,
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            widget.initial == null ? 'Add transaction' : 'Edit transaction',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 14),
          SegmentedButton<EntryKind>(
            segments: const [
              ButtonSegment(
                value: EntryKind.expense,
                label: Text('Expense'),
                icon: Icon(Icons.north_east_rounded),
              ),
              ButtonSegment(
                value: EntryKind.income,
                label: Text('Income'),
                icon: Icon(Icons.south_west_rounded),
              ),
            ],
            selected: {_kind},
            onSelectionChanged: (value) => setState(() {
              _kind = value.first;
              _category = _categoryForKind(_kind);
            }),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Amount (NPR)',
              prefixText: 'Rs. ',
            ),
            validator: (value) {
              final amount = double.tryParse(value ?? '');
              return amount == null || amount <= 0
                  ? 'Enter an amount greater than zero'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, Object?>>>(
            future: _categories,
            builder: (context, result) {
              final rows = result.data ?? [];
              _categoryRows = rows;
              if (_category == null && rows.isNotEmpty) {
                _category = _categoryForKind(_kind);
              }
              return DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  for (final row in rows)
                    DropdownMenuItem(
                      value: row['id'] as String,
                      child: Text(row['name']! as String),
                    ),
                ],
                onChanged: (value) => setState(() => _category = value),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FutureBuilder<List<Map<String, Object?>>>(
                  future: _accounts,
                  builder: (context, result) {
                    final accounts = result.data ?? const [];
                    if (_accountId != null &&
                        !accounts.any(
                          (account) => account['id'] == _accountId,
                        )) {
                      _accountId = null;
                    }
                    return DropdownButtonFormField<String?>(
                      initialValue: _accountId,
                      decoration: const InputDecoration(
                        labelText: 'Where is this money?',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Unassigned'),
                        ),
                        for (final account in accounts)
                          DropdownMenuItem<String?>(
                            value: account['id']! as String,
                            child: Text(account['name']! as String),
                          ),
                      ],
                      onChanged: (value) => setState(() => _accountId = value),
                    );
                  },
                ),
              ),
              IconButton(
                tooltip: 'Add bank or wallet',
                onPressed: _addAccount,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(
              'Date · ${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _note,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save transaction'),
          ),
        ],
      ),
    ),
  );

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (selected != null && mounted) {
      setState(
        () => _date = DateTime(selected.year, selected.month, selected.day),
      );
    }
  }

  String? _categoryForKind(EntryKind kind) {
    final preferredName = kind == EntryKind.income ? 'Salary' : null;
    if (preferredName != null) {
      for (final row in _categoryRows) {
        if (row['name'] == preferredName) return row['id'] as String;
      }
    } else {
      for (final row in _categoryRows) {
        if (row['name'] != 'Salary') return row['id'] as String;
      }
    }
    return _categoryRows.isEmpty ? null : _categoryRows.first['id'] as String;
  }

  Future<void> _addAccount() async {
    final id = await showFinanceAccountEditor(context, widget.database);
    if (id == null || !mounted) return;
    setState(() {
      _accountId = id;
      _accounts = FinanceRepository(widget.database).accounts();
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final amount = (double.parse(_amount.text) * 100).round();
    await FinanceRepository(widget.database).saveTransaction(
      id: widget.initial?['id'] as String?,
      kind: _kind,
      amountMinor: amount,
      categoryId: _category,
      occurredAt: _date,
      accountId: _accountId,
      note: _note.text,
    );
    if (mounted) Navigator.pop(context, true);
  }
}

Future<bool?> showFinanceTransactionEditor(
  BuildContext context,
  Database database, {
  Map<String, Object?>? initial,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _TransactionEditor(database: database, initial: initial),
);

Future<String?> showFinanceAccountEditor(
  BuildContext context,
  Database database, {
  Map<String, Object?>? initial,
}) => showDialog<String>(
  context: context,
  builder: (_) => _FinanceAccountEditor(
    repository: FinanceRepository(database),
    initial: initial,
  ),
);

class _AccountManager extends StatefulWidget {
  const _AccountManager({required this.repository});
  final FinanceRepository repository;

  @override
  State<_AccountManager> createState() => _AccountManagerState();
}

class _AccountManagerState extends State<_AccountManager> {
  late Future<List<Map<String, Object?>>> _accounts = widget.repository
      .accounts();

  Future<void> _reload() async {
    setState(() => _accounts = widget.repository.accounts());
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      16,
      12,
      16,
      MediaQuery.viewInsetsOf(context).bottom + 16,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Accounts and wallets',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Add account',
              onPressed: () async {
                final id = await showFinanceAccountEditor(
                  context,
                  widget.repository.database,
                );
                if (id != null && mounted) await _reload();
              },
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        Flexible(
          child: FutureBuilder<List<Map<String, Object?>>>(
            future: _accounts,
            builder: (context, result) {
              if (!result.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (result.data!.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Add your eSewa, Khalti, bank, or cash accounts to track where your money is.',
                  ),
                );
              }
              return ListView(
                shrinkWrap: true,
                children: [
                  for (final account in result.data!)
                    ListTile(
                      leading: Icon(_accountIcon(account['kind']! as String)),
                      title: Text(account['name']! as String),
                      subtitle: Text(
                        _accountKindLabel(account['kind']! as String),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatNpr(
                              (account['balance_minor'] as num).toInt(),
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (action) async {
                              if (action == 'edit') {
                                final id = await showFinanceAccountEditor(
                                  context,
                                  widget.repository.database,
                                  initial: account,
                                );
                                if (id != null && mounted) await _reload();
                              } else if (action == 'delete') {
                                await widget.repository.deleteAccount(
                                  account['id']! as String,
                                );
                                if (mounted) await _reload();
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}

String _accountKindLabel(String kind) => switch (kind) {
  'bank' => 'Bank account',
  'ewallet' => 'Digital wallet',
  'cash' => 'Cash',
  _ => 'Other account',
};

class _FinanceAccountEditor extends StatefulWidget {
  const _FinanceAccountEditor({required this.repository, this.initial});
  final FinanceRepository repository;
  final Map<String, Object?>? initial;

  @override
  State<_FinanceAccountEditor> createState() => _FinanceAccountEditorState();
}

class _FinanceAccountEditorState extends State<_FinanceAccountEditor> {
  final _form = GlobalKey<FormState>();
  late String _kind = widget.initial?['kind'] as String? ?? 'bank';
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?['name'] as String? ?? '',
  );
  late final TextEditingController _balance = TextEditingController(
    text: widget.initial == null
        ? ''
        : ((widget.initial!['opening_balance_minor'] as num).toInt() / 100)
              .toStringAsFixed(2),
  );

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial == null ? 'Add account' : 'Edit account'),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Account type'),
              items: const [
                DropdownMenuItem(value: 'bank', child: Text('Bank')),
                DropdownMenuItem(
                  value: 'ewallet',
                  child: Text('Digital wallet'),
                ),
                DropdownMenuItem(value: 'cash', child: Text('Cash')),
                DropdownMenuItem(value: 'other', child: Text('Other')),
              ],
              onChanged: (value) => setState(() {
                _kind = value ?? 'bank';
                if (widget.initial == null && _kind == 'cash') {
                  _name.text = 'Cash';
                }
                if (widget.initial == null && _kind == 'ewallet') {
                  _name.text = 'eSewa';
                }
                if (widget.initial == null && _kind == 'bank') _name.clear();
              }),
            ),
            if (_kind == 'ewallet')
              DropdownButtonFormField<String>(
                initialValue: ['eSewa', 'Khalti'].contains(_name.text)
                    ? _name.text
                    : 'eSewa',
                decoration: const InputDecoration(labelText: 'Wallet'),
                items: const [
                  DropdownMenuItem(value: 'eSewa', child: Text('eSewa')),
                  DropdownMenuItem(value: 'Khalti', child: Text('Khalti')),
                ],
                onChanged: (value) => _name.text = value ?? 'eSewa',
              )
            else
              TextFormField(
                controller: _name,
                decoration: InputDecoration(
                  labelText: _kind == 'bank' ? 'Bank name' : 'Account name',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter an account name'
                    : null,
              ),
            TextFormField(
              controller: _balance,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Available balance (NPR)',
                prefixText: 'Rs. ',
              ),
              validator: (value) {
                final amount = double.tryParse(value ?? '0');
                return amount == null || amount < 0
                    ? 'Enter a valid balance'
                    : null;
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save account')),
    ],
  );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    try {
      final id = await widget.repository.saveAccount(
        id: widget.initial?['id'] as String?,
        kind: _kind,
        name: _name.text.trim(),
        openingBalanceMinor: ((double.tryParse(_balance.text) ?? 0) * 100)
            .round(),
      );
      if (mounted) Navigator.pop(context, id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('An account with this name already exists.'),
          ),
        );
      }
    }
  }
}

class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor({required this.repository});
  final FinanceRepository repository;
  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  static const _cadences = ['daily', 'weekly', 'monthly'];
  final _amounts = {
    for (final cadence in _cadences) cadence: TextEditingController(),
  };
  final _enabled = {for (final cadence in _cadences) cadence: true};
  bool _loaded = false;
  @override
  void dispose() {
    for (final controller in _amounts.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Spending limits'),
    content: FutureBuilder<List<Map<String, Object?>>>(
      future: widget.repository.budgets(),
      builder: (context, result) {
        if (!_loaded && result.hasData) {
          for (final row in result.data!) {
            final cadence = row['cadence']! as String;
            _amounts[cadence]!.text =
                ((row['limit_minor'] as num).toInt() / 100).toStringAsFixed(2);
            _enabled[cadence] = row['enabled'] == 1;
          }
          _loaded = true;
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final cadence in _cadences)
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _amounts[cadence],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText:
                            '${cadence[0].toUpperCase()}${cadence.substring(1)} limit (Rs.)',
                      ),
                    ),
                  ),
                  Switch(
                    value: _enabled[cadence]!,
                    onChanged: (value) =>
                        setState(() => _enabled[cadence] = value),
                  ),
                ],
              ),
          ],
        );
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
  Future<void> _save() async {
    final values = <String, double?>{};
    for (final cadence in _cadences) {
      final text = _amounts[cadence]!.text.trim();
      final value = text.isEmpty ? null : double.tryParse(text);
      if (text.isNotEmpty && (value == null || value <= 0)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Enter a positive $cadence limit or clear it.'),
          ),
        );
        return;
      }
      values[cadence] = value;
    }
    for (final cadence in _cadences) {
      final value = values[cadence];
      await widget.repository.setBudget(
        cadence: cadence,
        limitMinor: value == null ? 0 : (value * 100).round(),
        enabled: value != null && _enabled[cadence]!,
      );
    }
    if (mounted) Navigator.pop(context, true);
  }
}

class _CategoryManager extends StatefulWidget {
  const _CategoryManager({required this.database});
  final Database database;
  @override
  State<_CategoryManager> createState() => _CategoryManagerState();
}

class _CategoryManagerState extends State<_CategoryManager> {
  late final _repo = FinanceRepository(widget.database);
  late Future<List<Map<String, Object?>>> _rows = _repo.categories();
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      18,
      18,
      18,
      MediaQuery.viewInsetsOf(context).bottom + 20,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Categories',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              onPressed: () => _edit(null),
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        Flexible(
          child: FutureBuilder<List<Map<String, Object?>>>(
            future: _rows,
            builder: (context, result) {
              if (!result.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return ListView(
                shrinkWrap: true,
                children: [
                  for (final row in result.data!)
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Color(
                          (row['color_value'] as num).toInt(),
                        ).withValues(alpha: .14),
                        child: Icon(
                          _categoryIcon((row['icon_code'] as num).toInt()),
                          color: Color((row['color_value'] as num).toInt()),
                        ),
                      ),
                      title: Text(row['name']! as String),
                      subtitle: Text(
                        row['is_default'] == 1 ? 'Default' : 'Custom',
                      ),
                      trailing: row['is_default'] == 1
                          ? null
                          : PopupMenuButton<String>(
                              onSelected: (action) {
                                if (action == 'edit') _edit(row);
                                if (action == 'delete') _delete(row);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
  Future<void> _edit(Map<String, Object?>? row) async {
    final name = TextEditingController(text: row?['name'] as String? ?? '');
    var code =
        (row?['icon_code'] as num?)?.toInt() ??
        Icons.category_outlined.codePoint;
    var color = (row?['color_value'] as num?)?.toInt() ?? 0xff65856a;
    final icons = [
      Icons.home_outlined,
      Icons.restaurant_outlined,
      Icons.shopping_bag_outlined,
      Icons.directions_car_outlined,
      Icons.favorite_outline,
      Icons.school_outlined,
      Icons.bolt_outlined,
      Icons.category_outlined,
    ];
    const colors = [
      0xff65856a,
      0xffd18b4b,
      0xff6686a6,
      0xffb36e81,
      0xff8e76a5,
      0xff75815b,
    ];
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(row == null ? 'New category' : 'Edit category'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                children: [
                  for (final icon in icons)
                    IconButton(
                      onPressed: () => setDialog(() => code = icon.codePoint),
                      icon: Icon(
                        icon,
                        color: code == icon.codePoint
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                    ),
                ],
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final value in colors)
                    InkWell(
                      onTap: () => setDialog(() => color = value),
                      child: Container(
                        width: 25,
                        height: 25,
                        decoration: BoxDecoration(
                          color: Color(value),
                          shape: BoxShape.circle,
                          border: color == value
                              ? Border.all(
                                  width: 3,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                )
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && name.text.trim().isNotEmpty) {
      await _repo.saveCategory(
        id: row?['id'] as String?,
        name: name.text,
        iconCode: code,
        colorValue: color,
      );
      if (mounted) setState(() => _rows = _repo.categories());
    }
    name.dispose();
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete category?'),
        content: const Text(
          'Existing transactions will stay saved and show as Other.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (accepted == true) {
      await _repo.deleteCustomCategory(row['id']! as String);
      setState(() => _rows = _repo.categories());
    }
  }
}
