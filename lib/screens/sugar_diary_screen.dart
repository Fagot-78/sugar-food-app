import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/sugar_record.dart';
import '../database/database_helper.dart';
import '../widgets/sugar_graph.dart';

class SugarDiaryScreen extends StatefulWidget {
  const SugarDiaryScreen({super.key});

  @override
  State<SugarDiaryScreen> createState() => _SugarDiaryScreenState();
}

class _SugarDiaryScreenState extends State<SugarDiaryScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<SugarRecord> _records = [];
  int _selectedDays = 7;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    setState(() => _isLoading = true);
    final records = await _db.getSugarRecords();
    setState(() {
      _records = records;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lastRecord = _records.isNotEmpty ? _records.last : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Дневник сахара'),
        actions: [
          _buildDaysSelector(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddDialog(context),
        child: const Icon(Icons.add),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadRecords,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Last value card
                  if (lastRecord != null) _buildLastValueCard(theme, lastRecord),
                  const SizedBox(height: 16),
                  // Graph
                  SugarGraph(records: _records),
                  const SizedBox(height: 16),
                  // Records list
                  ..._buildRecordsList(theme),
                ],
              ),
            ),
    );
  }

  Widget _buildDaysSelector() {
    return PopupMenuButton<int>(
      icon: const Icon(Icons.date_range),
      onSelected: (days) {
        setState(() => _selectedDays = days);
        _loadRecords();
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 7, child: Text('7 дней')),
        const PopupMenuItem(value: 30, child: Text('30 дней')),
      ],
    );
  }

  Widget _buildLastValueCard(ThemeData theme, SugarRecord record) {
    final isNormal = record.value >= 4.0 && record.value <= 7.0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Последнее измерение', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  record.value.toStringAsFixed(1),
                  style: theme.textTheme.headlineLarge?.copyWith(
                    color: isNormal ? Colors.green : Colors.red,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  record.unit,
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${DateFormat('dd.MM.yyyy HH:mm').format(record.dateTime)} · ${_contextLabel(record.context)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.disabledColor,
              ),
            ),
            if (record.note != null && record.note!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(record.note!),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildRecordsList(ThemeData theme) {
    if (_records.isEmpty) {
      return [
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 32),
              Icon(Icons.inbox, size: 48, color: theme.disabledColor),
              const SizedBox(height: 16),
              const Text('Нет записей о сахаре'),
              const SizedBox(height: 8),
              Text(
                'Нажмите + чтобы добавить',
                style: TextStyle(color: theme.disabledColor),
              ),
            ],
          ),
        ),
      ];
    }

    return [
      Text('История', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      ..._records.reversed.map((record) => _buildRecordTile(theme, record)),
    ];
  }

  Widget _buildRecordTile(ThemeData theme, SugarRecord record) {
    final time = DateFormat('HH:mm').format(record.dateTime);
    final date = DateFormat('dd.MM').format(record.dateTime);
    final isNormal = record.value >= 4.0 && record.value <= 7.0;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: isNormal ? Colors.green.shade100 : Colors.red.shade100,
        child: Text(
          record.value.toStringAsFixed(1),
          style: TextStyle(
            color: isNormal ? Colors.green.shade800 : Colors.red.shade800,
            fontSize: 12,
          ),
        ),
      ),
      title: Text('$date $time · ${_contextLabel(record.context)}'),
      subtitle: record.note != null && record.note!.isNotEmpty
          ? Text(record.note!, maxLines: 1)
          : null,
      trailing: IconButton(
        icon: const Icon(Icons.delete_outline, size: 20),
        onPressed: () => _confirmDelete(record),
      ),
      onTap: () => _showEditDialog(context, record),
    );
  }

  String _contextLabel(String context) {
    switch (context) {
      case 'fasting':
        return 'Натощак';
      case 'before_meal':
        return 'До еды';
      case 'after_meal':
        return 'После еды';
      case 'bedtime':
        return 'Перед сном';
      default:
        return context;
    }
  }

  Future<void> _showAddDialog(BuildContext context) async {
    final record = await showDialog<SugarRecord>(
      context: context,
      builder: (ctx) => _SugarRecordDialog(),
    );
    if (record != null) {
      await _db.insertSugarRecord(record);
      _loadRecords();
    }
  }

  Future<void> _showEditDialog(BuildContext context, SugarRecord record) async {
    final updated = await showDialog<SugarRecord>(
      context: context,
      builder: (ctx) => _SugarRecordDialog(existing: record),
    );
    if (updated != null) {
      await _db.updateSugarRecord(updated);
      _loadRecords();
    }
  }

  Future<void> _confirmDelete(SugarRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить запись?'),
        content: Text(
          'Удалить запись ${record.value} ${record.unit} от '
          '${DateFormat('dd.MM.yyyy HH:mm').format(record.dateTime)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _db.deleteSugarRecord(record.id!);
      _loadRecords();
    }
  }
}

class _SugarRecordDialog extends StatefulWidget {
  final SugarRecord? existing;
  const _SugarRecordDialog({this.existing});

  @override
  State<_SugarRecordDialog> createState() => _SugarRecordDialogState();
}

class _SugarRecordDialogState extends State<_SugarRecordDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _valueController;
  late TextEditingController _noteController;
  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  late String _selectedContext;

  final _contexts = [
    ('fasting', 'Натощак'),
    ('before_meal', 'До еды'),
    ('after_meal', 'После еды'),
    ('bedtime', 'Перед сном'),
    ('other', 'Другое'),
  ];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _valueController = TextEditingController(
      text: existing?.value.toString() ?? '',
    );
    _noteController = TextEditingController(text: existing?.note ?? '');
    _selectedDate = existing?.dateTime ?? DateTime.now();
    _selectedTime = TimeOfDay.fromDateTime(existing?.dateTime ?? DateTime.now());
    _selectedContext = existing?.context ?? 'fasting';
  }

  @override
  void dispose() {
    _valueController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Редактировать запись' : 'Новая запись'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Value
              TextFormField(
                controller: _valueController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Уровень сахара',
                  suffixText: 'ммоль/л',
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Введите значение';
                  if (double.tryParse(v) == null) return 'Некорректное число';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              // Context
              DropdownButtonFormField<String>(
                value: _selectedContext,
                decoration: const InputDecoration(labelText: 'Контекст'),
                items: _contexts
                    .map((c) => DropdownMenuItem(
                          value: c.$1,
                          child: Text(c.$2),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _selectedContext = v!),
              ),
              const SizedBox(height: 16),
              // Date
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Дата'),
                trailing: Text(
                  DateFormat('dd.MM.yyyy').format(_selectedDate),
                ),
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (date != null) setState(() => _selectedDate = date);
                },
              ),
              // Time
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Время'),
                trailing: Text(_selectedTime.format(context)),
                onTap: () async {
                  final time = await showTimePicker(
                    context: context,
                    initialTime: _selectedTime,
                  );
                  if (time != null) setState(() => _selectedTime = time);
                },
              ),
              // Note
              TextFormField(
                controller: _noteController,
                decoration: const InputDecoration(labelText: 'Заметка (необязательно)'),
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              final dateTime = DateTime(
                _selectedDate.year,
                _selectedDate.month,
                _selectedDate.day,
                _selectedTime.hour,
                _selectedTime.minute,
              );
              final record = SugarRecord(
                id: widget.existing?.id,
                dateTime: dateTime,
                value: double.parse(_valueController.text),
                unit: 'mmol/L',
                context: _selectedContext,
                note: _noteController.text.isEmpty ? null : _noteController.text,
              );
              Navigator.pop(context, record);
            }
          },
          child: Text(isEdit ? 'Сохранить' : 'Добавить'),
        ),
      ],
    );
  }
}
