import 'dart:convert';

// table_calendar uses Flutter's Material widgets; the starter project uses
// material_ui and does not provide that package's Material ancestor.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material;
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_sqlcipher/sqlite_api.dart' show Database;
import 'package:table_calendar/table_calendar.dart';

import '../../data/settings_repository.dart';
import '../../services/notification_service.dart';
import 'cycle_calculator.dart';
import 'period_repository.dart';

class PeriodScreen extends StatefulWidget {
  const PeriodScreen({
    required this.database,
    required this.notifications,
    super.key,
  });
  final Database database;
  final NotificationService notifications;
  @override
  State<PeriodScreen> createState() => _PeriodScreenState();
}

class _PeriodScreenState extends State<PeriodScreen> {
  late final _repo = PeriodRepository(widget.database);
  late final _settings = SettingsRepository(widget.database);
  DateTime _focused = DateTime.now();
  List<Map<String, Object?>> _entries = [];
  Map<String, bool> _reminders = {
    'periodReminderExpected': false,
    'periodReminderStart': false,
    'periodReminderOvulation': false,
    'periodReminderFertile': false,
  };
  CycleEstimate _estimate = estimateCycle([]);
  bool _loading = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final entries = await _repo.entries();
    final map = <String, bool>{};
    for (final key in _reminders.keys) {
      map[key] = await _settings.read(key) == 'true';
    }
    DateTime? lastEnd;
    if (entries.isNotEmpty && entries.first['ended_on'] != null) {
      lastEnd = DateTime.parse(entries.first['ended_on']! as String);
    }
    final estimate = estimateCycle(
      entries
          .map((row) => DateTime.parse(row['started_on']! as String))
          .toList(),
      latestPeriodEnd: lastEnd,
    );
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _reminders = map;
      _estimate = estimate;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => _loading
      ? const Center(child: CircularProgressIndicator())
      : ListView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
          children: [
            Text(
              'Cycle care',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Your cycle history is private and stored on this device.',
            ),
            const SizedBox(height: 14),
            _predictionCard(context),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Cycle calendar',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Record period',
                  onPressed: () => _edit(null),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            SizedBox(
              height: 350,
              child: flutter_material.Material(
                color: Colors.transparent,
                child: TableCalendar<Map<String, Object?>>(
                  firstDay: DateTime.utc(2010),
                  lastDay: DateTime.utc(2040),
                  focusedDay: _focused,
                  shouldFillViewport: true,
                  availableCalendarFormats: const {
                    CalendarFormat.month: 'Month',
                  },
                  headerStyle: const HeaderStyle(
                    formatButtonVisible: false,
                    titleCentered: false,
                  ),
                  eventLoader: (day) => _markers(day),
                  onPageChanged: (day) => _focused = day,
                  calendarStyle: CalendarStyle(
                    markerDecoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.tertiary,
                      shape: BoxShape.circle,
                    ),
                    todayDecoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary
                          .withValues(alpha: .35),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
            if (_estimate.phaseLabel != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Current phase: ${_estimate.phaseLabel}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            const SizedBox(height: 16),
            Text(
              'Reminder preferences',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Card(
              child: Column(
                children: [
                  _reminderSwitch(
                    'periodReminderExpected',
                    'Expected period',
                    'A private reminder the day before the estimated date.',
                  ),
                  _reminderSwitch(
                    'periodReminderStart',
                    'Possible period start',
                    'A private reminder on the estimated start date.',
                  ),
                  _reminderSwitch(
                    'periodReminderOvulation',
                    'Estimated ovulation',
                    'An estimate only; not a fertility determination.',
                  ),
                  _reminderSwitch(
                    'periodReminderFertile',
                    'Estimated fertile window',
                    'A private reminder at the start of the estimated window.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Cycle estimates are based only on the dates you record. Cycles and ovulation can vary, especially when periods are irregular. These estimates are not medically guaranteed and do not diagnose conditions or determine fertility. YourSavings is not a substitute for professional medical advice.',
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Recorded periods',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (_entries.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.water_drop_outlined),
                  title: Text('No periods recorded yet'),
                  subtitle: Text(
                    'Add a start date whenever you want. Predictions wait for enough history.',
                  ),
                ),
              ),
            for (final row in _entries) _periodTile(row),
          ],
        );

  Widget _predictionCard(BuildContext context) {
    final estimate = _estimate;
    final colors = Theme.of(context).colorScheme;
    if (!estimate.hasPrediction) {
      return Card(
        color: colors.secondaryContainer,
        child: const Padding(
          padding: EdgeInsets.all(18),
          child: Text(
            'Add at least three period start dates, including two usable cycle intervals, before this app estimates a next date.',
          ),
        ),
      );
    }
    final next = estimate.nextPeriodStart!;
    final range = estimate.isIrregular
        ? '${_date(estimate.earliestPeriodStart!)} – ${_date(estimate.latestPeriodStart!)}'
        : _date(next);
    return Card(
      color: colors.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              estimate.isIrregular
                  ? 'Next period · broad estimate'
                  : 'Next expected period · estimate',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 3),
            Text(
              range,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text('Typical recorded interval: ${estimate.medianCycleDays} days'),
            if (estimate.hasOvulationEstimate)
              Text(
                'Ovulation estimate: ${_date(estimate.ovulationDate!)} · fertile window ${_date(estimate.fertileStart!)}–${_date(estimate.fertileEnd!)}',
              ),
            if (estimate.isIrregular)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Your recorded cycles vary. Ovulation and fertile-window estimates are withheld to avoid misleading precision.',
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Map<String, Object?>> _markers(DateTime day) {
    final markers = <Map<String, Object?>>[];
    for (final row in _entries) {
      if (isSameDay(DateTime.parse(row['started_on']! as String), day)) {
        markers.add({'type': 'recorded'});
      }
    }
    if (_estimate.nextPeriodStart != null &&
        isSameDay(_estimate.nextPeriodStart!, day)) {
      markers.add({'type': 'predicted'});
    }
    if (_estimate.ovulationDate != null &&
        isSameDay(_estimate.ovulationDate!, day)) {
      markers.add({'type': 'ovulation'});
    }
    return markers;
  }

  Widget _periodTile(Map<String, Object?> row) {
    final start = DateTime.parse(row['started_on']! as String);
    final end = row['ended_on'] as String?;
    final symptoms = (jsonDecode(
      row['symptoms_json'] as String? ?? '[]',
    ) as List).cast<String>();
    final durationDays = end == null
        ? null
        : DateTime.parse(end).difference(start).inDays + 1;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.water_drop_outlined),
        title: Text(
          '${_date(start)}${end == null ? '' : ' — ${_date(DateTime.parse(end))}'}',
        ),
        subtitle: Text(
          [
            if (durationDays != null) '$durationDays days',
            if (symptoms.isNotEmpty) symptoms.join(' · '),
            if ((row['notes'] as String?)?.isNotEmpty == true)
              row['notes']! as String,
          ].join('\n'),
        ),
        isThreeLine:
            symptoms.isNotEmpty &&
            (row['notes'] as String?)?.isNotEmpty == true,
        onTap: () => _edit(row),
        trailing: PopupMenuButton<String>(
          onSelected: (value) async {
            if (value == 'delete') {
              await _repo.delete(row['id']! as String);
              await _load();
              await _syncReminders();
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ),
    );
  }

  Widget _reminderSwitch(String key, String title, String subtitle) =>
      SwitchListTile(
        title: Text(title),
        subtitle: Text(subtitle),
        value: _reminders[key] ?? false,
        onChanged: (value) => _toggleReminder(key, value),
      );
  Future<void> _toggleReminder(String key, bool value) async {
    if (value && !await widget.notifications.requestPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Notification permission was not granted.'),
          ),
        );
      }
      return;
    }
    await _settings.write(key, value.toString());
    setState(() => _reminders[key] = value);
    await _syncReminders();
  }

  Future<void> _syncReminders() async {
    final estimate = _estimate;
    final next = estimate.nextPeriodStart;
    final targets = <String, DateTime?>{
      'periodReminderExpected': next?.subtract(const Duration(days: 1)),
      'periodReminderStart': next,
      'periodReminderOvulation': estimate.ovulationDate,
      'periodReminderFertile': estimate.fertileStart,
    };
    for (final entry in targets.entries) {
      final key = entry.key.replaceFirst('periodReminder', 'period-');
      final date = entry.value;
      if (_reminders[entry.key] != true || date == null) {
        await widget.notifications.cancel(key);
        continue;
      }
      final at = DateTime(date.year, date.month, date.day, 9);
      await widget.notifications.schedule(
        key: key,
        title: 'YourSavings private reminder',
        body: 'You have a personal reminder to review in the app.',
        at: at,
      );
    }
  }

  Future<void> _edit(Map<String, Object?>? row) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PeriodEditor(database: widget.database, initial: row),
    );
    if (result == true) {
      await _load();
      await _syncReminders();
    }
  }
}

class _PeriodEditor extends StatefulWidget {
  const _PeriodEditor({required this.database, required this.initial});
  final Database database;
  final Map<String, Object?>? initial;
  @override
  State<_PeriodEditor> createState() => _PeriodEditorState();
}

class _PeriodEditorState extends State<_PeriodEditor> {
  static const symptoms = [
    'Cramps',
    'Headache',
    'Fatigue',
    'Bloating',
    'Tenderness',
    'Mood changes',
  ];
  late DateTime _start = widget.initial == null
      ? DateTime.now()
      : DateTime.parse(widget.initial!['started_on']! as String);
  DateTime? _end;
  late final _notes = TextEditingController(
    text: widget.initial?['notes'] as String? ?? '',
  );
  late final _selected = <String>{
    ...(jsonDecode(widget.initial?['symptoms_json'] as String? ?? '[]') as List)
        .cast<String>(),
  };
  bool _saving = false;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      16,
      20,
      MediaQuery.viewInsetsOf(context).bottom + 20,
    ),
    child: ListView(
      shrinkWrap: true,
      children: [
        Text(
          widget.initial == null ? 'Record period' : 'Edit period',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _pick(false),
          icon: const Icon(Icons.calendar_today),
          label: Text('First day · ${_date(_start)}'),
        ),
        OutlinedButton.icon(
          onPressed: () => _pick(true),
          icon: const Icon(Icons.event_available_outlined),
          label: Text(
            _end == null ? 'Last day (optional)' : 'Last day · ${_date(_end!)}',
          ),
        ),
        if (_end != null)
          TextButton(
            onPressed: () => setState(() => _end = null),
            child: const Text('Clear last day'),
          ),
        const SizedBox(height: 10),
        const Text('Symptoms (optional)'),
        Wrap(
          spacing: 6,
          children: [
            for (final item in symptoms)
              FilterChip(
                label: Text(item),
                selected: _selected.contains(item),
                onSelected: (value) => setState(() {
                  if (value) {
                    _selected.add(item);
                  } else {
                    _selected.remove(item);
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _notes,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Notes (optional)'),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save period'),
        ),
      ],
    ),
  );
  Future<void> _pick(bool end) async {
    final initial = end ? (_end ?? _start) : _start;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => end ? _end = picked : _start = picked);
  }

  Future<void> _save() async {
    if (_end != null && _end!.isBefore(_start)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The last day must be on or after the first day.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    await PeriodRepository(widget.database).save(
      id: widget.initial?['id'] as String?,
      startedOn: _start,
      endedOn: _end,
      symptoms: _selected.toList(),
      notes: _notes.text,
    );
    if (mounted) Navigator.pop(context, true);
  }
}

String _date(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
