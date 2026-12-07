import 'dart:async';
import 'package:flutter/material.dart';
import '../services/local_food_service.dart';

class MedicationSearchDelegate extends SearchDelegate<Map<String, dynamic>?> {
  final LocalFoodService _localService = LocalFoodService();
  Timer? _debounce;

  @override
  String get searchFieldLabel => 'Поиск лекарств...';

  @override
  ThemeData appBarTheme(BuildContext context) => Theme.of(context);

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(icon: const Icon(Icons.clear), onPressed: () => query = ''),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, null),
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    return _buildSearchResults(context);
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return _buildSearchResults(context);
  }

  Widget _buildSearchResults(BuildContext context) {
    if (query.length < 2) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Введите минимум 2 символа'),
        ),
      );
    }

    _debounce?.cancel();
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _localService.searchGrlsDrugs(query),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Ошибка: ${snapshot.error}'));
        }
        final drugs = snapshot.data ?? [];
        if (drugs.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Ничего не найдено'),
            ),
          );
        }
        return ListView.builder(
          itemCount: drugs.length,
          itemBuilder: (context, index) {
            final drug = drugs[index];
            return ListTile(
              title: Text(drug['trade_name'] as String? ?? ''),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (drug['mnn'] != null && (drug['mnn'] as String).isNotEmpty)
                    Text('МНН: ${drug['mnn']}', style: const TextStyle(fontSize: 12)),
                  if (drug['dosage_form'] != null && (drug['dosage_form'] as String).isNotEmpty)
                    Text('Форма: ${drug['dosage_form']}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
              onTap: () => close(context, drug),
            );
          },
        );
      },
    );
  }
}
