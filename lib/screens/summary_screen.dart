import 'dart:async';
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
  StreamSubscription<void>? _changesSubscription;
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
  double _avgGn = 0;
  int _daysWithMeals = 0;
  int _daysWithinCalorieGoal = 0;
  double _calorieGoal = 2500;
  double _minCalorieGoal = 1500;
  double _minSugarRange = 4.0;
  double _maxSugarRange = 7.0;
  List<FlSpot> _calorieSpots = [];
  List<FlSpot> _gnSpots = [];
  double _calorieMaxDays = 1;
  double _gnMaxDays = 1;
  final Map<int, double> _hourlySugarAvg = {};
  final Map<int, int> _hourlySugarCount = {};
  double _hourlyYMax = 0;
  final Map<String, double> _contextSugarAvg = {};
  final Map<String, int> _contextSugarCount = {};
  static const List<({String key, String label, Color color})> _contextMeta = [
    (key: 'fasting',     label: 'Натощак',    color: Color(0xFF1E88E5)),
    (key: 'before_meal', label: 'До еды',     color: Color(0xFF43A047)),
    (key: 'after_meal',  label: 'После еды',  color: Color(0xFFFB8C00)),
    (key: 'bedtime',     label: 'Перед сном', color: Color(0xFF8E24AA)),
    (key: 'other',       label: 'Другое',     color: Color(0xFF757575)),
  ];

  @override
  void initState() {
    super.initState();
    _loadSummary();
    _changesSubscription = _db.changes.listen((_) {
      if (mounted) _loadSummary();
    });
  }

  @override
  void dispose() {
    _changesSubscription?.cancel();
    super.dispose();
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

  /// Дневная шкала ГН: ≤80 / 81-119 / ≥120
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

  Future<void> _loadSummary() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      _calorieGoal = prefs.getDouble('calorie_max') ?? 2500.0;
      _minCalorieGoal = prefs.getDouble('calorie_min') ?? 1500.0;
      _minSugarRange = prefs.getDouble('min_sugar') ?? 4.0;
      _maxSugarRange = prefs.getDouble('max_sugar') ?? 7.0;
    } catch (_) {}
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
      sugarInNormal =
          values.where((v) => v >= _minSugarRange && v <= _maxSugarRange).length;
    }
    final hourSums = <int, double>{};
    final hourCounts = <int, int>{};
    for (final r in sugarRecords) {
      final hour = r.dateTime.hour;
      hourSums[hour] = (hourSums[hour] ?? 0) + r.value;
      hourCounts[hour] = (hourCounts[hour] ?? 0) + 1;
    }
    final hourlyAvg = <int, double>{};
    double hourlyYMax = 0;
    for (final entry in hourSums.entries) {
      final avg = entry.value / hourCounts[entry.key]!;
      hourlyAvg[entry.key] = avg;
      if (avg > hourlyYMax) hourlyYMax = avg;
    }
    final contextSums = <String, double>{};
    final contextCounts = <String, int>{};
    for (final r in sugarRecords) {
      final c = r.context.isEmpty ? 'other' : r.context;
      contextSums[c] = (contextSums[c] ?? 0) + r.value;
      contextCounts[c] = (contextCounts[c] ?? 0) + 1;
    }
    final contextAvg = <String, double>{};
    for (final entry in contextSums.entries) {
      contextAvg[entry.key] = entry.value / contextCounts[entry.key]!;
    }
    final mealsByDay = <String, List<MealEntry>>{};
    for (final meal in meals) {
      final key =
          '${meal.dateTime.year}-${meal.dateTime.month.toString().padLeft(2, '0')}-${meal.dateTime.day.toString().padLeft(2, '0')}';
      mealsByDay.putIfAbsent(key, () => []).add(meal);
    }
    double totalCalories = 0, totalProteins = 0, totalFats = 0, totalCarbs = 0, totalGn = 0;
    int daysWithinGoal = 0;
    final calorieByDay = <String, double>{};
    final gnByDay = <String, double>{};
    for (final entry in mealsByDay.entries) {
      final dayCalories =
          entry.value.fold(0.0, (sum, meal) => sum + meal.totalCalories);
      final dayProteins =
          entry.value.fold(0.0, (sum, meal) => sum + meal.totalProteins);
      final dayFats =
          entry.value.fold(0.0, (sum, meal) => sum + meal.totalFats);
      final dayCarbs =
          entry.value.fold(0.0, (sum, meal) => sum + meal.totalCarbs);
      final dayGn =
          entry.value.fold(0.0, (sum, meal) => sum + meal.totalGn);
      calorieByDay[entry.key] = dayCalories;
      gnByDay[entry.key] = dayGn;
      totalCalories += dayCalories;
      totalProteins += dayProteins;
      totalFats += dayFats;
      totalCarbs += dayCarbs;
      totalGn += dayGn;
      if (dayCalories >= _minCalorieGoal && dayCalories <= _calorieGoal) daysWithinGoal++;
    }
    final daysWithMeals = mealsByDay.length;
    final avgCalories =
        daysWithMeals > 0 ? (totalCalories / daysWithMeals) : 0.0;
    final avgProteins =
        daysWithMeals > 0 ? (totalProteins / daysWithMeals) : 0.0;
    final avgFats = daysWithMeals > 0 ? (totalFats / daysWithMeals) : 0.0;
    final avgCarbs = daysWithMeals > 0 ? (totalCarbs / daysWithMeals) : 0.0;
    final avgGn = daysWithMeals > 0 ? (totalGn / daysWithMeals) : 0.0;
    final periodDays = end.difference(start).inDays <= 0
        ? 1.0
        : end.difference(start).inDays.toDouble();
    final sortedDays = calorieByDay.keys.toList()..sort();
    final calorieSpots = <FlSpot>[];
    final gnSpots = <FlSpot>[];
    for (final key in sortedDays) {
      final parts = key.split('-');
      final date =
          DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
      final x = date.difference(start).inDays.toDouble();
      calorieSpots.add(FlSpot(x, calorieByDay[key]!));
      gnSpots.add(FlSpot(x, gnByDay[key]!));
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
        _avgGn = avgGn;
        _daysWithMeals = daysWithMeals;
        _daysWithinCalorieGoal = daysWithinGoal;
        _calorieSpots = calorieSpots;
        _gnSpots = gnSpots;
        _calorieMaxDays = periodDays;
        _gnMaxDays = periodDays;
        _hourlySugarAvg
          ..clear()
          ..addAll(hourlyAvg);
        _hourlySugarCount
          ..clear()
          ..addAll(hourCounts);
        _hourlyYMax = hourlyYMax;
        _contextSugarAvg
          ..clear()
          ..addAll(contextAvg);
        _contextSugarCount
          ..clear()
          ..addAll(contextCounts);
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
                        minRange: _minSugarRange,
                        maxRange: _maxSugarRange),
                    const SizedBox(height: 24),
                    _buildHourlySugarGraph(theme),
                    const SizedBox(height: 24),
                    _buildContextSugarChart(theme),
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
                    _buildGnGraph(theme),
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

  Widget _buildHourlySugarGraph(ThemeData theme) {
    if (_hourlySugarAvg.isEmpty) return const SizedBox.shrink();
    final spots = <FlSpot>[];
    for (int h = 0; h < 24; h++) {
      if (_hourlySugarAvg.containsKey(h)) {
        spots.add(FlSpot(h.toDouble(), _hourlySugarAvg[h]!));
      }
    }
    double yMin = _hourlySugarAvg.values.reduce((a, b) => a < b ? a : b);
    double yMax = _hourlySugarAvg.values.reduce((a, b) => a > b ? a : b);
    if (yMin > _minSugarRange) yMin = _minSugarRange;
    if (yMax < _maxSugarRange) yMax = _maxSugarRange;
    final yPad = ((yMax - yMin).abs() < 1 ? 1.0 : (yMax - yMin) * 0.2);
    yMin = (yMin - yPad).clamp(0.0, double.infinity);
    yMax = yMax + yPad;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Сахар по часам суток', style: theme.textTheme.titleMedium),
            const SizedBox(width: 8),
            Icon(Icons.schedule, size: 18, color: Colors.grey.shade600),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Среднее значение сахара в каждый час за выбранный период',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 220,
          child: LineChart(
            LineChartData(
              gridData: FlGridData(
                show: true,
                drawHorizontalLine: true,
                drawVerticalLine: true,
                verticalInterval: 3,
              ),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    getTitlesWidget: (value, meta) => Text(
                      value.toStringAsFixed(1),
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 30,
                    interval: 3,
                    getTitlesWidget: (value, meta) {
                      final hour = value.round();
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${hour.toString().padLeft(2, '0')}:00',
                          style: const TextStyle(fontSize: 9),
                        ),
                      );
                    },
                  ),
                ),
                topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              ),
              borderData: FlBorderData(show: false),
              minX: 0,
              maxX: 23,
              minY: yMin,
              maxY: yMax,
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipItems: (touchedSpots) => touchedSpots
                      .map((spot) {
                        final hour = spot.x.round();
                        final avg = spot.y;
                        final count = _hourlySugarCount[hour] ?? 0;
                        return LineTooltipItem(
                          '${hour.toString().padLeft(2, '0')}:00\n'
                          'Среднее: ${avg.toStringAsFixed(2)}\n'
                          'Записей: $count',
                          const TextStyle(color: Colors.white, fontSize: 12),
                        );
                      })
                      .toList(),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  curveSmoothness: 0.25,
                  color: Colors.purple.shade600,
                  barWidth: 3,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: true,
                    getDotPainter: (spot, percent, barData, index) {
                      final v = spot.y;
                      final isNormal = v >= _minSugarRange && v <= _maxSugarRange;
                      return FlDotCirclePainter(
                        radius: 4,
                        color: isNormal ? Colors.green : Colors.red,
                        strokeWidth: 1,
                        strokeColor: Colors.white,
                      );
                    },
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    color: Colors.purple.withOpacity(0.08),
                  ),
                ),
              ],
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: _minSugarRange,
                    color: Colors.green.withOpacity(0.6),
                    strokeWidth: 1,
                    dashArray: [6, 4],
                  ),
                  HorizontalLine(
                    y: _maxSugarRange,
                    color: Colors.red.withOpacity(0.6),
                    strokeWidth: 1,
                    dashArray: [6, 4],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContextSugarChart(ThemeData theme) {
    final presentContexts = _contextMeta
        .where((m) => _contextSugarAvg.containsKey(m.key))
        .toList();
    if (presentContexts.isEmpty) return const SizedBox.shrink();
    final barGroups = <BarChartGroupData>[];
    for (int i = 0; i < presentContexts.length; i++) {
      final meta = presentContexts[i];
      final avg = _contextSugarAvg[meta.key]!;
      barGroups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: avg,
              color: meta.color,
              width: 28,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(6),
              ),
            ),
          ],
        ),
      );
    }
    final maxYValue = presentContexts
        .map((m) => _contextSugarAvg[m.key]!)
        .reduce((a, b) => a > b ? a : b);
    final chartMaxY = (maxYValue * 1.25).clamp(8.0, double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Сахар по типу замера', style: theme.textTheme.titleMedium),
            const SizedBox(width: 8),
            Icon(Icons.bar_chart, size: 18, color: Colors.grey.shade600),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Среднее значение сахара в зависимости от контекста измерения',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 260,
          child: BarChart(
            BarChartData(
              alignment: BarChartAlignment.spaceAround,
              maxY: chartMaxY,
              minY: 0,
              barGroups: barGroups,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: 1,
                getDrawingHorizontalLine: (value) => FlLine(
                  color: Colors.grey.shade200,
                  strokeWidth: 1,
                ),
              ),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      if (value == 0) return const Text('');
                      return Text(
                        value.toStringAsFixed(0),
                        style: const TextStyle(fontSize: 10),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 36,
                    getTitlesWidget: (value, meta) {
                      final idx = value.round();
                      if (idx < 0 || idx >= presentContexts.length) {
                        return const Text('');
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          presentContexts[idx].label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: presentContexts[idx].color,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      );
                    },
                  ),
                ),
                topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              ),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    final meta = presentContexts[group.x];
                    final avg = _contextSugarAvg[meta.key]!;
                    final count = _contextSugarCount[meta.key]!;
                    return BarTooltipItem(
                      '${meta.label}\n'
                      'Среднее: ${avg.toStringAsFixed(2)} ммоль/л\n'
                      'Замеров: $count',
                      TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: presentContexts
              .map((m) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: m.color,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        m.label,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ))
              .toList(),
        ),
      ],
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
                      color: _getSugarColor(_avgSugar),
                    )),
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
              '$_sugarInNormal из $_sugarTotal измерений в диапазоне ${_minSugarRange.toStringAsFixed(1)}–${_maxSugarRange.toStringAsFixed(1)}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          ],
        ),
      ),
    );
  }

  Widget _buildNutritionStatsCard(ThemeData theme) {
    final goalPercent = _daysWithMeals > 0
        ? (_daysWithinCalorieGoal / _daysWithMeals * 100).round()
        : 0;
    final gnColor = _gnDayColor(_avgGn);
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
                _statColumn('Углеводы', _avgCarbs.toStringAsFixed(1), Colors.brown),
                _statColumn('ГН', _avgGn.toStringAsFixed(0), gnColor,
                    subtitle: _gnDayLabel(_avgGn)),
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
                    'Дней в цели (${_minCalorieGoal.round()}–${_calorieGoal.round()} ккал)',
                    style: TextStyle(color: Colors.grey.shade600)),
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
                    getTitlesWidget: (value, meta) =>
                        Text(value.round().toString(),
                            style: const TextStyle(fontSize: 10)),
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
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: _minCalorieGoal,
                    color: Colors.green.withOpacity(0.6),
                    strokeWidth: 1,
                    dashArray: [6, 4],
                    label: HorizontalLineLabel(
                      show: true,
                      alignment: Alignment.topRight,
                      style: const TextStyle(
                          fontSize: 9, color: Colors.green),
                      labelResolver: (_) => '${_minCalorieGoal.round()}',
                    ),
                  ),
                  HorizontalLine(
                    y: _calorieGoal,
                    color: Colors.red.withOpacity(0.6),
                    strokeWidth: 1,
                    dashArray: [6, 4],
                    label: HorizontalLineLabel(
                      show: true,
                      alignment: Alignment.topRight,
                      style: const TextStyle(fontSize: 9, color: Colors.red),
                      labelResolver: (_) => '${_calorieGoal.round()}',
                    ),
                  ),
                ],
              ),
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

  /// График ГН по дням — дневная шкала (≤80 / 81-119 / ≥120)
  Widget _buildGnGraph(ThemeData theme) {
    if (_gnSpots.isEmpty) return const SizedBox.shrink();
    final yValues = _gnSpots.map((s) => s.y).toList();
    final yMax = yValues.reduce((a, b) => a > b ? a : b);
    final maxY = (yMax * 1.15).clamp(20.0, double.infinity);
    final xInterval =
        (_gnMaxDays / 6).ceilToDouble().clamp(1.0, double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Гликемическая нагрузка по дням',
                style: theme.textTheme.titleMedium),
            const SizedBox(width: 8),
            Icon(Icons.monitor_heart, size: 18, color: Colors.grey.shade600),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Суммарная ГН приёма пищи за день. Цвет точки: 🟢 ≤80 · 🟡 81–119 · 🔴 ≥120',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 12),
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
                    getTitlesWidget: (value, meta) =>
                        Text(value.round().toString(),
                            style: const TextStyle(fontSize: 10)),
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
              maxX: _gnMaxDays,
              minY: 0,
              maxY: maxY,
              lineBarsData: [
                LineChartBarData(
                  spots: _gnSpots,
                  isCurved: true,
                  color: Colors.teal.shade700,
                  barWidth: 2,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: true,
                    getDotPainter: (spot, percent, barData, index) {
                      final v = spot.y;
                      return FlDotCirclePainter(
                        radius: 5,
                        color: _gnDayColor(v),
                        strokeWidth: 1.5,
                        strokeColor: Colors.white,
                      );
                    },
                  ),
                  belowBarData: BarAreaData(
                      show: true, color: Colors.teal.withOpacity(0.08)),
                ),
              ],
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipItems: (touchedSpots) => touchedSpots
                      .map((spot) {
                        final v = spot.y;
                        final label = _gnDayLabel(v);
                        return LineTooltipItem(
                          'ГН: ${v.toStringAsFixed(0)} ($label)',
                          TextStyle(color: _gnDayColor(v), fontSize: 12, fontWeight: FontWeight.bold),
                        );
                      })
                      .toList(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _statColumn(String label, String value, Color color, {String? subtitle}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        if (subtitle != null)
          Text(subtitle,
              style: TextStyle(fontSize: 9, color: color.withOpacity(0.8))),
      ],
    );
  }

  Color _getSugarColor(double value) {
    if (value < _minSugarRange) return Colors.blue;
    if (value > _maxSugarRange) return Colors.red;
    return Colors.green;
  }
}
