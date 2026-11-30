import 'package:flutter/material.dart';
import '../models/meal_entry.dart';
import '../database/database_helper.dart';
import '../widgets/food_search_delegate.dart';
import '../services/local_food_service.dart';
import '../models/food_product.dart';
import 'dart:async';

class AddMealScreen extends StatefulWidget {
  final DateTime? initialDateTime;
  const AddMealScreen({super.key, this.initialDateTime});
  @override
  State<AddMealScreen> createState() => _AddMealScreenState();
}

class _AddMealScreenState extends State<AddMealScreen> {
  final _db = DatabaseHelper.instance;
  String _mealType = '\u0417\u0430\u0432\u0442\u0440\u0430\u043a';
  DateTime _selectedDateTime;
  final List<MealProductItem> _items = [];
  bool _isLoading = false;

  static const mealTypes = [
    '\u0417\u0430\u0432\u0442\u0440\u0430\u043a',
    '\u0412\u0442\u043e\u0440\u043e\u0439 \u0437\u0430\u0432\u0442\u0440\u0430\u043a',
    '\u041e\u0431\u0435\u0434',
    '\u041f\u043e\u043b\u0434\u043d\u0438\u043a',
    '\u0423\u0436\u0438\u043d',
    '\u041f\u0435\u0440\u0435\u043a\u0443\u0441',
  ];

  @override
  void initState() {
    super.initState();
    _selectedDateTime = widget.initialDateTime ?? DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    final totalCalories = _items.fold(0.0, (s, i) => s + i.calories);
    final totalProteins = _items.fold(0.0, (s, i) => s + i.proteins);
    final totalFats = _items.fold(0.0, (s, i) => s + i.fats);
    final totalCarbs = _items.fold(0.0, (s, i) => s + i.carbs);

    return Scaffold(
      appBar: AppBar(title: const Text('\u0414\u043e\u0431\u0430\u0432\u0438\u0442\u044c \u043f\u0440\u0438\u0435\u043c \u043f\u0438\u0449\u0438')),
      body: Column(
        children: [
          // Meal type selector
          Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButtonFormField<String>(
              value: _mealType,
              decoration: const InputDecoration(labelText: '\u0422\u0438\u043f \u043f\u0440\u0438\u0435\u043c\u0430 \u043f\u0438\u0449\u0438', border: OutlineInputBorder()),
              items: mealTypes.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setState(() => _mealType = v!),
            ),
          ),
          // Date and time selector
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _selectDate(context),
                    icon: const Icon(Icons.calendar_today),
                    label: Text('${_selectedDateTime.day.toString().padLeft(2, '0')}.${_selectedDateTime.month.toString().padLeft(2, '0')}.${_selectedDateTime.year}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _selectTime(context),
                    icon: const Icon(Icons.access_time),
                    label: Text('${_selectedDateTime.hour.toString().padLeft(2, '0')}:${_selectedDateTime.minute.toString().padLeft(2, '0')}'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Products list
          Expanded(child: _items.isEmpty
            ? const Center(child: Text('\u041d\u0435\u0442 \u0434\u043e\u0431\u0430\u0432\u043b\u0435\u043d\u043d\u044b\u0445 \u043f\u0440\u043e\u0434\u0443\u043a\u0442\u043e\u0432'))
            : ListView.builder(
                itemCount: _items.length,
                itemBuilder: (ctx, idx) => Card(
                  child: ListTile(
                    title: Text(_items[idx].productName),
                    subtitle: Text('${_items[idx].weightG.toStringAsFixed(0)} \u0433 | ${_items[idx].calories.toStringAsFixed(0)} \u043a\u043a\u0430\u043b | \u0411${_items[idx].proteins.toStringAsFixed(1)} \u0416${_items[idx].fats.toStringAsFixed(1)} \u0423${_items[idx].carbs.toStringAsFixed(1)}'),
                    trailing: IconButton(icon: const Icon(Icons.delete, size: 20), onPressed: () => setState(() => _items.removeAt(idx))),
                  ),
                ),
              )
          ),
          // Add product button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: () => _addProduct(context),
              icon: const Icon(Icons.add),
              label: const Text('\u0414\u043e\u0431\u0430\u0432\u0438\u0442\u044c \u043f\u0440\u043e\u0434\u0443\u043a\u0442'),
            ),
          ),
          // KBJU total
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(8)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _nutCol('\u041a\u043a\u0430\u043b', totalCalories.toStringAsFixed(0), Colors.orange),
                _nutCol('\u0411\u0435\u043b\u043a\u0438', totalProteins.toStringAsFixed(1), Colors.red),
                _nutCol('\u0416\u0438\u0440\u044b', totalFats.toStringAsFixed(1), Colors.blue),
                _nutCol('\u0423\u0433\u043b\u0435\u0432\u043e\u0434\u044b', totalCarbs.toStringAsFixed(1), Colors.brown),
              ],
            ),
          ),
          // Action buttons
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Row(
              children: [
                Expanded(child: OutlinedButton(
                  onPressed: _isLoading ? null : () => Navigator.pop(context),
                  child: const Text('\u041e\u0442\u043c\u0435\u043d\u0430'),
                )),
                const SizedBox(width: 16),
                Expanded(child: FilledButton(
                  onPressed: (_items.isEmpty || _isLoading) ? null : () => _save(context),
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('\u0421\u043e\u0445\u0440\u0430\u043d\u0438\u0442\u044c'),
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _nutCol(String label, String value, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
      ],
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
          picked.year,
          picked.month,
          picked.day,
          _selectedDateTime.hour,
          _selectedDateTime.minute,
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
          _selectedDateTime.year,
          _selectedDateTime.month,
          _selectedDateTime.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  Future<void> _addProduct(BuildContext context) async {
    final product = await showSearch<FoodProduct?>(
      context: context,
      delegate: FoodSearchDelegate(),
    );
    if (product == null) return;
    if (product.isManual && product.name.isEmpty) {
      final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => _ManualProductDialogWidget(),
      );
      if (result != null) {
        final prod = FoodProduct(
          name: result['name'],
          calories100g: result['calories'], proteins100g: result['proteins'],
          fats100g: result['fats'], carbs100g: result['carbs'], sugar100g: result['sugar'],
          isManual: true,
        );
        await _showWeightDialog(context, prod);
      }
      return;
    }
    await _showWeightDialog(context, product);
  }

  Future<void> _showWeightDialog(BuildContext context, FoodProduct product) async {
    final weight = await showDialog<double>(
      context: context,
      builder: (_) => _WeightDialog(productName: product.name, initialWeight: 100.0),
    );
    if (weight != null && weight > 0) {
      setState(() {
        _items.add(MealProductItem(
          productName: product.name,
          calories100g: product.calories100g,
          proteins100g: product.proteins100g,
          fats100g: product.fats100g,
          carbs100g: product.carbs100g,
          sugar100g: product.sugar100g,
          weightG: weight,
        ));
      });
    }
  }

  Future<void> _save(BuildContext context) async {
    print('=== НАЧАЛО СОХРАНЕНИЯ ===');
    print('Тип приёма пищи: $_mealType');
    print('Дата/время: $_selectedDateTime');
    print('Количество продуктов: ${_items.length}');
    for (int i = 0; i < _items.length; i++) {
      print('  Продукт $i: ${_items[i].productName}, вес=${_items[i].weightG}г');
    }

    setState(() => _isLoading = true);
    try {
      final entry = MealEntry(
        dateTime: _selectedDateTime,
        mealType: _mealType,
        items: List.from(_items),
      );
      print('MealEntry создан, вызываем insertMealEntry...');
      final id = await _db.insertMealEntry(entry);
      print('insertMealEntry вернул id=$id');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('\u041f\u0440\u0438\u0435\u043c \u043f\u0438\u0449\u0438 \u0441\u043e\u0445\u0440\u0430\u043d\u0435\u043d')),
        );
        Navigator.pop(context, true);
      }
    } catch (e, stackTrace) {
      print('=== ОШИБКА СОХРАНЕНИЯ ===');
      print('Ошибка: $e');
      print('Stack trace: $stackTrace');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('\u041e\u0448\u0438\u0431\u043a\u0430: $e')),
          duration: const Duration(seconds: 5),
        );
      }
    } finally {
      print('=== КОНЕЦ СОХРАНЕНИЯ ===');
      if (mounted) setState(() => _isLoading = false);
    }
  }
}

class _WeightDialog extends StatefulWidget {
  final String productName;
  final double initialWeight;
  const _WeightDialog({required this.productName, required this.initialWeight});
  @override
  State<_WeightDialog> createState() => _WeightDialogState();
}

class _WeightDialogState extends State<_WeightDialog> {
  late TextEditingController _c;
  @override
  void initState() { super.initState(); _c = TextEditingController(text: widget.initialWeight.toStringAsFixed(0)); }
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.productName),
    content: TextField(controller: _c, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u0412\u0435\u0441 \u043f\u043e\u0440\u0446\u0438\u0438', suffixText: '\u0433')),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('\u041e\u0442\u043c\u0435\u043d\u0430')),
      FilledButton(onPressed: () { final v = double.tryParse(_c.text); if (v != null && v > 0) Navigator.pop(context, v); }, child: const Text('\u0414\u043e\u0431\u0430\u0432\u0438\u0442\u044c')),
    ],
  );
}

class _ManualProductDialogWidget extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final nameC = TextEditingController();
    final calC = TextEditingController();
    final protC = TextEditingController();
    final fatC = TextEditingController();
    final carbC = TextEditingController();
    final sugC = TextEditingController();
    return AlertDialog(
      title: const Text('\u0414\u043e\u0431\u0430\u0432\u0438\u0442\u044c \u043f\u0440\u043e\u0434\u0443\u043a\u0442'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nameC, decoration: const InputDecoration(labelText: '\u041d\u0430\u0437\u0432\u0430\u043d\u0438\u0435')),
        TextField(controller: calC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u041a\u043a\u0430\u043b/100\u0433')),
        TextField(controller: protC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u0411\u0435\u043b\u043a\u0438/100\u0433')),
        TextField(controller: fatC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u0416\u0438\u0440\u044b/100\u0433')),
        TextField(controller: carbC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u0423\u0433\u043b\u0435\u0432\u043e\u0434\u044b/100\u0433')),
        TextField(controller: sugC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u0421\u0430\u0445\u0430\u0440/100\u0433')),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('\u041e\u0442\u043c\u0435\u043d\u0430')),
        FilledButton(onPressed: () {
          if (nameC.text.isNotEmpty) Navigator.pop(context, {
            'name': nameC.text, 'calories': _p(calC.text), 'proteins': _p(protC.text),
            'fats': _p(fatC.text), 'carbs': _p(carbC.text), 'sugar': _p(sugC.text),
          });
        }, child: const Text('\u0421\u043e\u0445\u0440\u0430\u043d\u0438\u0442\u044c')),
      ],
    );
  }
  static double? _p(String s) => s.isEmpty ? null : double.tryParse(s);
}
