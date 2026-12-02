import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';
import '../models/sugar_record.dart';
import '../models/meal_entry.dart';
import '../widgets/sugar_graph.dart';

class SummaryScreen extends StatefulWidget {
  const SummaryScreen({super.key});

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  DateTimeRange _range = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 7)),
    end: DateTime.now(),
  );
  bool _isLoading = true;
  List<SugarRecord> _sugarRecords = [];
  double _avgSugar = 0;
  double _minSugar = 0;
  double _maxSugar = 0;
  int _sugarInNormal = 0;
  int _sugarTotal = 0;
  double _avgCalories = 0;
  double _avgProteins = 0;
  double _avgFats = 0;
  double _avgCarbs = 0;
  int _daysWithMeals = 0;
  int _daysWithinCalorieGoal = 0;
  double _sugarMin = 4.0;
  double _sugarMax = 7.0;
  double _calorieMin = 1500;
  double _calorieMax = 2500;
  List<FlSpot> _calorieSpots = [];
  List<String> _calorieLabels = [];
  double _calorieMaxDays = 1;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _sugarMin = prefs.getDouble('min_sugar') ?? 4.0;
        _sugarMax = prefs.getDouble('max_sugar') ?? 7.0;
        _calorieMin = prefs.getDouble('calorie_min') ?? 1500.0;
        _calorieMax = prefs.getDouble('calorie_max') ?? 2500.0;
      });
    } catch (_) {}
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
      _loadSummary();
    }
  }

  Future<void> _loadSummary() async {
    await _loadSettings();
    setState(() => _isLoading = true);
    final start = _range.start;
    final end = _range.end;
    List<SugarRecord> sugarRecords = [];
    try {
      final all = await _db.getSugarRecords();
      sugarRecords = all
          .where((r) => !r.dateTime.isBefore(start) && !r.dateTime.isAfter(end))
          .toList();
    } catch (e) {
      print('[Summary] Ошибка загрузки сахара: $e');
    }
    List<MealEntry> meals = [];
    try {
      final all = await _db.getAllMealEntries();
      meals = all
          .where((m) => !m.dateTime.isBefore(start) && !m.dateTime.isAfter(end))
          .toList();
    } catch (e) {
      print('[Summary] Ошибка загрузки питания: $e');
    }
    double avgSugar = 0, minSugar = 0, maxSugar = 0;
    int sugarInNormal = 0;
    if (sugarRecords.isNotEmpty) {
      final values = sugarRecords.map((r) => r.value).toList();
      avgSugar = values.reduce((a, b) => a + b) / values.length;
      minSugar = values.reduce((a, b) => a < b ? a : b);
      maxSugar = values.reduce((a, b) => a > b ? a : b);
      sugarInNormal = values.where((v) => v >= _sugarMin && v <= _sugarMax).length;
    }
    final mealsByDay = <String, List<MealEntry>>{};
    for (final meal in meals) {
      final key =
          '${meal.dateTime.year}-${meal.dateTime.month.toString().padLeft(2, '0')}-${meal.dateTime.day.toString().padLeft(2, '0')}';
      mealsByDay.putIfAbsent(key, () => []).add(meal);
    }
    double totalCalories = 0, totalProteins = 0, totalFats = 0, totalCarbs = 0;
    int daysWithinGoal = 0;
    final calorieByDay = <String, double>{};
    for (final entry in mealsByDay.entries) {
      final dayCalories =
          entry.value.fold(0.0, (sum, meal) => sum + meal.totalCalories);
      final dayProteins =
          entry.value.fold(0.0, (sum, meal) => sum + meal.totalProteins);
      final dayFats = entry.value.fold(0.0, (sum, meal) => sum + meal.totalFats);
      final dayCarbs = entry.value.fold(0.0, (sum, meal) => sum + meal.totalCarbs);
      calorieByDay[entry.key] = dayCalories;
      totalCalories += dayCalories;
      totalProteins += dayProteins;
      totalFats += dayFats;
      totalCarbs += dayCarbs;
      if (dayCalories >= _calorieMin && dayCalories <= _calorieMax) daysWithinGoal++;
    }
    final daysWithMeals = mealsByDay.length;
    final avgCalories = daysWithMeals > 0 ? (totalCalories / daysWithMeals).toDouble() : 0.0;
    final avgProteins = daysWithMeals > 0 ? (totalProteins / daysWithMeals).toDouble() : 0.0;
    final avgFats = daysWithMeals > 0 ? (totalFats / daysWithMeals).toDouble() : 0.0;
    final avgCarbs = daysWithMeals > 0 ? (totalCarbs / daysWithMeals).toDouble() : 0.0;
    final periodDays =
        end.difference(start).inDays <= 0 ? 1.0 : end.difference(start).inDays.toDouble();
    final sortedDays = calorieByDay.keys.toList()..sort();
    final spots = <FlSpot>[];
    final labels = <String>[];
    for (final key in sortedDays) {
      final parts = key.split('-');
      final date = DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
      final x = date.difference(start).inDays.toDouble();
      spots.add(FlSpot(x, calorieByDay[key]!));
      labels.add('${date.day}.${date.month.toString().padLeft(2, '0')}');
    }
    if (mounted) {
      setState(() {
        _sugarRecords = sugarRecords;
        _avgSugar = avgSugar;
        _minSugar = minSugar;
        _maxSugar = maxSugar;
        _sugarInNormal = sugarInNormal;
        _sugarTotal = sugarRecords.length;
        _avgCalories = avgCalories;
        _avgProteins = avgProteins;
        _avgFats = avgFats;
        _avgCarbs = avgCarbs;
        _daysWithMeals = daysWithMeals;
        _daysWithinCalorieGoal = daysWithinGoal;
        _calorieSpots = spots;
        _calorieLabels = labels;
        _calorieMaxDays = periodDays;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Сводка'),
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
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadSummary,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_sugarRecords.isNotEmpty) ...[
                    Text('Сахар',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildSugarStatsCard(theme),
                    const SizedBox(height: 16),
                    SugarGraph(
                      records: _sugarRecords,
                      minRange: _sugarMin,
                      maxRange: _sugarMax,
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (_daysWithMeals > 0) ...[
                    Text('Питание',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _buildNutritionStatsCard(theme),
                    const SizedBox(height: 16),
                    _buildCalorieGraph(theme),
                    const SizedBox(height: 24),
                  ],
                  if (_sugarRecords.isEmpty && _daysWithMeals == 0)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 80),
                        child: Column(
                          children: [
                            Icon(Icons.analytics,
                                size: 64, color: theme.disabledColor),
                            const SizedBox(height: 16),
                            const Text('Нет данных за выбранный период'),
                            const SizedBox(height: 8),
                            Text('Добавьте записи о сахаре и питании',
                                style: TextStyle(color: theme.disabledColor)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildSugarStatsCard(ThemeData theme) {
    final normalPercent =
        _sugarTotal > 0 ? (_sugarInNormal / _sugarTotal * 100).round() : 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Среднее', style: TextStyle(color: Colors.grey.shade600)),
                Text(_avgSugar.toStringAsFixed(1),
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: _getSugarColor(_avgSugar))),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _statColumn('Мин', _minSugar.toStringAsFixed(1), Colors.blue),
                _statColumn('Макс', _maxSugar.toStringAsFixed(1), Colors.orange),
                _statColumn('В норме', '$normalPercent%', Colors.green),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '$_sugarInNormal из $_sugarTotal измерений в диапазоне ${_sugarMin.toStringAsFixed(1)}–${_sugarMax.toStringAsFixed(1)}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNutritionStatsCard(ThemeData theme) {
    final goalPercent = _daysWithMeals > 0
        ? (_daysWithinCalorieGoal / _daysWithMeals * 100).round()
        : 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Среднее в день',
                    style: TextStyle(color: Colors.grey.shade600)),
                Text('${_avgCalories.round()}',
                    style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _statColumn('Белки', _avgProteins.toStringAsFixed(1), Colors.red),
                _statColumn('Жиры', _avgFats.toStringAsFixed(1), Colors.blue),
                _statColumn('Углеводы', _avgCarbs.toStringAsFixed(1),
                    Colors.brown),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Дней с записями',
                    style: TextStyle(color: Colors.grey.shade600)),
                Text('$_daysWithMeals',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Дней в цели (${_calorieMin.round()}–${_calorieMax.round()} ккал)',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
                Text('$goalPercent%',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: goalPercent >= 70 ? Colors.green : Colors.orange)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalorieGraph(ThemeData theme) {
    if (_calorieSpots.isEmpty) return const SizedBox.shrink();
    final yValues = _calorieSpots.map((s) => s.y).toList();
    final yMax = yValues.reduce((a, b) => a > b ? a : b);
    final maxY = (yMax * 1.15).ceilToDouble();
    final xInterval =
        (_calorieMaxDays / 6).ceilToDouble().clamp(1.0, double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Калории по дням', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SizedBox(
          height: 200,
          child: LineChart(
            LineChartData(
              gridData: FlGridData(
                  show: true,
                  drawHorizontalLine: true,
                  drawVerticalLine: false),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    getTitlesWidget: (value, meta) => Text(
                      value.round().toString(),
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 30,
                    interval: xInterval,
                    getTitlesWidget: (value, meta) {
                      final date =
                          _range.start.add(Duration(days: value.round()));
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('${date.day}.${date.month}',
                            style: const TextStyle(fontSize: 9)),
                      );
                    },
                  ),
                ),
                topTitles:
                    AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles:
                    AxisTitles(sideTitles: SideTitles(showTitles: false)),
              ),
              borderData: FlBorderData(show: false),
              minX: 0,
              maxX: _calorieMaxDays,
              minY: 0,
              maxY: maxY,
              lineBarsData: [
                LineChartBarData(
                  spots: _calorieSpots,
                  isCurved: true,
                  color: Colors.orange,
                  barWidth: 2,
                  isStrokeCapRound: true,
                  dotData: FlDotData(show: _calorieSpots.length < 30),
                  belowBarData: BarAreaData(
                      show: true, color: Colors.orange.withOpacity(0.1)),
                ),
              ],
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipItems: (touchedSpots) => touchedSpots
                      .map((spot) => LineTooltipItem(
                            '${spot.y.round()} ккал',
                            const TextStyle(
                                color: Colors.white, fontSize: 12),
                          ))
                      .toList(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _statColumn(String label, String value, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }

  Color _getSugarColor(double value) {
    if (value < _sugarMin) return Colors.blue;
    if (value > _sugarMax) return Colors.red;
    return Colors.green;
  }
}
