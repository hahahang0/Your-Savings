// table_calendar uses Flutter's Material widgets; the starter project uses
// material_ui and does not provide that package's Material ancestor.
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material;
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_sqlcipher/sqlite_api.dart' show Database;
import 'package:table_calendar/table_calendar.dart';

import '../../services/notification_service.dart';
import '../period/cycle_calculator.dart';
import '../period/period_repository.dart';
import 'calendar_repository.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    required this.database,
    required this.notifications,
    super.key,
  });
  final Database database;
  final NotificationService notifications;
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late final _repo = CalendarRepository(widget.database);
  late final _periods = PeriodRepository(widget.database);
  DateTime _focused = DateTime.now();
  DateTime _selected = DateTime.now();
  CalendarFormat _format = CalendarFormat.month;
  List<Map<String, Object?>> _events = [];
  List<Map<String, Object?>> _tasks = [];
  List<Map<String, Object?>> _periodRows = [];
  List<Map<String, Object?>> _dayEntries = [];
  CycleEstimate? _estimate;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final events = await _repo.events();
    final tasks = await _repo.tasks();
    final periods = await _periods.entries();
    final estimate = estimateCycle(
      periods
          .map((row) => DateTime.parse(row['started_on']! as String))
          .toList(),
    );
    final day = await _repo.entriesForDay(_selected);
    if (!mounted) return;
    setState(() {
      _events = events;
      _tasks = tasks;
      _periodRows = periods;
      _estimate = estimate;
      _dayEntries = [
        ...day,
        ..._cycleEntriesForDay(_selected, periods: periods, estimate: estimate),
      ];
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: _format == CalendarFormat.month ? 375 : 230,
          child: flutter_material.Material(
            color: Colors.transparent,
            child: TableCalendar<Map<String, Object?>>(
              firstDay: DateTime.utc(2010),
              lastDay: DateTime.utc(2040),
              focusedDay: _focused,
              calendarFormat: _format,
              shouldFillViewport: true,
              selectedDayPredicate: (day) => isSameDay(_selected, day),
              eventLoader: _markers,
              calendarBuilders: CalendarBuilders<Map<String, Object?>>(
                markerBuilder: (context, day, entries) {
                  final colors = Theme.of(context).colorScheme;
                  final kinds = entries
                      .map((entry) => entry['entry_kind'] as String?)
                      .whereType<String>()
                      .toSet();
                  if (kinds.isEmpty) return const SizedBox.shrink();
                  final markers = kinds.map(
                    (kind) => switch (kind) {
                      'event' => colors.primary,
                      'task' => colors.secondary,
                      'period' => colors.tertiary,
                      _ => colors.onSurfaceVariant,
                    },
                  );
                  return Positioned(
                    bottom: 1,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: markers
                          .take(3)
                          .map(
                            (color) => Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  );
                },
              ),
              onFormatChanged: (format) => setState(() => _format = format),
              onPageChanged: (focused) => _focused = focused,
              onDaySelected: (selected, focused) async {
                setState(() {
                  _selected = selected;
                  _focused = focused;
                });
                final entries = await _repo.entriesForDay(selected);
                if (mounted) {
                  setState(() {
                    _dayEntries = [
                      ...entries,
                      ..._cycleEntriesForDay(
                        selected,
                        periods: _periodRows,
                        estimate: _estimate,
                      ),
                    ];
                  });
                }
              },
              calendarStyle: CalendarStyle(
                markerDecoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  shape: BoxShape.circle,
                ),
                selectedDecoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  shape: BoxShape.circle,
                ),
                todayDecoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.tertiary
                      .withValues(alpha: .45),
                  shape: BoxShape.circle,
                ),
                markersMaxCount: 3,
              ),
              headerStyle: const HeaderStyle(
                formatButtonVisible: true,
                titleCentered: false,
              ),
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_selected.year}-${_selected.month.toString().padLeft(2, '0')}-${_selected.day.toString().padLeft(2, '0')}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Add to calendar',
                icon: const Icon(Icons.add_circle_outline),
                onSelected: (value) => _edit(kind: value, initial: null),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'event', child: Text('Add event')),
                  PopupMenuItem(value: 'task', child: Text('Add task')),
                ],
              ),
            ],
          ),
        ),
        if (_estimate?.hasPrediction == true)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Cycle estimates use separate markers · ${_estimate!.isIrregular ? 'broad range' : 'estimate'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _dayEntries.isEmpty
              ? const Center(child: Text('Nothing planned for this day.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                  children: [for (final row in _dayEntries) _entryTile(row)],
                ),
        ),
      ],
    );
  }

  List<Map<String, Object?>> _markers(DateTime day) {
    final results = <Map<String, Object?>>[];
    for (final event in _events) {
      if (_eventOn(event, day)) results.add({'entry_kind': 'event'});
    }
    for (final task in _tasks) {
      final due = task['due_at'] as String?;
      if (due != null && isSameDay(DateTime.parse(due), day)) {
        results.add({'entry_kind': 'task'});
      }
    }
    for (final row in _periodRows) {
      final start = DateTime.parse(row['started_on']! as String);
      final end = row['ended_on'] == null
          ? start
          : DateTime.parse(row['ended_on']! as String);
      if (!_dateOnly(day).isBefore(_dateOnly(start)) &&
          !_dateOnly(day).isAfter(_dateOnly(end))) {
        results.add({'entry_kind': 'period'});
      }
    }
    final estimate = _estimate;
    if (estimate?.nextPeriodStart != null &&
        isSameDay(estimate!.nextPeriodStart!, day)) {
      results.add({'entry_kind': 'estimate'});
    }
    if (estimate?.ovulationDate != null &&
        isSameDay(estimate!.ovulationDate!, day)) {
      results.add({'entry_kind': 'ovulation'});
    }
    if (estimate?.fertileStart != null &&
        estimate?.fertileEnd != null &&
        !_dateOnly(day).isBefore(_dateOnly(estimate!.fertileStart!)) &&
        !_dateOnly(day).isAfter(_dateOnly(estimate.fertileEnd!))) {
      results.add({'entry_kind': 'fertile'});
    }
    return results;
  }

  List<Map<String, Object?>> _cycleEntriesForDay(
    DateTime day, {
    required List<Map<String, Object?>> periods,
    required CycleEstimate? estimate,
  }) {
    final entries = <Map<String, Object?>>[];
    for (final period in periods) {
      final start = DateTime.parse(period['started_on']! as String);
      final end = period['ended_on'] == null
          ? start
          : DateTime.parse(period['ended_on']! as String);
      if (!_dateOnly(day).isBefore(_dateOnly(start)) &&
          !_dateOnly(day).isAfter(_dateOnly(end))) {
        entries.add({...period, 'entry_kind': 'period'});
      }
    }
    final next = estimate?.nextPeriodStart;
    if (next != null && isSameDay(next, day)) {
      entries.add({'entry_kind': 'estimate'});
    }
    final ovulation = estimate?.ovulationDate;
    if (ovulation != null && isSameDay(ovulation, day)) {
      entries.add({'entry_kind': 'ovulation'});
    }
    final fertileStart = estimate?.fertileStart;
    final fertileEnd = estimate?.fertileEnd;
    if (fertileStart != null &&
        fertileEnd != null &&
        !_dateOnly(day).isBefore(_dateOnly(fertileStart)) &&
        !_dateOnly(day).isAfter(_dateOnly(fertileEnd))) {
      entries.add({'entry_kind': 'fertile'});
    }
    return entries;
  }

  bool _eventOn(Map<String, Object?> event, DateTime day) {
    final starts = DateTime.parse(event['starts_at']! as String);
    if (isSameDay(starts, day)) return true;
    if (day.isBefore(DateTime(starts.year, starts.month, starts.day))) {
      return false;
    }
    return switch (event['recurrence_rule']) {
      'Daily' => true,
      'Weekly' => starts.weekday == day.weekday,
      'Monthly' => starts.day == day.day,
      _ => false,
    };
  }

  Widget _entryTile(Map<String, Object?> row) {
    final kind = row['entry_kind'];
    if (kind == 'estimate') {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.circle_outlined),
          title: Text('Expected period · estimate'),
          subtitle: Text(
            'Cycle length can vary; this date is not medically guaranteed.',
          ),
        ),
      );
    }
    if (kind == 'ovulation') {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.circle_outlined),
          title: Text('Estimated ovulation'),
          subtitle: Text(
            'An estimate only; this app does not determine fertility.',
          ),
        ),
      );
    }
    if (kind == 'period') {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.water_drop_outlined),
          title: Text('Period record'),
        ),
      );
    }
    if (kind == 'fertile') {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.circle_outlined),
          title: Text('Estimated fertile window'),
          subtitle: Text('An estimate only; not a fertility determination.'),
        ),
      );
    }
    final isTask = kind == 'task';
    final title = row['title']! as String;
    final id = row['id']! as String;
    final completed = row['completed'] == 1;
    return Card(
      child: ListTile(
        leading: isTask
            ? Checkbox(
                value: completed,
                onChanged: (value) async {
                  await _repo.setTaskCompleted(id, value == true);
                  await _load();
                },
              )
            : Icon(
                Icons.event_outlined,
                color: Color(
                  (row['color_value'] as num?)?.toInt() ??
                      Theme.of(context).colorScheme.primary.toARGB32(),
                ),
              ),
        title: Text(
          title,
          style: completed
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: Text(
          isTask
              ? 'Task · priority ${row['priority']}'
              : (row['description'] as String? ?? 'Event'),
        ),
        onTap: () => _edit(kind: isTask ? 'task' : 'event', initial: row),
        trailing: PopupMenuButton<String>(
          onSelected: (value) async {
            if (value == 'delete') {
              if (isTask) {
                await _repo.deleteTask(id);
                await widget.notifications.cancel('task-$id');
              } else {
                await _repo.deleteEvent(id);
                await widget.notifications.cancel('event-$id');
                await widget.notifications.cancelWithPrefix('event-$id-');
              }
              await _load();
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ),
    );
  }

  Future<void> _edit({
    required String kind,
    required Map<String, Object?>? initial,
  }) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CalendarEditor(
        kind: kind,
        selectedDate: _selected,
        initial: initial,
        database: widget.database,
        notifications: widget.notifications,
      ),
    );
    if (result == true && mounted) {
      await _load();
    }
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}

class _CalendarEditor extends StatefulWidget {
  const _CalendarEditor({
    required this.kind,
    required this.selectedDate,
    required this.initial,
    required this.database,
    required this.notifications,
  });
  final String kind;
  final DateTime selectedDate;
  final Map<String, Object?>? initial;
  final Database database;
  final NotificationService notifications;
  @override
  State<_CalendarEditor> createState() => _CalendarEditorState();
}

class _CalendarEditorState extends State<_CalendarEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: widget.initial?['title'] as String? ?? '',
  );
  late final _description = TextEditingController(
    text: (widget.initial?['description'] ?? '') as String,
  );
  late DateTime _start = widget.initial == null
      ? DateTime(
          widget.selectedDate.year,
          widget.selectedDate.month,
          widget.selectedDate.day,
          9,
        )
      : DateTime.parse(
          (widget.initial!['starts_at'] ?? widget.initial!['due_at']) as String,
        );
  late DateTime? _reminder = _existingReminder();
  late String _recurrence =
      widget.initial?['recurrence_rule'] as String? ?? 'Never';
  late int _priority = (widget.initial?['priority'] as num?)?.toInt() ?? 2;
  bool _saving = false;
  bool get _isTask => widget.kind == 'task';
  final _colors = [0xff64846a, 0xff6986a4, 0xffbd7d56, 0xffa86f86];
  late int _color =
      (widget.initial?['color_value'] as num?)?.toInt() ?? 0xff64846a;

  DateTime? _existingReminder() {
    final row = widget.initial;
    if (row == null) return null;
    if (_isTask) {
      final value = row['reminder_at'] as String?;
      return value == null ? null : DateTime.parse(value);
    }
    final startsAt = row['starts_at'] as String?;
    final minutes = (row['reminder_minutes'] as num?)?.toInt();
    if (startsAt == null || minutes == null) return null;
    return DateTime.parse(startsAt).subtract(Duration(minutes: minutes));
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
            widget.initial == null
                ? (_isTask ? 'New task' : 'New event')
                : 'Edit ${widget.kind}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _title,
            decoration: InputDecoration(
              labelText: _isTask ? 'Task title' : 'Event title',
            ),
            validator: (value) =>
                value == null || value.trim().isEmpty ? 'Add a title' : null,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _description,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _pickDateTime,
            icon: const Icon(Icons.schedule),
            label: Text(
              _isTask
                  ? 'Due · ${_start.toLocal()}'
                  : 'Starts · ${_start.toLocal()}',
            ),
          ),
          if (_isTask) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: _priority,
              decoration: const InputDecoration(labelText: 'Priority'),
              items: const [
                DropdownMenuItem(value: 1, child: Text('Low')),
                DropdownMenuItem(value: 2, child: Text('Normal')),
                DropdownMenuItem(value: 3, child: Text('High')),
              ],
              onChanged: (value) => setState(() => _priority = value ?? 2),
            ),
          ] else ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _recurrence,
              decoration: const InputDecoration(labelText: 'Repeat'),
              items: const ['Never', 'Daily', 'Weekly', 'Monthly']
                  .map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text(value)),
                  )
                  .toList(),
              onChanged: (value) =>
                  setState(() => _recurrence = value ?? 'Never'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: _colors
                  .map(
                    (value) => InkWell(
                      onTap: () => setState(() => _color = value),
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: Color(value),
                        child: _color == value
                            ? const Icon(
                                Icons.check,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _pickReminder,
            icon: const Icon(Icons.notifications_active_outlined),
            label: Text(
              _reminder == null
                  ? 'Set reminder'
                  : 'Reminder · ${_reminder!.toLocal()}',
            ),
          ),
          if (_reminder != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() => _reminder = null),
                child: const Text('Remove reminder'),
              ),
            ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save ${widget.kind}'),
          ),
        ],
      ),
    ),
  );

  Future<DateTime?> _dateTime(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (date == null) return null;
    if (!mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _pickDateTime() async {
    final original = _start;
    final value = await _dateTime(_start);
    if (value != null && mounted) {
      final shift = value.difference(original);
      setState(() {
        _start = value;
        if (_reminder != null) _reminder = _reminder!.add(shift);
      });
    }
  }

  Future<void> _pickReminder() async {
    final value = await _dateTime(_start);
    if (value != null) setState(() => _reminder = value);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = CalendarRepository(widget.database);
    if (_isTask) {
      final id = await repo.saveTask(
        id: widget.initial?['id'] as String?,
        title: _title.text,
        description: _description.text,
        dueAt: _start,
        reminderAt: _reminder,
        priority: _priority,
        completed: widget.initial?['completed'] == 1,
      );
      if (_reminder != null && await widget.notifications.requestPermission()) {
        await widget.notifications.schedule(
          key: 'task-$id',
          title: 'YourSavings reminder',
          body: 'You have a task coming up.',
          at: _reminder!,
        );
      } else {
        await widget.notifications.cancel('task-$id');
      }
    } else {
      final id = await repo.saveEvent(
        id: widget.initial?['id'] as String?,
        title: _title.text,
        description: _description.text,
        startsAt: _start,
        reminderAt: _reminder,
        recurrence: _recurrence,
        colorValue: _color,
      );
      await widget.notifications.cancel('event-$id');
      await widget.notifications.cancelWithPrefix('event-$id-');
      if (_reminder != null && await widget.notifications.requestPermission()) {
        if (_recurrence == 'Never') {
          await widget.notifications.schedule(
            key: 'event-$id',
            title: 'YourSavings reminder',
            body: 'You have an event coming up.',
            at: _reminder!,
          );
        } else {
          final offset = _start.difference(_reminder!);
          for (
            var occurrenceIndex = 0;
            occurrenceIndex < 12;
            occurrenceIndex++
          ) {
            final occurrence = _eventOccurrence(occurrenceIndex);
            final reminder = occurrence.subtract(offset);
            if (reminder.isAfter(DateTime.now())) {
              final dateKey =
                  '${occurrence.year}${occurrence.month.toString().padLeft(2, '0')}${occurrence.day.toString().padLeft(2, '0')}';
              await widget.notifications.schedule(
                key: 'event-$id-$dateKey',
                title: 'YourSavings reminder',
                body: 'You have an event coming up.',
                at: reminder,
              );
            }
          }
        }
      }
    }
    if (mounted) Navigator.pop(context, true);
  }

  DateTime _eventOccurrence(int index) {
    if (index == 0) return _start;
    return switch (_recurrence) {
      'Daily' => _start.add(Duration(days: index)),
      'Weekly' => _start.add(Duration(days: 7 * index)),
      'Monthly' => _monthOccurrence(_start, index),
      _ => _start,
    };
  }

  DateTime _monthOccurrence(DateTime base, int offset) {
    final monthIndex = base.year * 12 + base.month - 1 + offset;
    final year = monthIndex ~/ 12;
    final month = monthIndex % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(
      year,
      month,
      math.min(base.day, lastDay).toInt(),
      base.hour,
      base.minute,
    );
  }
}
