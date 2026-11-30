import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/food_product.dart';
import '../models/food_entry.dart';
import '../models/meal_entry.dart';
import '../database/database_helper.dart';
import '../widgets/food_search_delegate.dart';
import 'add_meal_screen.dart';

class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key});
  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<MealEntry> _allMeals = [];
  List<FoodEntry> _allFoodEntries = [];
  bool _isLoading = true;

  static const mealColors = {
    'Завтрак': Color(0xFF66BB6A),
    'Второй завтрак': Color(0xFF81C784),
    'Обед': Color(0xFFFF7043),
    'Полдник': Color(0xFFFFA726),
    'Ужин': Color(0xFF42A5F5),
    'Перекус': Color(0xFFAB47BC),
  };

  static const int _maxVisibleProducts = 3;

  @override
  void initState() {
    super.initState();
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    List<MealEntry> meals = [];
    List<FoodEntry> entries = [];

    try {
      meals = await _db.getAllMealEntries();
    } catch (e) {
      print('[FoodScreen] ОШИБКА getAllMealEntries: $e');
    }

    try {
      entries = await _db.getFoodEntries();
    } catch (e) {
      print('[FoodScreen] ОШИБКА getFoodEntries: $e');
    }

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
                    onRefresh: _loadAllData,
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

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    child: Text(
                                      isToday
                                          ? 'Сегодня ${DateFormat('dd.MM.yyyy').format(date)}'
                                          : DateFormat('dd.MM.yyyy EEEE')
                                              .format(date),
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: isToday
                                            ? theme.colorScheme.primary
                                            : null,
                                      ),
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
                  _buildDailyTotal(theme, _mealsOn(today), _entriesOn(today)),
              ],
            ),
    );
  }

  Widget _buildMealCard(ThemeData theme, MealEntry meal) {
    final color = mealColors[meal.mealType] ?? Colors.grey;
    final time = DateFormat('HH:mm').format(meal.dateTime);
    final products = meal.items;
    final visibleProducts = products.take(_maxVisibleProducts).toList();
    final hasMore = products.length > _maxVisibleProducts;
    final hiddenCount = products.length - _maxVisibleProducts;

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
                    style:
                        TextStyle(color: Colors.grey.shade600, fontSize: 13))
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
                  _nutCol('Ж', meal.totalFats.toStringAsFixed(1),
                      Colors.blue),
                  _nutCol('Угл.', meal.totalCarbs.toStringAsFixed(1),
                      Colors.brown),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLegacyTile(ThemeData theme, FoodEntry entry) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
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

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 84, 10),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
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
            style: TextStyle(
                fontWeight: FontWeight.bold, color: color)),
      ],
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
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            )),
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
                if (result == true) _loadAllData();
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
                border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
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
                                  content: Text('Удалить "${product.name}"?'),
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

  Future<void> _editManualProduct(BuildContext context, FoodProduct product) async {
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
    if (result == true) _loadAllData();
  }

  Future<void> _searchProduct(BuildContext context) async {
    final product = await showSearch<FoodProduct?>(
      context: context,
      delegate: FoodSearchDelegate(),
    );
    if (product != null) {
      _addFoodEntry(context, product);
    }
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
        isManual: true,
      );
      await _db.insertManualProduct(product);
    }
  }

  Future<void> _addFoodEntry(
      BuildContext context, FoodProduct product) async {
    final grams = await showDialog<double>(
      context: context,
      builder: (ctx) => _GramsDialog(productName: product.name),
    );
    if (grams != null && grams > 0) {
      final entry =
          FoodEntry(dateTime: DateTime.now(), product: product, grams: grams);
      await _db.insertFoodEntry(entry);
      await _db.recordProductUsage(product.name);
      _loadAllData();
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
      _loadAllData();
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
      _loadAllData();
    }
  }
}

class _GramsDialog extends StatefulWidget {
  final String productName;
  final double initialWeight;
  const _GramsDialog({required this.productName, this.initialWeight = 100});
  @override
  State<_GramsDialog> createState() => _GramsDialogState();
}

class _GramsDialogState extends State<_GramsDialog> {
  late TextEditingController _c;
  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: widget.initialWeight.toStringAsFixed(0));
  }
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.productName),
        content: TextField(
          controller: _c,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          decoration:
              const InputDecoration(labelText: 'Вес порции', suffixText: 'г'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена')),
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
  
  @override
  void initState() {
    super.initState();
    _nameC = TextEditingController(text: widget.existing?.name ?? '');
    _calC.text = widget.existing?.calories100g?.toString() ?? '';
    _protC.text = widget.existing?.proteins100g?.toString() ?? '';
    _fatC.text = widget.existing?.fats100g?.toString() ?? '';
    _carbC.text = widget.existing?.carbs100g?.toString() ?? '';
    _sugC.text = widget.existing?.sugar100g?.toString() ?? '';
  }
  
  @override
  void dispose() {
    _nameC.dispose();
    _calC.dispose();
    _protC.dispose();
    _fatC.dispose();
    _carbC.dispose();
    _sugC.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.existing != null ? 'Редактировать продукт' : 'Добавить продукт вручную'),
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
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена')),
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
                });
              }
            },
            child: Text(widget.existing != null ? 'Сохранить' : 'Создать'),
          ),
        ],
      );
  static double? _p(String s) => s.isEmpty ? null : double.tryParse(s);
}
