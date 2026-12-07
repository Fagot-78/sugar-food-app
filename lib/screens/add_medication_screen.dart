import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/medication_entry.dart';
import '../database/database_helper.dart';
import '../widgets/medication_search_delegate.dart';

class AddMedicationScreen extends StatefulWidget {
  final DateTime? initialDateTime;
  final MedicationEntry? editEntry;

  const AddMedicationScreen({super.key, this.initialDateTime, this.editEntry});

  @override
  State<AddMedicationScreen> createState() => _AddMedicationScreenState();
}

class _AddMedicationScreenState extends State<AddMedicationScreen> {
  final _db = DatabaseHelper.instance;
  late DateTime _selectedDateTime;
  final List<MedicationProductItem> _items = [];
  bool _isLoading = false;
  bool _isEditing = false;

  static const List<String> _defaultUnits = [
    'таблетка', 'капсула', 'мл', 'мг', 'ЕД', 'капля',
    'ампула', 'шт', 'упаковка', 'доза',
  ];

  List<String> _units = [];
  static const String _customUnitsKey = 'custom_medication_units';

  static final RegExp _dosageRegex = RegExp(
    r'\b(\d+(?:[.,]\d+)?)\s*(мг|мкг|мл|ЕД|МЕ|г|%)\b',
    caseSensitive: false,
  );

  List<String> _extractDosages(String text) {
    if (text.isEmpty) return [];
    final result = <String>[];
    for (final m in _dosageRegex.allMatches(text)) {
      final numPart = m.group(1)!.replaceAll(',', '.');
      final unitPart = m.group(2)!.toLowerCase();
      final normalized = '$numPart $unitPart';
      if (!result.contains(normalized)) result.add(normalized);
    }
    return result;
  }

  @override
  void initState() {
    super.initState();
    _selectedDateTime = widget.initialDateTime ?? DateTime.now();
    _units = List.from(_defaultUnits);

    if (widget.editEntry != null) {
      _selectedDateTime = widget.editEntry!.dateTime;
      _items.addAll(widget.editEntry!.items);
      _isEditing = widget.editEntry!.id != null;
    }

    _loadCustomUnits();
  }

  Future<void> _loadCustomUnits() async {
    final prefs = await SharedPreferences.getInstance();
    final customUnits = prefs.getStringList(_customUnitsKey) ?? [];
    if (mounted) {
      setState(() {
        _units = [..._defaultUnits, ...customUnits];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Редактировать приём' : 'Добавить приём лекарств'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _selectDate(context),
                    icon: const Icon(Icons.calendar_today),
                    label: Text(
                      '${_selectedDateTime.day.toString().padLeft(2, '0')}.${_selectedDateTime.month.toString().padLeft(2, '0')}.${_selectedDateTime.year}',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _selectTime(context),
                    icon: const Icon(Icons.access_time),
                    label: Text(
                      '${_selectedDateTime.hour.toString().padLeft(2, '0')}:${_selectedDateTime.minute.toString().padLeft(2, '0')}',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _items.isEmpty
                ? const Center(child: Text('Нет добавленных лекарств'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _items.length,
                    itemBuilder: (ctx, idx) {
                      final item = _items[idx];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(item.productName, maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (item.mnn != null && item.mnn!.isNotEmpty)
                                Text('МНН: ${item.mnn}', style: const TextStyle(fontSize: 12)),
                              Text(
                                '${item.amount} ${item.unit}'
                                '${(item.dosage != null && item.dosage!.isNotEmpty) ? ' · ${item.dosage}' : ''}',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete, size: 20),
                            onPressed: () => setState(() => _items.removeAt(idx)),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: () => _addMedication(context),
              icon: const Icon(Icons.add),
              label: const Text('Добавить лекарство'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isLoading ? null : () => Navigator.pop(context),
                    child: const Text('Отмена'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FilledButton(
                    onPressed: (_items.isEmpty || _isLoading) ? null : () => _save(context),
                    child: _isLoading
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_isEditing ? 'Сохранить изменения' : 'Сохранить'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() {
        _selectedDateTime = DateTime(
          picked.year, picked.month, picked.day,
          _selectedDateTime.hour, _selectedDateTime.minute,
        );
      });
    }
  }

  Future<void> _selectTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
    );
    if (picked != null) {
      setState(() {
        _selectedDateTime = DateTime(
          _selectedDateTime.year, _selectedDateTime.month, _selectedDateTime.day,
          picked.hour, picked.minute,
        );
      });
    }
  }

  Future<void> _addMedication(BuildContext context) async {
    final drug = await showSearch<Map<String, dynamic>?>(
      context: context,
      delegate: MedicationSearchDelegate(),
    );
    if (drug == null) return;
    await _showDosageDialog(context, drug);
  }

  /// Модалка с полным описанием формы выпуска
  void _showFullDosageForm(BuildContext context, String title, String fullText) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy),
                    tooltip: 'Скопировать',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: fullText));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Скопировано'), duration: Duration(seconds: 1)),
                      );
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  fullText,
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDosageDialog(BuildContext context, Map<String, dynamic> drug) async {
    final tradeName = drug['trade_name'] as String? ?? '';
    final dosageForm = drug['dosage_form'] as String? ?? '';
    final extracted = _extractDosages(dosageForm);

    String? lastDosage;
    try {
      lastDosage = await _db.getLastMedicationDosage(tradeName);
    } catch (_) {}
    final initialDosage = lastDosage ?? (extracted.length == 1 ? extracted.first : '');

    final amountController = TextEditingController(text: '1');
    final dosageController = TextEditingController(text: initialDosage);
    String selectedUnit = _units.isNotEmpty ? _units.first : 'таблетка';

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Text(tradeName),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (drug['mnn'] != null && (drug['mnn'] as String).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('МНН: ${drug['mnn']}', style: const TextStyle(fontSize: 13)),
                  ),
                if (dosageForm.isNotEmpty) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          'Форма выпуска:',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.info_outline, size: 18),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'Показать полностью',
                        onPressed: () {
                          Navigator.pop(ctx); // закрываем диалог дозировки
                          _showFullDosageForm(context, tradeName, dosageForm);
                        },
                      ),
                    ],
                  ),
                  Text(
                    dosageForm,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                ],
                if (extracted.isNotEmpty) ...[
                  const Text('Доступные дозировки:',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: extracted.map((d) {
                      final selected = dosageController.text.trim() == d;
                      return ChoiceChip(
                        label: Text(d),
                        selected: selected,
                        onSelected: (_) {
                          setStateDialog(() {
                            dosageController.text = d;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Количество',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _units.contains(selectedUnit) ? selectedUnit : null,
                  decoration: const InputDecoration(
                    labelText: 'Единица измерения',
                    border: OutlineInputBorder(),
                  ),
                  items: _units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                  onChanged: (v) => setStateDialog(() => selectedUnit = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: dosageController,
                  decoration: const InputDecoration(
                    labelText: 'Дозировка (необязательно)',
                    hintText: 'Например: 10 мг',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () async {
                    final customUnit = await _addCustomUnit(context);
                    if (customUnit != null) {
                      setStateDialog(() {
                        _units.add(customUnit);
                        selectedUnit = customUnit;
                      });
                    }
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Добавить свою единицу'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () {
                final amount = double.tryParse(amountController.text);
                if (amount != null && amount > 0) {
                  Navigator.pop(ctx, {
                    'amount': amount,
                    'unit': selectedUnit,
                    'dosage': dosageController.text.trim(),
                  });
                }
              },
              child: const Text('Добавить'),
            ),
          ],
        ),
      ),
    );

    if (result != null) {
      setState(() {
        _items.add(MedicationProductItem(
          productName: tradeName,
          mnn: drug['mnn'] as String?,
          dosageForm: dosageForm,
          amount: result['amount'] as double,
          unit: result['unit'] as String,
          dosage: (result['dosage'] as String).isEmpty ? null : result['dosage'] as String,
        ));
      });
    }
  }

  Future<String?> _addCustomUnit(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новая единица измерения'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Название',
            hintText: 'Например: шприц',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) Navigator.pop(ctx, text);
            },
            child: const Text('Добавить'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      final customUnits = prefs.getStringList(_customUnitsKey) ?? [];
      if (!customUnits.contains(result) && !_defaultUnits.contains(result)) {
        customUnits.add(result);
        await prefs.setStringList(_customUnitsKey, customUnits);
      }
    }
    return result;
  }

  Future<void> _save(BuildContext context) async {
    setState(() => _isLoading = true);
    try {
      if (_isEditing && widget.editEntry != null && widget.editEntry!.id != null) {
        await _db.updateMedicationEntry(MedicationEntry(
          id: widget.editEntry!.id,
          dateTime: _selectedDateTime,
          items: List.from(_items),
        ));
      } else {
        await _db.insertMedicationEntry(MedicationEntry(
          dateTime: _selectedDateTime,
          items: List.from(_items),
        ));
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_isEditing ? 'Приём обновлён' : 'Приём сохранён')),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      print('Ошибка сохранения: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}
