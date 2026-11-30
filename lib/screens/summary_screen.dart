import 'package:flutter/material.dart';
import '../database/database_helper.dart';
import '../models/sugar_record.dart';

class SummaryScreen extends StatefulWidget {
  const SummaryScreen({super.key});

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<SugarRecord> _records = [];
  double _average = 0;
  double _min = 0;
  double _max = 0;
  int _aboveTarget = 0;
  int _belowTarget = 0;
  int _targetDays = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    setState(() => _isLoading = true);
    final records = await _db.getSugarRecords();
    final today = DateTime.now();
    final filtered = records.where((r) {
      final diff = today.difference(r.dateTime).inDays;
      return diff <= 30;
    }).toList();
    setState(() {
      _records = filtered;
      _isLoading = false;
      _calculateStats();
    });
  }

  void _calculateStats() {
    if (_records.isEmpty) return;
    final values = _records.map((r) => r.value).toList();
    _average = values.reduce((a, b) => a + b) / values.length;
    _min = values.reduce((a, b) => a < b ? a : b);
    _max = values.reduce((a, b) => a > b ? a : b);

    _aboveTarget = values.where((v) => v > 10.0).length;
    _belowTarget = values.where((v) => v < 3.5).length;
    _targetDays = values.where((v) => v >= 3.5 && v <= 10.0).length;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Сводка')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _records.isEmpty
              ? const Center(child: Text('Нет данных'))
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Статистика за 30 дней',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 16),
                      _buildStatRow('Среднее', _average.toStringAsFixed(1)),
                      _buildStatRow('Минимум', _min.toStringAsFixed(1)),
                      _buildStatRow('Максимум', _max.toStringAsFixed(1)),
                      const SizedBox(height: 24),
                      const Text('Целевые показатели',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      _buildTargetStat('В целевом диапазоне', _targetDays,
                          Colors.green),
                      _buildTargetStat(
                          'Выше цели', _aboveTarget, Colors.red),
                      _buildTargetStat(
                          'Ниже цели', _belowTarget, Colors.orange),
                    ],
                  ),
                ),
    );
  }

  Widget _buildStatRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 16)),
          Text(value,
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildTargetStat(String label, int count, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.8),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text('$label: $count', style: const TextStyle(fontSize: 16)),
        ],
      ),
    );
  }
}