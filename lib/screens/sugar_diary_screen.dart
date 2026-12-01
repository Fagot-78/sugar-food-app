import '../utils/app_logger.dart';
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
  List<SugarRecord> _allRecords = [];
  DateTimeRange _range = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 7)),
    end: DateTime.now(),
  );
  bool _isLoading = true;

  static const double _minNormal = 4.0;
  static const double _maxNormal = 7.0;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    await AppLogger.log('_loadRecords: начинаю загрузку');
    setState(() => _isLoading = true);
    List<SugarRecord> records = [];
    try {
      records = await _db.getSugarRecords();
    } catch (e) {
      print('[SugarDiary] ОШИБКА getSugarRecords: $e');
    }
    if (mounted) {
      setState(() {
        _allRecords = records;
        _isLoading = false;
      });
    }
  }

  List<SugarRecord> get _filtered {
    final start = _range.start;
    final end = _range.end;
    return _allRecords.where((r) {
      final d = r.dateTime;
      return !d.isBefore(start) && !d.isAfter(end);
    }).toList();
  }

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List<SugarRecord> _recordsOn(DateTime date) {
    final key = _dateKey(date);
    return _filtered.where((r) => _dateKey(r.dateTime) == key).toList();
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _range,
    );
    if (picked != null) {
      setState(() => _range = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final filtered = _filtered;
    // _allRecords уже DESC => filtered тоже DESC => first = самое свежее
    final lastRecord = filtered.isNotEmpty ? filtered.first : null;

    final dateSet = <String>{};
    for (final r in filtered) dateSet.add(_dateKey(r.dateTime));
    final sortedDates = dateSet.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Дневник сахара'),
            Text(
              '${DateFormat('dd.MM.yyyy').format(_range.start)} – ${DateFormat('dd.MM.yyyy').format(_range.end)}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range),
            tooltip: 'Выбрать период',
            onPressed: _pickRange,
          ),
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
                  if (lastRecord != null) _buildLastValueCard(theme, lastRecord),
                  const SizedBox(height: 16),
                  SugarGraph(records: filtered),
                  const SizedBox(height: 24),
                  if (filtered.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.inbox, size: 48, color: theme.disabledColor),
                            const SizedBox(height: 16),
                            const Text('Нет записей за выбранный период'),
                            const SizedBox(height: 8),
                            Text('Нажмите + чтобы добавить',
                                style: TextStyle(color: theme.disabledColor)),
                          ],
                        ),
                      ),
                    )
                  else
                    ...sortedDates.map((key) {
                      final parts = key.split('-');
                      final date = DateTime(int.parse(parts[0]),
                          int.parse(parts[1]), int.parse(parts[2]));
                      final dayRecords = _recordsOn(date);
                      final isToday = key == _dateKey(today);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              isToday
                                  ? 'Сегодня ${DateFormat('dd.MM.yyyy').format(date)}'
                                  : DateFormat('dd.MM.yyyy EEEE').format(date),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: isToday
                                    ? theme.colorScheme.primary
                                    : null,
                              ),
                            ),
                          ),
                          ...dayRecords.map((r) => _buildRecordCard(theme, r)),
                          const SizedBox(height: 16),
                        ],
                      );
                    }),
                ],
              ),
            ),
    );
  }

  Widget _buildLastValueCard(ThemeData theme, SugarRecord record) {
    final status = _status(record.value);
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
                    color: status.color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                Text(record.unit, style: theme.textTheme.titleMedium),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: status.color.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(status.label,
                      style: TextStyle(color: status.color, fontSize: 12)),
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

  Widget _buildRecordCard(ThemeData theme, SugarRecord record) {
    final status = _status(record.value);
    final time = DateFormat('HH:mm').format(record.dateTime);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => _showEditDialog(context, record),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 44,
                decoration: BoxDecoration(
                    color: status.color, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$time · ${_contextLabel(record.context)}',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          record.value.toStringAsFixed(1),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: status.color,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(record.unit,
                            style: TextStyle(
                                color: Colors.grey.shade600, fontSize: 12)),
                      ],
                    ),
                    if (record.note != null && record.note!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          record.note!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Colors.grey.shade700, fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                onPressed: () => _confirmDelete(record),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _Status _status(double value) {
    if (value < _minNormal) return _Status(Colors.blue.shade700, 'Низкий');
    if (value > _maxNormal) return _Status(Colors.red.shade700, 'Высокий');
    return _Status(Colors.green.shade700, 'Норма');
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
    await AppLogger.log('Открываю диалог добавления записи');
    final record = await showDialog<SugarRecord>(
      context: context,
      builder: (ctx) => _SugarRecordDialog(),
    );
    await AppLogger.log('Результат диалога: \$record', level: record != null ? 'SUCCESS' : 'WARN');
    if (record != null) {
      try {
        await AppLogger.log('Вставляю запись: \$record');
        final id = await _db.insertSugarRecord(record);
        await AppLogger.log('Запись вставлена с id=\$id', level: 'SUCCESS');
        await AppLogger.log('Вызываю _loadRecords()');
        await _loadRecords();
        await AppLogger.log('_loadRecords завершён', level: 'SUCCESS');
      } catch (e) {
        await AppLogger.log('Ошибка вставки: \$e', level: 'ERROR');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Ошибка сохранения: $e')),
          );
        }
      }
    }
  }

  Future<void> _showEditDialog(BuildContext context, SugarRecord record) async {
    final updated = await showDialog<SugarRecord>(
      context: context,
      builder: (ctx) => _SugarRecordDialog(existing: record),
    );
    if (updated != null) {
      try {
        await _db.updateSugarRecord(updated);
        _loadRecords();
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Ошибка сохранения: $e')),
          );
        }
      }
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

class _Status {
  final Color color;
  final String label;
  _Status(this.color, this.label);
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
    _valueController =
        TextEditingController(text: existing?.value.toString() ?? '');
    _noteController = TextEditingController(text: existing?.note ?? '');
    _selectedDate = existing?.dateTime ?? DateTime.now();
    _selectedTime =
        TimeOfDay.fromDateTime(existing?.dateTime ?? DateTime.now());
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
              TextFormField(
                controller: _valueController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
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
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Дата'),
                trailing: Text(DateFormat('dd.MM.yyyy').format(_selectedDate)),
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
              TextFormField(
                controller: _noteController,
                decoration:
                    const InputDecoration(labelText: 'Заметка (необязательно)'),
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
            print('SugarRecordDialog: нажата кнопка');
            if (_formKey.currentState!.validate()) {
              print('SugarRecordDialog: форма валидна');
              try {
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
                  note:
                      _noteController.text.isEmpty ? null : _noteController.text,
                );
                print('SugarRecordDialog: создаю запись \$record');
                Navigator.pop(context, record);
              } catch (e) {
                print('SugarRecordDialog: ошибка создания: \$e');
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Ошибка: \$e')),
                );
              }
            } else {
              print('SugarRecordDialog: форма не валидна');
            }
          },
          child: Text(isEdit ? 'Сохранить' : 'Добавить'),
        ),
      ],
    );
  }
}
