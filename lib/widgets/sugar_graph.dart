import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../models/sugar_record.dart';

class SugarGraph extends StatelessWidget {
  final List<SugarRecord> records;
  final double? minRange;
  final double? maxRange;

  const SugarGraph({
    super.key,
    required this.records,
    this.minRange,
    this.maxRange,
  });

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Нет данных для отображения графика'),
        ),
      );
    }

    // Сортируем хронологически
    final sorted = [...records]..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    
    // X = временная метка в миллисекундах от первой записи
    final first = sorted.first.dateTime;
    final last = sorted.last.dateTime;
    final spanMs = last.difference(first).inMilliseconds;
    final spanDays = spanMs / (1000 * 60 * 60 * 24);
    
    // Если все записи в один день, растягиваем на 1 день для отображения
    final maxDays = spanDays <= 0 ? 1.0 : spanDays;

    double xOf(DateTime d) => 
        d.difference(first).inMilliseconds / (1000 * 60 * 60 * 24);

    // Каждая запись = отдельная точка
    final spots = sorted.map((r) => FlSpot(xOf(r.dateTime), r.value)).toList();

    // Авто-масштаб Y
    final values = sorted.map((r) => r.value).toList();
    final vMin = values.reduce((a, b) => a < b ? a : b);
    final vMax = values.reduce((a, b) => a > b ? a : b);
    final pad = ((vMax - vMin).abs() < 1 ? 1.0 : (vMax - vMin) * 0.15);
    final minY = minRange ?? (vMin - pad).floorToDouble();
    final maxY = maxRange ?? (vMax + pad).ceilToDouble();

    // Интервал подписей оси X
    final xInterval = maxDays / 6;

    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('График уровня сахара', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SizedBox(
          height: 220,
          child: LineChart(
            LineChartData(
              gridData: FlGridData(
                show: true,
                drawHorizontalLine: true,
                drawVerticalLine: false,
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
                    interval: xInterval,
                    getTitlesWidget: (value, meta) {
                      final date = first.add(Duration(milliseconds: (value * 1000 * 60 * 60 * 24).toInt()));
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${date.day}/${date.month}',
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
              maxX: maxDays,
              minY: minY,
              maxY: maxY,
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: false, // Прямые линии между точками (не сглаживать)
                  color: theme.colorScheme.primary,
                  barWidth: 2,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: true, // Показываем все точки
                    getDotPainter: (spot, percent, barData, index) {
                      final record = sorted[index];
                      final isNormal = record.value >= 4.0 && record.value <= 7.0;
                      return FlDotCirclePainter(
                        radius: 4,
                        color: isNormal ? Colors.green : Colors.red,
                        strokeWidth: 1,
                        strokeColor: Colors.white,
                      );
                    },
                  ),
                  belowBarData: BarAreaData(show: false),
                ),
              ],
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
                    final record = sorted[spot.spotIndex];
                    final time = '${record.dateTime.hour}:${record.dateTime.minute.toString().padLeft(2, '0')}';
                    final context = _contextLabel(record.context);
                    return LineTooltipItem(
                      '${record.value.toStringAsFixed(1)} ${record.unit}\n'
                      '${record.dateTime.day}.${record.dateTime.month} $time\n'
                      '$context',
                      const TextStyle(color: Colors.white, fontSize: 12),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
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
}
