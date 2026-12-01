import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:sqflite_sqlcipher/sqlite_api.dart' show Database;

import 'journal_repository.dart';

class JournalScreen extends StatefulWidget {
  const JournalScreen({required this.database, super.key});
  final Database database;
  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  late final _repo = JournalRepository(widget.database);
  final _search = TextEditingController();
  String? _mood;
  String? _tag;
  DateTime? _date;
  late Future<List<Map<String, Object?>>> _entries = _load();
  Future<List<Map<String, Object?>>> _load() =>
      _repo.search(query: _search.text, mood: _mood, tag: _tag, date: _date);
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Journal',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'New journal entry',
              onPressed: () => _edit(null),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() => _entries = _load()),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Search your entries',
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _search.clear();
                            setState(() => _entries = _load());
                          },
                          icon: const Icon(Icons.clear),
                        ),
                ),
              ),
            ),
            IconButton(
              tooltip: _date == null ? 'Browse by date' : 'Change date filter',
              onPressed: _selectDate,
              icon: Icon(
                _date == null
                    ? Icons.calendar_month_outlined
                    : Icons.event_available_rounded,
              ),
            ),
          ],
        ),
      ),
      if (_date != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              avatar: const Icon(Icons.event_outlined, size: 18),
              label: Text(_dateLabel(_date!)),
              onDeleted: () => setState(() {
                _date = null;
                _entries = _load();
              }),
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                initialValue: _mood,
                decoration: const InputDecoration(labelText: 'Mood'),
                items: const [
                  DropdownMenuItem(value: null, child: Text('All moods')),
                  DropdownMenuItem(value: 'Calm', child: Text('Calm')),
                  DropdownMenuItem(value: 'Happy', child: Text('Happy')),
                  DropdownMenuItem(value: 'Okay', child: Text('Okay')),
                  DropdownMenuItem(value: 'Low', child: Text('Low')),
                  DropdownMenuItem(value: 'Anxious', child: Text('Anxious')),
                ],
                onChanged: (value) => setState(() {
                  _mood = value;
                  _entries = _load();
                }),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                decoration: InputDecoration(
                  labelText: 'Filter tag',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.check),
                    onPressed: () => setState(() => _entries = _load()),
                  ),
                ),
                onChanged: (value) =>
                    _tag = value.trim().isEmpty ? null : value.trim(),
                onSubmitted: (_) => setState(() => _entries = _load()),
              ),
            ),
          ],
        ),
      ),
      Expanded(
        child: FutureBuilder<List<Map<String, Object?>>>(
          future: _entries,
          builder: (context, result) {
            if (result.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (result.data!.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.menu_book_outlined, size: 44),
                      SizedBox(height: 12),
                      Text(
                        'A quiet place to write',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Your entries stay on this device in encrypted storage.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [for (final entry in result.data!) _entryTile(entry)],
            );
          },
        ),
      ),
    ],
  );

  Widget _entryTile(Map<String, Object?> row) {
    final tags = (jsonDecode(row['tags_json'] as String? ?? '[]') as List)
        .cast<String>();
    final date = DateTime.parse(row['created_at']! as String).toLocal();
    final preview = (row['body']! as String).replaceAll('\n', ' ');
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
          child: Icon(_moodIcon(row['mood'] as String?)),
        ),
        title: Text(
          row['title']! as String,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} · ${row['mood'] ?? 'No mood'}',
            ),
            const SizedBox(height: 3),
            Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (tags.isNotEmpty)
              Text(
                tags.map((tag) => '#$tag').join('  '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        isThreeLine: true,
        onTap: () => _edit(row),
        trailing: PopupMenuButton<String>(
          onSelected: (value) => value == 'delete' ? _delete(row) : null,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(Map<String, Object?>? row) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _JournalEditor(database: widget.database, initial: row),
      ),
    );
    if (changed == true && mounted) setState(() => _entries = _load());
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete entry?'),
        content: const Text(
          'This permanently removes the entry from this device.',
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
    if (ok == true) {
      await _repo.delete(row['id']! as String);
      if (mounted) setState(() => _entries = _load());
    }
  }

  Future<void> _selectDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (selected != null && mounted) {
      setState(() {
        _date = selected;
        _entries = _load();
      });
    }
  }
}

String _dateLabel(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

class _JournalEditor extends StatefulWidget {
  const _JournalEditor({required this.database, required this.initial});
  final Database database;
  final Map<String, Object?>? initial;
  @override
  State<_JournalEditor> createState() => _JournalEditorState();
}

class _JournalEditorState extends State<_JournalEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: widget.initial?['title'] as String? ?? '',
  );
  late final _body = TextEditingController(
    text: widget.initial?['body'] as String? ?? '',
  );
  late final _tags = TextEditingController(
    text: (jsonDecode(widget.initial?['tags_json'] as String? ?? '[]') as List)
        .join(', '),
  );
  late String? _mood = widget.initial?['mood'] as String?;
  late DateTime _date = widget.initial == null
      ? DateTime.now()
      : DateTime.parse(widget.initial!['created_at']! as String);
  bool _saving = false;
  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _tags.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.initial == null ? 'New entry' : 'Edit entry'),
      actions: [IconButton(onPressed: _save, icon: const Icon(Icons.check))],
    ),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Give this entry a title'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _body,
              minLines: 10,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: 'Write freely',
                alignLabelWithHint: true,
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Write a few words first'
                  : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _mood,
              decoration: const InputDecoration(labelText: 'Mood (optional)'),
              items: const [
                DropdownMenuItem(value: null, child: Text('No mood')),
                DropdownMenuItem(value: 'Calm', child: Text('Calm')),
                DropdownMenuItem(value: 'Happy', child: Text('Happy')),
                DropdownMenuItem(value: 'Okay', child: Text('Okay')),
                DropdownMenuItem(value: 'Low', child: Text('Low')),
                DropdownMenuItem(value: 'Anxious', child: Text('Anxious')),
              ],
              onChanged: (value) => setState(() => _mood = value),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _tags,
              decoration: const InputDecoration(
                labelText: 'Tags (optional)',
                hintText: 'work, family, gratitude',
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                'Date · ${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickTime,
              icon: const Icon(Icons.schedule_outlined),
              label: Text(
                'Time · ${TimeOfDay.fromDateTime(_date).format(context)}',
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save entry'),
            ),
          ],
        ),
      ),
    ),
  );
  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) {
      setState(
        () => _date = DateTime(
          date.year,
          date.month,
          date.day,
          _date.hour,
          _date.minute,
        ),
      );
    }
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (time != null && mounted) {
      setState(() {
        _date = DateTime(
          _date.year,
          _date.month,
          _date.day,
          time.hour,
          time.minute,
        );
      });
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final tags = _tags.text
        .split(',')
        .map((tag) => tag.trim().replaceFirst('#', ''))
        .where((tag) => tag.isNotEmpty)
        .toSet()
        .toList();
    await JournalRepository(widget.database).save(
      id: widget.initial?['id'] as String?,
      title: _title.text,
      body: _body.text,
      date: _date,
      mood: _mood,
      tags: tags,
    );
    if (mounted) Navigator.pop(context, true);
  }
}

IconData _moodIcon(String? mood) => switch (mood) {
  'Happy' => Icons.sentiment_very_satisfied_outlined,
  'Calm' => Icons.self_improvement_outlined,
  'Low' => Icons.sentiment_dissatisfied_outlined,
  'Anxious' => Icons.sentiment_neutral_outlined,
  _ => Icons.favorite_outline_rounded,
};
