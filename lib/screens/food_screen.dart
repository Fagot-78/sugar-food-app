import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/food_product.dart';
import '../models/food_entry.dart';
import '../models/meal_entry.dart';
import '../database/database_helper.dart';
import '../widgets/food_search_delegate.dart';
import '../services/local_food_service.dart';
import 'add_meal_screen.dart';

class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key});
  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  final LocalFoodService _localService = LocalFoodService();
  List<MealEntry> _allMeals = [];
  List<FoodEntry> _allFoodEntries = [];
  bool _isLoading = true;
  double _minCalories = 1500;
  double _maxCalories = 2500;
  double _caloriePerMeal = 800;
  static const int _maxVisibleProducts = 3;

  @override
  void initState() {
    super.initState();
    _loadSettingsAndData();
  }

  Future<void> _loadSettingsAndData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _minCalories = prefs.getDouble('calorie_min') ?? 1500.0;
        _maxCalories = prefs.getDouble('calorie_max') ?? 2500.0;
        _caloriePerMeal = prefs.getDouble('calorie_per_meal') ?? 800.0;
      });
    } catch (_) {}
    await _loadAllData();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    List<MealEntry> meals = [];
    List<FoodEntry> entries = [];
    try { meals = await _db.getAllMealEntries(); } catch (e) { print('[FoodScreen] ОШИБКА getAllMealEntries: $e'); }
    try { entries = await _db.getFoodEntries(); } catch (e) { print('[FoodScreen] ОШИБКА getFoodEntries: $e'); }
    if (mounted) {
      setState(() {
        _allMeals = meals;
        _allFoodEntries = entries;
        _isLoading = false;
      });
    }
  }

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List<MealEntry> _mealsOn(DateTime date) {
    final key = _dateKey(date);
    return _allMeals.where((m) => _dateKey(m.dateTime) == key).toList();
  }

  List<FoodEntry> _entriesOn(DateTime date) {
    final key = _dateKey(date);
    return _allFoodEntries.where((e) => _dateKey(e.dateTime) == key).toList();
  }

  double _dayCalories(DateTime date) =>
      _mealsOn(date).fold(0.0, (s, m) => s + m.totalCalories) +
      _entriesOn(date).fold(0.0, (s, e) => s + e.calories);

  double _dayGn(DateTime date) =>
      _mealsOn(date).fold(0.0, (s, m) => s + m.totalGn);

  Color _dayBadgeColor(double cal) {
    if (cal > _maxCalories) return Colors.red.shade400;
    if (cal < _minCalories) return Colors.amber.shade400;
    return Colors.green.shade400;
  }

  Color _mealBarColor(double cal) {
    if (cal > _caloriePerMeal * 1.5) return Colors.red.shade400;
    if (cal > _caloriePerMeal) return Colors.amber.shade400;
    return Colors.green.shade400;
  }

  /// ГН приёма пищи: ≤10 / 11-19 / ≥20
  Color _gnMealColor(double gn) {
    if (gn <= 10) return Colors.green.shade700;
    if (gn <= 19) return Colors.orange.shade700;
    return Colors.red.shade700;
  }

  String _gnMealLabel(double gn) {
    if (gn <= 10) return 'низкая';
    if (gn <= 19) return 'средняя';
    return 'высокая';
  }

  /// ГН за день: ≤80 / 81-119 / ≥120
  Color _gnDayColor(double gn) {
    if (gn <= 80) return Colors.green.shade700;
    if (gn <= 119) return Colors.orange.shade700;
    return Colors.red.shade700;
  }

  String _gnDayLabel(double gn) {
    if (gn <= 80) return 'низкая';
    if (gn <= 119) return 'средняя';
    return 'высокая';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateSet = <String>{};
    for (final m in _allMeals) dateSet.add(_dateKey(m.dateTime));
    for (final e in _allFoodEntries) dateSet.add(_dateKey(e.dateTime));
    final sortedDates = dateSet.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Питание'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Поиск',
            onPressed: () => _searchProduct(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddOptions(context),
        child: const Icon(Icons.add),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadSettingsAndData,
                    child: sortedDates.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 40),
                                  child: Column(
                                    children: [
                                      Icon(Icons.restaurant,
                                          size: 48, color: theme.disabledColor),
                                      const SizedBox(height: 16),
                                      const Text('Нет записей'),
                                      const SizedBox(height: 8),
                                      Text('Нажмите + чтобы добавить',
                                          style: TextStyle(
                                              color: theme.disabledColor)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: sortedDates.length,
                            itemBuilder: (context, index) {
                              final key = sortedDates[index];
                              final parts = key.split('-');
                              final date = DateTime(int.parse(parts[0]),
                                  int.parse(parts[1]), int.parse(parts[2]));
                              final meals = _mealsOn(date);
                              final entries = _entriesOn(date);
                              final isToday = key == _dateKey(today);
                              final dayCal = _dayCalories(date);
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            isToday
                                                ? 'Сегодня ${DateFormat('dd.MM.yyyy').format(date)}'
                                                : DateFormat('dd.MM.yyyy EEEE',
                                                        'ru')
                                                    .format(date),
                                            style: theme
                                                .textTheme.titleMedium
                                                ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: isToday
                                                  ? theme.colorScheme.primary
                                                  : null,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: _dayBadgeColor(dayCal)
                                                .withOpacity(0.18),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            '${dayCal.round()} ккал',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: _dayBadgeColor(dayCal),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  ...meals.map((m) => _buildMealCard(theme, m)),
                                  ...entries.map(
                                      (e) => _buildLegacyTile(theme, e)),
                                  const SizedBox(height: 16),
                                ],
                              );
                            },
                          ),
                  ),
                ),
                if (_mealsOn(today).isNotEmpty ||
                    _entriesOn(today).isNotEmpty)
                  _buildDailyTotal(
                      theme, _mealsOn(today), _entriesOn(today)),
              ],
            ),
    );
  }

  Widget _buildMealCard(ThemeData theme, MealEntry meal) {
    final color = _mealBarColor(meal.totalCalories);
    final time = DateFormat('HH:mm').format(meal.dateTime);
    final products = meal.items;
    final visibleProducts = products.take(_maxVisibleProducts).toList();
    final hasMore = products.length > _maxVisibleProducts;
    final hiddenCount = products.length - _maxVisibleProducts;
    final gn = meal.totalGn;
    final gnColor = _gnMealColor(gn);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => _editMeal(meal),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 4,
                    height: 20,
                    decoration: BoxDecoration(
                        color: color, borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$time • ${meal.mealType}',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: () => _deleteMeal(meal),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (products.isEmpty)
                Text('Нет продуктов',
                    style: TextStyle(
                        color: Colors.grey.shade600, fontSize: 13))
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ...visibleProducts.map((p) => Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '• ${p.productName} — ${p.weightG.toStringAsFixed(0)} г',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.grey.shade700, fontSize: 13),
                          ),
                        )),
                    if (hasMore)
                      Text(
                        'и ещё $hiddenCount',
                        style: TextStyle(
                            color: Colors.grey.shade500,
                            fontSize: 12,
                            fontStyle: FontStyle.italic),
                      ),
                  ],
                ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _nutCol('Ккал', meal.totalCalories.toStringAsFixed(0),
                      Colors.orange),
                  _nutCol('Б', meal.totalProteins.toStringAsFixed(1),
                      Colors.red),
                  _nutCol('Ж', meal.totalFats.toStringAsFixed(1), Colors.blue),
                  _nutCol('Угл.', meal.totalCarbs.toStringAsFixed(1),
                      Colors.brown),
                  _nutCol('ГН', gn.toStringAsFixed(0), gnColor,
                      subtitle: _gnMealLabel(gn)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLegacyTile(ThemeData theme, FoodEntry entry) {
    final color = _mealBarColor(entry.calories);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Container(
          width: 4,
          height: 44,
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(2)),
        ),
        title: Text(entry.product.name,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${DateFormat('HH:mm').format(entry.dateTime)} • ${entry.grams.toStringAsFixed(0)} г • ${entry.calories.toStringAsFixed(0)} ккал',
        ),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, size: 20),
          onPressed: () => _confirmDelete(entry),
        ),
      ),
    );
  }

  Widget _buildDailyTotal(
      ThemeData theme, List<MealEntry> meals, List<FoodEntry> entries) {
    final cal = meals.fold(0.0, (s, m) => s + m.totalCalories) +
        entries.fold(0.0, (s, e) => s + e.calories);
    final prot = meals.fold(0.0, (s, m) => s + m.totalProteins) +
        entries.fold(0.0, (s, e) => s + e.proteins);
    final fat = meals.fold(0.0, (s, m) => s + m.totalFats) +
        entries.fold(0.0, (s, e) => s + e.fats);
    final carb = meals.fold(0.0, (s, m) => s + m.totalCarbs) +
        entries.fold(0.0, (s, e) => s + e.carbs);
    final gn = meals.fold(0.0, (s, m) => s + m.totalGn);
    final gnColor = _gnDayColor(gn);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 84, 10),
      decoration: BoxDecoration(
        color: _dayBadgeColor(cal).withOpacity(0.12),
        border: Border(top: BorderSide(color: Colors.grey.shade300)),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(fontSize: 13),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            _totalChip('Ккал', cal.toStringAsFixed(0), Colors.orange),
            _totalChip('Б', prot.toStringAsFixed(1), Colors.red),
            _totalChip('Ж', fat.toStringAsFixed(1), Colors.blue),
            _totalChip('Угл.', carb.toStringAsFixed(1), Colors.brown),
            _totalChip('ГН', gn.toStringAsFixed(0), gnColor),
          ],
        ),
      ),
    );
  }

  Widget _totalChip(String label, String value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label ', style: TextStyle(color: Colors.grey.shade600)),
        Text(value,
            style: TextStyle(fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }

  Widget _nutCol(String label, String value, Color color, {String? subtitle}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 2),
        Text(value,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.bold, color: color)),
        if (subtitle != null)
          Text(subtitle,
              style: TextStyle(fontSize: 9, color: color.withOpacity(0.8))),
      ],
    );
  }

  void _showAddOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.restaurant_menu),
              title: const Text('Добавить приём пищи'),
              subtitle: const Text('Завтрак, обед, ужин...'),
              onTap: () async {
                Navigator.pop(ctx);
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          AddMealScreen(initialDateTime: DateTime.now())),
                );
                if (result == true) _loadSettingsAndData();
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Мои продукты'),
              subtitle: const Text('Управление ручными продуктами'),
              onTap: () {
                Navigator.pop(ctx);
                _showManualProductsList(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showManualProductsList(BuildContext context) async {
    final products = await _db.getAllManualProducts();
    if (!context.mounted) return;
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
                border: Border(
                    bottom: BorderSide(color: Colors.grey.shade300)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Мои продукты (${products.length})',
                      style: Theme.of(context).textTheme.titleMedium),
                  IconButton(
                    icon: const Icon(Icons.add_circle),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _addManualProduct(context);
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: products.isEmpty
                  ? const Center(child: Text('Нет ручных продуктов'))
                  : ListView.builder(
                      controller: scrollController,
                      itemCount: products.length,
                      itemBuilder: (context, index) {
                        final product = products[index];
                        return ListTile(
                          title: Text(product.name),
                          subtitle: Text(
                            '${product.calories100g?.toStringAsFixed(0) ?? 0} ккал · Б${product.proteins100g?.toStringAsFixed(1) ?? 0} Ж${product.fats100g?.toStringAsFixed(1) ?? 0} У${product.carbs100g?.toStringAsFixed(1) ?? 0}',
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete),
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Удалить продукт?'),
                                  content:
                                      Text('Удалить "${product.name}"?'),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, false),
                                      child: const Text('Отмена'),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, true),
                                      child: const Text('Удалить'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed == true) {
                                await _db.deleteManualProduct(product.id!);
                                Navigator.pop(ctx);
                                _showManualProductsList(context);
                              }
                            },
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            _editManualProduct(context, product);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editManualProduct(
      BuildContext context, FoodProduct product) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ManualProductDialog(existing: product),
    );
    if (result != null) {
      final updated = FoodProduct(
        name: result['name'] as String,
        calories100g: result['calories'] as double?,
        proteins100g: result['proteins'] as double?,
        fats100g: result['fats'] as double?,
        carbs100g: result['carbs'] as double?,
        sugar100g: result['sugar'] as double?,
        gi: result['gi'] as int?,
        isManual: true,
      );
      await _db.updateManualProduct(updated, product.id!);
    }
  }

  Future<void> _editMeal(MealEntry meal) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddMealScreen(editMeal: meal)),
    );
    if (result == true) _loadSettingsAndData();
  }

  Future<void> _searchProduct(BuildContext context) async {
    final product = await showSearch<FoodProduct?>(
      context: context,
      delegate: FoodSearchDelegate(),
    );
    if (product != null) _addFoodEntry(context, product);
  }

  Future<void> _addManualProduct(BuildContext context) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const _ManualProductDialog(),
    );
    if (result != null) {
      final product = FoodProduct(
        name: result['name'] as String,
        calories100g: result['calories'] as double?,
        proteins100g: result['proteins'] as double?,
        fats100g: result['fats'] as double?,
        carbs100g: result['carbs'] as double?,
        sugar100g: result['sugar'] as double?,
        gi: result['gi'] as int?,
        isManual: true,
      );
      await _db.insertManualProduct(product);
    }
  }

  Future<void> _addFoodEntry(
      BuildContext context, FoodProduct product) async {
    final units = product.id != null
        ? await _localService.getProductUnits(product.id!)
        : <Map<String, dynamic>>[];
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _WeightDialogWithUnits(
        productName: product.name,
        units: units,
        initialWeight: 100.0,
      ),
    );
    if (result != null) {
      final grams = result['grams'] as double;
      final entry =
          FoodEntry(dateTime: DateTime.now(), product: product, grams: grams);
      await _db.insertFoodEntry(entry);
      await _db.recordProductUsage(
        product.name,
        kcal: product.calories100g,
        proteins: product.proteins100g,
        fats: product.fats100g,
        carbs: product.carbs100g,
        sugars: product.sugar100g,
      );
      _loadSettingsAndData();
    }
  }

  Future<void> _confirmDelete(FoodEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить?'),
        content: Text(
            '${entry.product.name} (${entry.grams.toStringAsFixed(0)} г)?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Удалить')),
        ],
      ),
    );
    if (confirmed == true) {
      await _db.deleteFoodEntry(entry.id!);
      _loadSettingsAndData();
    }
  }

  Future<void> _deleteMeal(MealEntry meal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить приём пищи?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Удалить')),
        ],
      ),
    );
    if (confirmed == true && meal.id != null) {
      await _db.deleteMealEntry(meal.id!);
      _loadSettingsAndData();
    }
  }
}

class _WeightDialogWithUnits extends StatefulWidget {
  final String productName;
  final List<Map<String, dynamic>> units;
  final double initialWeight;
  const _WeightDialogWithUnits({
    required this.productName,
    required this.units,
    this.initialWeight = 100.0,
  });
  @override
  State<_WeightDialogWithUnits> createState() => _WeightDialogWithUnitsState();
}

class _WeightDialogWithUnitsState extends State<_WeightDialogWithUnits> {
  late TextEditingController _c;
  late String _selectedUnitName;
  late Map<String, dynamic> _selectedUnit;
  double _currentWeight = 0;

  @override
  void initState() {
    super.initState();
    _selectedUnit = widget.units.isNotEmpty
        ? widget.units.first
        : {'name': 'грамм', 'cals': 0, 'prot': 0, 'fats': 0, 'carb': 0, 'idx': 0, 'unit_type': 'per_gram'};
    _selectedUnitName = _selectedUnit['name'] ?? 'грамм';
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
  Widget build(BuildContext context) {
    final hasMultipleUnits = widget.units.length > 1;
    final unitType = _selectedUnit['unit_type'] ?? 'per_gram';
    final isAbsolute = unitType == 'absolute';
    return AlertDialog(
      title: Text(widget.productName, textAlign: TextAlign.center),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasMultipleUnits) ...[
            DropdownButtonFormField<String>(
              value: _selectedUnitName,
              decoration: const InputDecoration(
                labelText: 'Единица измерения',
                border: OutlineInputBorder(),
              ),
              items: widget.units.map<DropdownMenuItem<String>>((u) {
                final name = (u['name'] ?? 'грамм').toString();
                return DropdownMenuItem<String>(value: name, child: Text(name));
              }).toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _selectedUnitName = v;
                    _selectedUnit = widget.units.firstWhere((u) => u['name'] == v, orElse: () => widget.units.first);
                  });
                }
              },
            ),
            const SizedBox(height: 16),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Material(
                color: Theme.of(context).colorScheme.primaryContainer,
                shape: const CircleBorder(),
                child: IconButton(
                  icon: const Icon(Icons.remove, size: 28),
                  onPressed: () => _adjust(-1),
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _c,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Количество',
                    suffixText: isAbsolute ? _selectedUnitName : 'г',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Material(
                color: Theme.of(context).colorScheme.primaryContainer,
                shape: const CircleBorder(),
                child: IconButton(
                  icon: const Icon(Icons.add, size: 28),
                  onPressed: () => _adjust(1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!isAbsolute) ...[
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
            if (v != null && v > 0) {
              double grams = v;
              if (isAbsolute) {
                final carbPerUnit = (_selectedUnit['carb'] as num?)?.toDouble() ?? 0;
                final carbPer100g = widget.units.isNotEmpty
                    ? (widget.units.firstWhere((u) => (u['idx'] as int?) == 0, orElse: () => widget.units.first)['carb'] as num?)?.toDouble() ?? 1
                    : 1;
                if (carbPer100g > 0) {
                  grams = (carbPerUnit / carbPer100g) * 100 * v;
                }
              }
              Navigator.pop(context, {'grams': grams, 'unit': _selectedUnitName});
            }
          },
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}

class _ManualProductDialog extends StatefulWidget {
  final FoodProduct? existing;
  const _ManualProductDialog({this.existing});
  @override
  State<_ManualProductDialog> createState() => _ManualProductDialogState();
}

class _ManualProductDialogState extends State<_ManualProductDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameC;
  final _calC = TextEditingController();
  final _protC = TextEditingController();
  final _fatC = TextEditingController();
  final _carbC = TextEditingController();
  final _sugC = TextEditingController();
  final _giC = TextEditingController();

  @override
  void initState() {
    super.initState();
    _nameC = TextEditingController(text: widget.existing?.name ?? '');
    _calC.text = widget.existing?.calories100g?.toString() ?? '';
    _protC.text = widget.existing?.proteins100g?.toString() ?? '';
    _fatC.text = widget.existing?.fats100g?.toString() ?? '';
    _carbC.text = widget.existing?.carbs100g?.toString() ?? '';
    _sugC.text = widget.existing?.sugar100g?.toString() ?? '';
    _giC.text = widget.existing?.gi?.toString() ?? '';
  }

  @override
  void dispose() {
    _nameC.dispose();
    _calC.dispose();
    _protC.dispose();
    _fatC.dispose();
    _carbC.dispose();
    _sugC.dispose();
    _giC.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.existing != null
            ? 'Редактировать продукт'
            : 'Добавить продукт вручную'),
        content: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameC,
                  decoration: const InputDecoration(labelText: 'Название *'),
                  validator: (v) =>
                      v == null || v.isEmpty ? 'Введите название' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _calC,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Ккал/100г'),
                ),
                TextFormField(
                  controller: _protC,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Белки/100г'),
                ),
                TextFormField(
                  controller: _fatC,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Жиры/100г'),
                ),
                TextFormField(
                  controller: _carbC,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Углеводы/100г'),
                ),
                TextFormField(
                  controller: _sugC,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Сахар/100г'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _giC,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Гликемический индекс (ГИ)'),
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
                Navigator.pop(context, {
                  'name': _nameC.text,
                  'calories': _p(_calC.text),
                  'proteins': _p(_protC.text),
                  'fats': _p(_fatC.text),
                  'carbs': _p(_carbC.text),
                  'sugar': _p(_sugC.text),
                  'gi': int.tryParse(_giC.text),
                });
              }
            },
            child: Text(widget.existing != null ? 'Сохранить' : 'Создать'),
          ),
        ],
      );
  static double? _p(String s) => s.isEmpty ? null : double.tryParse(s);
}
