import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/meal_entry.dart';
import '../database/database_helper.dart';
import '../widgets/food_search_delegate.dart';
import '../models/food_product.dart';

class AddMealScreen extends StatefulWidget {
  final DateTime? initialDateTime;
  final MealEntry? editMeal;
  const AddMealScreen({super.key, this.initialDateTime, this.editMeal});

  @override
  State<AddMealScreen> createState() => _AddMealScreenState();
}

class _AddMealScreenState extends State<AddMealScreen> {
  final _db = DatabaseHelper.instance;
  String _mealType = 'Завтрак';
  late DateTime _selectedDateTime;
  final List<MealProductItem> _items = [];
  bool _isLoading = false;
  bool _isEditing = false;
  
  static const List<String> _defaultMealTypes = [
    'Завтрак',
    'Второй завтрак',
    'Обед',
    'Полдник',
    'Ужин',
    'Перекус',
  ];
  
  List<String> _mealTypes = [];
  static const String _customTypesKey = 'custom_meal_types';

  @override
  void initState() {
    super.initState();
    _selectedDateTime = widget.initialDateTime ?? DateTime.now();
    _mealType = _getDefaultMealType(_selectedDateTime);
    
    if (widget.editMeal != null) {
      _isEditing = true;
      _mealType = widget.editMeal!.mealType;
      _selectedDateTime = widget.editMeal!.dateTime;
      _items.addAll(widget.editMeal!.items);
    }
    
    // Инициализируем список сразу, чтобы UI не мерцал
    _mealTypes = List.from(_defaultMealTypes);
    if (!_mealTypes.contains(_mealType)) {
      _mealTypes.add(_mealType);
    }
    
    _loadCustomTypes();
  }

  String _getDefaultMealType(DateTime dt) {
    if (dt.hour < 12) return 'Завтрак';
    if (dt.hour < 17) return 'Обед';
    return 'Ужин';
  }

  Future<void> _loadCustomTypes() async {
    final prefs = await SharedPreferences.getInstance();
    final customTypes = prefs.getStringList(_customTypesKey) ?? [];
    final allTypes = [..._defaultMealTypes, ...customTypes];
    
    // Если редактируем старую запись с кастомным типом, которого нет в списке
    if (widget.editMeal != null && !allTypes.contains(widget.editMeal!.mealType)) {
      allTypes.add(widget.editMeal!.mealType);
    }
    if (!allTypes.contains(_mealType)) {
      allTypes.add(_mealType);
    }

    if (mounted) {
      setState(() {
        _mealTypes = allTypes;
      });
    }
  }

  Future<void> _addCustomMealType() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новый тип приема пищи'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Название типа',
            hintText: 'Например: Бранч',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                Navigator.pop(ctx, text);
              }
            },
            child: const Text('Добавить'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      final customTypes = prefs.getStringList(_customTypesKey) ?? [];
      if (!customTypes.contains(result) && !_defaultMealTypes.contains(result)) {
        customTypes.add(result);
        await prefs.setStringList(_customTypesKey, customTypes);
      }
      
      if (mounted) {
        setState(() {
          if (!_mealTypes.contains(result)) {
            _mealTypes.add(result);
          }
          _mealType = result;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalCalories = _items.fold(0.0, (s, i) => s + i.calories);
    final totalProteins = _items.fold(0.0, (s, i) => s + i.proteins);
    final totalFats = _items.fold(0.0, (s, i) => s + i.fats);
    final totalCarbs = _items.fold(0.0, (s, i) => s + i.carbs);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Редактировать приём пищи' : 'Добавить приём пищи'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButtonFormField<String>(
              value: _mealTypes.contains(_mealType) ? _mealType : null,
              decoration: const InputDecoration(
                labelText: 'Тип приема пищи',
                border: OutlineInputBorder(),
              ),
              items: [
                ..._mealTypes.map((t) => DropdownMenuItem(value: t, child: Text(t))),
                const DropdownMenuItem(
                  value: '__add_new__',
                  child: Row(
                    children: [
                      Icon(Icons.add_circle_outline, size: 20),
                      SizedBox(width: 8),
                      Text('Добавить свой тип...'),
                    ],
                  ),
                ),
              ],
              onChanged: (v) async {
                if (v == '__add_new__') {
                  await _addCustomMealType();
                } else if (v != null) {
                  setState(() => _mealType = v);
                }
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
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
                ? const Center(child: Text('Нет добавленных продуктов'))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _items.length,
                    itemBuilder: (ctx, idx) {
                      final item = _items[idx];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          onTap: () => _editProductWeight(idx),
                          child: ListTile(
                            title: Text(item.productName,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              '${item.weightG.toStringAsFixed(0)} г · ${item.calories.toStringAsFixed(0)} ккал · Б${item.proteins.toStringAsFixed(1)} Ж${item.fats.toStringAsFixed(1)} У${item.carbs.toStringAsFixed(1)}',
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete, size: 20),
                              onPressed: () =>
                                  setState(() => _items.removeAt(idx)),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: () => _addProduct(context),
              icon: const Icon(Icons.add),
              label: const Text('Добавить продукт'),
            ),
          ),
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _nutCol('Ккал', totalCalories.toStringAsFixed(0), Colors.orange),
                _nutCol('Белки', totalProteins.toStringAsFixed(1), Colors.red),
                _nutCol('Жиры', totalFats.toStringAsFixed(1), Colors.blue),
                _nutCol('Углеводы', totalCarbs.toStringAsFixed(1), Colors.brown),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
                    onPressed: (_items.isEmpty || _isLoading)
                        ? null
                        : () => _save(context),
                    child: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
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

  Widget _nutCol(String label, String value, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 2),
        Text(value,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.bold, color: color)),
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
        _selectedDateTime = DateTime(picked.year, picked.month, picked.day,
            _selectedDateTime.hour, _selectedDateTime.minute);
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
        _selectedDateTime = DateTime(_selectedDateTime.year,
            _selectedDateTime.month, _selectedDateTime.day,
            picked.hour ?? _selectedDateTime.hour,
            picked.minute ?? _selectedDateTime.minute);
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
          name: result['name'] as String,
          calories100g: result['calories'] as double?,
          proteins100g: result['proteins'] as double?,
          fats100g: result['fats'] as double?,
          carbs100g: result['carbs'] as double?,
          sugar100g: result['sugar'] as double?,
          isManual: true,
        );
        await _showWeightDialog(context, prod);
      }
      return;
    }
    await _showWeightDialog(context, product);
  }

  Future<void> _editProductWeight(int index) async {
    final item = _items[index];
    final newWeight = await showDialog<double>(
      context: context,
      builder: (_) => _WeightDialog(
          productName: item.productName, initialWeight: item.weightG),
    );
    if (newWeight != null && newWeight > 0 && newWeight != item.weightG) {
      setState(() {
        _items[index] = MealProductItem(
          productName: item.productName,
          calories100g: item.calories100g,
          proteins100g: item.proteins100g,
          fats100g: item.fats100g,
          carbs100g: item.carbs100g,
          sugar100g: item.sugar100g,
          weightG: newWeight,
        );
      });
    }
  }

  Future<void> _showWeightDialog(
      BuildContext context, FoodProduct product) async {
    final weight = await showDialog<double>(
      context: context,
      builder: (_) =>
          _WeightDialog(productName: product.name, initialWeight: 100.0),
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
    setState(() => _isLoading = true);
    try {
      if (_isEditing && widget.editMeal != null) {
        await _db.deleteMealEntry(widget.editMeal!.id!);
      }
      final entry = MealEntry(
        dateTime: _selectedDateTime,
        mealType: _mealType,
        items: List<MealProductItem>.from(_items),
      );
      await _db.insertMealEntry(entry);
      for (final item in _items) {
        await _db.recordProductUsage(
          item.productName,
          kcal: item.calories100g,
          proteins: item.proteins100g,
          fats: item.fats100g,
          carbs: item.carbs100g,
          sugars: item.sugar100g,
        );
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  _isEditing ? 'Приём пищи обновлён' : 'Приём пищи сохранён')),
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

class _WeightDialog extends StatefulWidget {
  final String productName;
  final double initialWeight;
  const _WeightDialog({required this.productName, required this.initialWeight});

  @override
  State<_WeightDialog> createState() => _WeightDialogState();
}

class _WeightDialogState extends State<_WeightDialog> {
  late TextEditingController _c;
  double _currentWeight = 0;

  @override
  void initState() {
    super.initState();
    _currentWeight = widget.initialWeight;
    _c = TextEditingController(text: _currentWeight.toStringAsFixed(0));
    _c.addListener(() {
      final v = double.tryParse(_c.text);
      if (v != null && v >= 0) _currentWeight = v;
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _adjust(double delta) {
    final newValue = (_currentWeight + delta).clamp(0.0, 99999.0);
    _currentWeight = newValue;
    _c.text = newValue.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.productName, textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Material(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  shape: const CircleBorder(),
                  child: IconButton(
                    icon: const Icon(Icons.remove, size: 28),
                    onPressed: () => _adjust(-100),
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: _c,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.bold),
                    keyboardType: TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Вес',
                      suffixText: 'г',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Material(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  shape: const CircleBorder(),
                  child: IconButton(
                    icon: const Icon(Icons.add, size: 28),
                    onPressed: () => _adjust(100),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: () => _adjust(-50),
                  icon: const Icon(Icons.remove, size: 16),
                  label: const Text('50 г'),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () => _adjust(50),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('50 г'),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(_c.text);
              if (v != null && v > 0) Navigator.pop(context, v);
            },
            child: const Text('Сохранить'),
          ),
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
      title: const Text('Добавить продукт'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameC,
                decoration: const InputDecoration(labelText: 'Название')),
            TextField(
              controller: calC,
              keyboardType: TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Ккал/100г'),
            ),
            TextField(
              controller: protC,
              keyboardType: TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Белки/100г'),
            ),
            TextField(
              controller: fatC,
              keyboardType: TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Жиры/100г'),
            ),
            TextField(
              controller: carbC,
              keyboardType: TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Углеводы/100г'),
            ),
            TextField(
              controller: sugC,
              keyboardType: TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Сахар/100г'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена')),
        FilledButton(
          onPressed: () {
            if (nameC.text.isNotEmpty) {
              Navigator.pop(context, {
                'name': nameC.text,
                'calories': _p(calC.text),
                'proteins': _p(protC.text),
                'fats': _p(fatC.text),
                'carbs': _p(carbC.text),
                'sugar': _p(sugC.text),
              });
            }
          },
          child: const Text('Сохранить'),
        ),
      ],
    );
  }

  static double? _p(String s) => s.isEmpty ? null : double.tryParse(s);
}
