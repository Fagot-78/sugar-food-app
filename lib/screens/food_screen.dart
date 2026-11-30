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
  List<MealEntry> _todayMeals = [];
  List<FoodEntry> _todayFoodEntries = [];
  bool _isLoading = true;

  static const mealColors = {
    '\u0417\u0430\u0432\u0442\u0440\u0430\u043a': Color(0xFF66BB6A),
    '\u0412\u0442\u043e\u0440\u043e\u0439 \u0437\u0430\u0432\u0442\u0440\u0430\u043a': Color(0xFF81C784),
    '\u041e\u0431\u0435\u0434': Color(0xFFFF7043),
    '\u041f\u043e\u043b\u0434\u043d\u0438\u043a': Color(0xFFFFA726),
    '\u0423\u0436\u0438\u043d': Color(0xFF42A5F5),
    '\u041f\u0435\u0440\u0435\u043a\u0443\u0441': Color(0xFFAB47BC),
  };

  @override
  void initState() {
    super.initState();
    _loadToday();
  }

  Future<void> _loadToday() async {
    setState(() => _isLoading = true);
    final now = DateTime.now();
    final mealMaps = await _db.getMealEntriesForDate(now);
    final meals = mealMaps.map((m) => m).toList();
    final entries = await _db.getFoodEntries();
    setState(() {
      _todayMeals = meals;
      _todayFoodEntries = entries;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('\u041f\u0438\u0442\u0430\u043d\u0438\u0435'),
        actions: [
          IconButton(icon: const Icon(Icons.search), tooltip: '\u041f\u043e\u0438\u0441\u043a', onPressed: () => _searchProduct(context)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddOptions(context),
        child: const Icon(Icons.add),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadToday,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Date header
                  Text('\u0421\u0435\u0433\u043e\u0434\u043d\u044f ${DateFormat('dd.MM.yyyy').format(DateTime.now())}', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  // Meal cards
                  if (_todayMeals.isEmpty && _todayFoodEntries.isEmpty)
                    Center(child: Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Column(children: [
                        Icon(Icons.restaurant, size: 48, color: theme.disabledColor),
                        const SizedBox(height: 16),
                        const Text('\u041d\u0435\u0442 \u0437\u0430\u043f\u0438\u0441\u0435\u0439'),
                        const SizedBox(height: 8),
                        Text('\u041d\u0430\u0436\u043c\u0438\u0442\u0435 + \u0447\u0442\u043e\u0431\u044b \u0434\u043e\u0431\u0430\u0432\u0438\u0442\u044c', style: TextStyle(color: theme.disabledColor)),
                      ]),
                    ))
                  else ...[
                    // Meal entries
                    ..._todayMeals.map((meal) => _buildMealCard(theme, meal)),
                    // Legacy food entries
                    ..._todayFoodEntries.map((e) => _buildLegacyTile(theme, e)),
                    // Daily totals
                    const SizedBox(height: 8),
                    _buildDailyTotal(theme),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildMealCard(ThemeData theme, MealEntry meal) {
    final color = mealColors[meal.mealType] ?? Colors.grey;
    final time = DateFormat('HH:mm').format(meal.dateTime);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(width: 4, height: 60, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${meal.mealType} | $time', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('\u0411 ${meal.totalProteins.toStringAsFixed(1)} \u0416 ${meal.totalFats.toStringAsFixed(1)} \u0423 ${meal.totalCarbs.toStringAsFixed(1)}', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                Text('${meal.totalCalories.toStringAsFixed(0)} \u043a\u043a\u0430\u043b', style: TextStyle(color: Colors.orange.shade700, fontWeight: FontWeight.bold)),
              ],
            )),
            IconButton(icon: const Icon(Icons.delete_outline, size: 20), onPressed: () => _deleteMeal(meal)),
          ],
        ),
      ),
    );
  }

  Widget _buildLegacyTile(ThemeData theme, FoodEntry entry) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(entry.product.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${DateFormat('HH:mm').format(entry.dateTime)} \u00b7 ${entry.grams.toStringAsFixed(0)} \u0433 \u00b7 ${entry.calories.toStringAsFixed(0)} \u043a\u043a\u0430\u043b'),
        trailing: IconButton(icon: const Icon(Icons.delete_outline, size: 20), onPressed: () => _confirmDelete(entry)),
      ),
    );
  }

  Widget _buildDailyTotal(ThemeData theme) {
    final totalCal = _todayMeals.fold(0.0, (s, m) => s + m.totalCalories) + _todayFoodEntries.fold(0.0, (s, e) => s + e.calories);
    final totalProt = _todayMeals.fold(0.0, (s, m) => s + m.totalProteins) + _todayFoodEntries.fold(0.0, (s, e) => s + e.proteins);
    final totalFat = _todayMeals.fold(0.0, (s, m) => s + m.totalFats) + _todayFoodEntries.fold(0.0, (s, e) => s + e.fats);
    final totalCarb = _todayMeals.fold(0.0, (s, m) => s + m.totalCarbs) + _todayFoodEntries.fold(0.0, (s, e) => s + e.carbs);
    return Card(
      color: Colors.green.shade50,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _nutCol('\u041a\u043a\u0430\u043b', totalCal.toStringAsFixed(0), Colors.orange),
          _nutCol('\u0411\u0435\u043b\u043a\u0438', totalProt.toStringAsFixed(1), Colors.red),
          _nutCol('\u0416\u0438\u0440\u044b', totalFat.toStringAsFixed(1), Colors.blue),
          _nutCol('\u0423\u0433\u043b\u0435\u0432.', totalCarb.toStringAsFixed(1), Colors.brown),
        ]),
      ),
    );
  }

  Widget _nutCol(String label, String value, Color color) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
      const SizedBox(height: 2),
      Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
    ]);
  }

  void _showAddOptions(BuildContext context) {
    showModalBottomSheet(context: context, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(
        leading: const Icon(Icons.restaurant_menu),
        title: const Text('\u0414\u043e\u0431\u0430\u0432\u0438\u0442\u044c \u043f\u0440\u0438\u0435\u043c \u043f\u0438\u0449\u0438'),
        subtitle: const Text('\u0417\u0430\u0432\u0442\u0440\u0430\u043a, \u043e\u0431\u0435\u0434, \u0443\u0436\u0438\u043d...'),
        onTap: () async {
          Navigator.pop(ctx);
          final result = await Navigator.push(context, MaterialPageRoute(builder: (_) => const AddMealScreen()));
          if (result == true) _loadToday();
        },
      ),
      const Divider(height: 1),
      ListTile(
        leading: const Icon(Icons.edit),
        title: const Text('\u0414\u043e\u0431\u0430\u0432\u0438\u0442\u044c \u043f\u0440\u043e\u0434\u0443\u043a\u0442 \u0432\u0440\u0443\u0447\u043d\u0443\u044e'),
        onTap: () { Navigator.pop(ctx); _addManualProduct(context); },
      ),
      const Divider(height: 1),
      ListTile(
        leading: const Icon(Icons.add_circle_outline),
        title: const Text('\u0414\u043e\u0431\u0430\u0432\u0438\u0442\u044c \u0440\u0430\u0437\u043e\u0432\u0443\u044e \u0437\u0430\u043f\u0438\u0441\u044c'),
        subtitle: const Text('\u041e\u0434\u0438\u043d \u043f\u0440\u043e\u0434\u0443\u043a\u0442, \u0431\u0435\u0437 \u043f\u0440\u0438\u0432\u044f\u0437\u043a\u0438 \u043a \u043f\u0440\u0438\u0435\u043c\u0443'),
        onTap: () { Navigator.pop(ctx); _searchProduct(context); },
      ),
    ])));
  }

  Future<void> _searchProduct(BuildContext context) async {
    final product = await showSearch<FoodProduct?>(
      context: context,
      delegate: FoodSearchDelegate(),
    );
    if (product != null) {
      if (product.isManual && product.name.isEmpty) {
        _addManualProduct(context);
      } else {
        _addFoodEntry(context, product);
      }
    }
  }

  Future<void> _addManualProduct(BuildContext context) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ManualProductDialog(),
    );
    if (result != null) {
      final product = FoodProduct(
        name: result['name'],
        calories100g: result['calories'],
        proteins100g: result['proteins'],
        fats100g: result['fats'],
        carbs100g: result['carbs'],
        sugar100g: result['sugar'],
        isManual: true,
      );
      _addFoodEntry(context, product);
    }
  }

  Future<void> _addFoodEntry(BuildContext context, FoodProduct product) async {
    final grams = await showDialog<double>(
      context: context,
      builder: (ctx) => _GramsDialog(productName: product.name),
    );
    if (grams != null && grams > 0) {
      final entry = FoodEntry(dateTime: DateTime.now(), product: product, grams: grams);
      await _db.insertFoodEntry(entry);
      _loadToday();
    }
  }

  Future<void> _confirmDelete(FoodEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('\u0423\u0434\u0430\u043b\u0438\u0442\u044c?'),
        content: Text('${entry.product.name} (${entry.grams.toStringAsFixed(0)} \u0433)?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('\u041e\u0442\u043c\u0435\u043d\u0430')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('\u0423\u0434\u0430\u043b\u0438\u0442\u044c')),
        ],
      ),
    );
    if (confirmed == true) {
      await _db.deleteFoodEntry(entry.id!);
      _loadToday();
    }
  }

  Future<void> _deleteMeal(MealEntry meal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('\u0423\u0434\u0430\u043b\u0438\u0442\u044c \u043f\u0440\u0438\u0435\u043c \u043f\u0438\u0449\u0438?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('\u041e\u0442\u043c\u0435\u043d\u0430')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('\u0423\u0434\u0430\u043b\u0438\u0442\u044c')),
        ],
      ),
    );
    if (confirmed == true && meal.id != null) {
      await _db.deleteMealEntry(meal.id!);
      _loadToday();
    }
  }
}

class _GramsDialog extends StatefulWidget {
  final String productName;
  const _GramsDialog({required this.productName});
  @override
  State<_GramsDialog> createState() => _GramsDialogState();
}

class _GramsDialogState extends State<_GramsDialog> {
  final _c = TextEditingController(text: '100');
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

class _ManualProductDialog extends StatefulWidget {
  @override
  State<_ManualProductDialog> createState() => _ManualProductDialogState();
}

class _ManualProductDialogState extends State<_ManualProductDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameC = TextEditingController();
  final _calC = TextEditingController();
  final _protC = TextEditingController();
  final _fatC = TextEditingController();
  final _carbC = TextEditingController();
  final _sugC = TextEditingController();
  @override
  void dispose() { _nameC.dispose(); _calC.dispose(); _protC.dispose(); _fatC.dispose(); _carbC.dispose(); _sugC.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('\u0414\u043e\u0431\u0430\u0432\u0438\u0442\u044c \u043f\u0440\u043e\u0434\u0443\u043a\u0442 \u0432\u0440\u0443\u0447\u043d\u0443\u044e'),
    content: Form(key: _formKey, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextFormField(controller: _nameC, decoration: const InputDecoration(labelText: '\u041d\u0430\u0437\u0432\u0430\u043d\u0438\u0435 *'), validator: (v) => v == null || v.isEmpty ? '\u0412\u0432\u0435\u0434\u0438\u0442\u0435 \u043d\u0430\u0437\u0432\u0430\u043d\u0438\u0435' : null),
      const SizedBox(height: 8),
      TextFormField(controller: _calC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u041a\u043a\u0430\u043b/100\u0433')),
      TextFormField(controller: _protC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u0411\u0435\u043b\u043a\u0438/100\u0433')),
      TextFormField(controller: _fatC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u0416\u0438\u0440\u044b/100\u0433')),
      TextFormField(controller: _carbC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u0423\u0433\u043b\u0435\u0432\u043e\u0434\u044b/100\u0433')),
      TextFormField(controller: _sugC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '\u0421\u0430\u0445\u0430\u0440/100\u0433')),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('\u041e\u0442\u043c\u0435\u043d\u0430')),
      FilledButton(onPressed: () {
        if (_formKey.currentState!.validate()) {
          Navigator.pop(context, {
            'name': _nameC.text, 'calories': _p(_calC.text), 'proteins': _p(_protC.text),
            'fats': _p(_fatC.text), 'carbs': _p(_carbC.text), 'sugar': _p(_sugC.text),
          });
        }
      }, child: const Text('\u0421\u043e\u0445\u0440\u0430\u043d\u0438\u0442\u044c')),
    ],
  );
  static double? _p(String s) => s.isEmpty ? null : double.tryParse(s);
}