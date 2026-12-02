import 'package:flutter/material.dart';
import '../database/database_helper.dart';

class DiagnosticsScreen extends StatelessWidget {
  const DiagnosticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Диагностика')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _loadDiagnostics(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Ошибка: ${snapshot.error}'));
          }
          final data = snapshot.data!;
          final recent = data['recent'] as List<Map<String, dynamic>>;
          final popular = data['popular'] as List<Map<String, dynamic>>;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildRow('Таблица product_usage',
                  '${recent.length + popular.length} записей (уникальных)'),
              const SizedBox(height: 16),
              Text('Последние:',
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              ...recent.map((item) => ListTile(
                    title: Text(item['product_name'] as String),
                    subtitle: Text(
                      'Использований: ${item['use_count']}, '
                      'Ккал: ${item['kcal'] ?? 'нет'}, '
                      'Последний: ${item['last_used_at']}',
                    ),
                  )),
              const SizedBox(height: 16),
              Text('Популярные:',
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              ...popular.map((item) => ListTile(
                    title: Text(item['product_name'] as String),
                    subtitle: Text(
                      'Использований: ${item['use_count']}, '
                      'Ккал: ${item['kcal'] ?? 'нет'}',
                    ),
                  )),
            ],
          );
        },
      ),
    );
  }

  Future<Map<String, dynamic>> _loadDiagnostics() async {
    final db = DatabaseHelper.instance;
    final recent = await db.getRecentProducts(limit: 10);
    final popular = await db.getPopularProducts(limit: 10);
    return {
      'recent': recent,
      'popular': popular,
    };
  }

  Widget _buildRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(value),
      ],
    );
  }
}
