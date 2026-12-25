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
      setState(() { _units = [..._defaultUnits, ...customUnits]; });
    }
  }

  double _stepFor(String? baseUnit) {
    switch (baseUnit) {
      case 'таблетка':
      case 'капсула':
      case 'суппозиторий':
      case 'ампула':
      case 'шприц':
      case 'пакетик':
      case 'доза':
      case 'аппликация':
      case 'капля':
        return 1.0;
      case 'мл':
      case 'г':
        return 1.0;
      default:
        return 1.0;
    }
  }

  double _quickStepFor(String? baseUnit) {
    switch (baseUnit) {
      case 'таблетка':
      case 'капсула':
      case 'суппозиторий':
      case 'ампула':
      case 'шприц':
      case 'пакетик':
      case 'доза':
      case 'аппликация':
      case 'капля':
        return 0.5;
      case 'мл':
      case 'г':
        return 0.5;
      default:
        return 1.0;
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
            child: Row(children: [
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
            ]),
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
                                '${(item.dosage != null && item.dosage!.isNotEmpty) ? ' · ${item.dosage}' : ''}'
                                '${item.mgTotal != null ? ' = ${item.mgTotal!.toStringAsFixed(1)} мг' : ''}',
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
            child: Row(children: [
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
            ]),
          ),
        ],
      ),
    );
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context, initialDate: _selectedDateTime,
      firstDate: DateTime(2020), lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() {
        _selectedDateTime = DateTime(picked.year, picked.month, picked.day,
            _selectedDateTime.hour, _selectedDateTime.minute);
      });
    }
  }

  Future<void> _selectTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context, initialTime: TimeOfDay.fromDateTime(_selectedDateTime),
    );
    if (picked != null) {
      setState(() {
        _selectedDateTime = DateTime(_selectedDateTime.year, _selectedDateTime.month,
            _selectedDateTime.day, picked.hour, picked.minute);
      });
    }
  }

  Future<void> _addMedication(BuildContext context) async {
    final result = await showSearch<MedicationSearchResult?>(
      context: context,
      delegate: MedicationSearchDelegate(),
    );
    if (result == null) return;
    await _showDosageDialog(context, result);
  }

  Future<void> _showDosageDialog(BuildContext context, MedicationSearchResult r) async {
    if (r.parseStatus == 'unparsed') {
      await _showLegacyDosageDialog(context, r);
      return;
    }
    await _showModernDosageDialog(context, r);
  }

  Future<void> _showModernDosageDialog(BuildContext context, MedicationSearchResult r) async {
    final baseUnit = r.baseUnit ?? 'шт';
    final unitForUi = r.packUnit ?? r.baseUnit ?? 'шт';
    final step = _stepFor(r.baseUnit);
    final quickStep = _quickStepFor(r.baseUnit);

    double amount = 1.0;
    final amountC = TextEditingController(text: '1');

    String? lastDosage;
    try { lastDosage = await _db.getLastMedicationDosage(r.tradeName); } catch (_) {}
    final dosageC = TextEditingController(text: lastDosage ?? r.doseText ?? '');

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateDialog) {
          void adjust(double delta) {
            final v = (amount + delta).clamp(0.0, 99999.0);
            amount = v;
            amountC.text = v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);
            setStateDialog(() {});
          }
          return AlertDialog(
            title: Text(r.tradeName, textAlign: TextAlign.center),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(r.label, style: TextStyle(
                    fontSize: 13, color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600)),
                if (r.mnn != null && r.mnn!.isNotEmpty)
                  Text('МНН: ${r.mnn}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Material(color: Theme.of(context).colorScheme.primaryContainer,
                    shape: const CircleBorder(),
                    child: IconButton(icon: const Icon(Icons.remove, size: 28),
                      onPressed: () => adjust(-step))),
                  const SizedBox(width: 16),
                  SizedBox(width: 100, child: TextField(
                    controller: amountC, textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Количество',
                      suffixText: unitForUi,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (v) {
                      final n = double.tryParse(v.replaceAll(',', '.'));
                      if (n != null && n >= 0) { amount = n; setStateDialog(() {}); }
                    },
                  )),
                  const SizedBox(width: 16),
                  Material(color: Theme.of(context).colorScheme.primaryContainer,
                    shape: const CircleBorder(),
                    child: IconButton(icon: const Icon(Icons.add, size: 28),
                      onPressed: () => adjust(step))),
                ]),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  TextButton.icon(
                    onPressed: () => adjust(-quickStep),
                    icon: const Icon(Icons.remove, size: 16),
                    label: Text('$quickStep $unitForUi'),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () => adjust(quickStep),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text('$quickStep $unitForUi'),
                  ),
                ]),
                if (r.requiresReconst)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Требует разведения',
                        style: TextStyle(fontSize: 11, color: Colors.blue.shade700)),
                  ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
              FilledButton(
                onPressed: () {
                  final mgTotal = r.calcMg(amount);
                  Navigator.pop(ctx, {
                    'amount': amount,
                    'unit': unitForUi,
                    'dosage': dosageC.text.trim(),
                    'variant_id': r.variantId,
                    'dose_text': r.label,
                    'mg_total': mgTotal,
                    'base_unit': baseUnit,
                    'pack_size': r.packSize,
                  });
                },
                child: const Text('Добавить'),
              ),
            ],
          );
        },
      ),
    );

    if (result != null) {
      setState(() {
        _items.add(MedicationProductItem(
          productName: r.tradeName,
          mnn: r.mnn,
          amount: result['amount'] as double,
          unit: result['unit'] as String,
          dosage: (result['dosage'] as String).isEmpty ? null : result['dosage'] as String,
          variantId: result['variant_id'] as int?,
          doseText: result['dose_text'] as String?,
          mgTotal: result['mg_total'] as double?,
          baseUnit: result['base_unit'] as String?,
          packSize: result['pack_size'] as double?,
        ));
      });
    }
  }

  Future<void> _showLegacyDosageDialog(BuildContext context, MedicationSearchResult r) async {
    final tradeName = r.tradeName;
    String? lastDosage;
    try { lastDosage = await _db.getLastMedicationDosage(tradeName); } catch (_) {}

    final amountController = TextEditingController(text: '1');
    final dosageController = TextEditingController(text: lastDosage ?? '');
    String selectedUnit = _units.isNotEmpty ? _units.first : 'таблетка';

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Text(tradeName),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Количество', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _units.contains(selectedUnit) ? selectedUnit : null,
                  decoration: const InputDecoration(labelText: 'Единица', border: OutlineInputBorder()),
                  items: _units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                  onChanged: (v) => setStateDialog(() => selectedUnit = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: dosageController,
                  decoration: const InputDecoration(labelText: 'Дозировка', hintText: 'Например: 10 мг', border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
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
          mnn: r.mnn,
          amount: result['amount'] as double,
          unit: result['unit'] as String,
          dosage: (result['dosage'] as String).isEmpty ? null : result['dosage'] as String,
        ));
      });
    }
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
