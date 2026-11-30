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

    // Сортируем хронологически: старые слева, новые справа
    final sorted = [...records]..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    final first = sorted.first.dateTime;
    final last = sorted.last.dateTime;

    // Ось X в днях от первой записи (time-based => масштабируется)
    final spanDays = last.difference(first).inDays;
    final maxDays = spanDays <= 0 ? 1.0 : spanDays.toDouble();

    double xOf(DateTime d) =>
        d.difference(first).inMilliseconds / (1000 * 60 * 60 * 24);

    final spots = sorted
        .map((r) => FlSpot(xOf(r.dateTime), r.value))
        .toList();

    // Авто-масштаб по Y с запасом
    final values = sorted.map((r) => r.value).toList();
    final vMin = values.reduce((a, b) => a < b ? a : b);
    final vMax = values.reduce((a, b) => a > b ? a : b);
    final pad = ((vMax - vMin).abs() < 1 ? 1.0 : (vMax - vMin) * 0.15);
    final minY = minRange ?? (vMin - pad).floorToDouble();
    final maxY = maxRange ?? (vMax + pad).ceilToDouble();

    // Интервал подписей оси X: ~6 делений, минимум 1 день
    final xInterval = (maxDays / 6).ceilToDouble().clamp(1.0, double.infinity);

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
                      final date = first.add(Duration(days: value.round()));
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
                  isCurved: true,
                  color: theme.colorScheme.primary,
                  barWidth: 2,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: sorted.length < 30,
                    getDotPainter: (spot, percent, barData, index) =>
                        FlDotCirclePainter(
                      radius: 3,
                      color: theme.colorScheme.primary,
                      strokeWidth: 1,
                      strokeColor: theme.colorScheme.surface,
                    ),
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    color: theme.colorScheme.primary.withOpacity(0.1),
                  ),
                ),
              ],
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipItems: (touchedSpots) => touchedSpots.map((spot) {
                    final r = sorted[spot.spotIndex];
                    final time =
                        '${r.dateTime.hour}:${r.dateTime.minute.toString().padLeft(2, '0')}';
                    return LineTooltipItem(
                      '${r.value.toStringAsFixed(1)} ${r.unit}\n'
                      '${r.dateTime.day}.${r.dateTime.month} $time',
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
}
