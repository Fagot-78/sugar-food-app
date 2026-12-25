import 'dart:async';
import 'package:flutter/material.dart';
import '../services/local_food_service.dart';
import '../models/medication_entry.dart';

class MedicationSearchDelegate extends SearchDelegate<MedicationSearchResult?> {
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
  Widget buildResults(BuildContext context) => _buildList(context);

  @override
  Widget buildSuggestions(BuildContext context) => _buildList(context);

  Widget _buildList(BuildContext context) {
    if (query.length < 2) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Введите минимум 2 символа'),
        ),
      );
    }
    _debounce?.cancel();
    return FutureBuilder<List<MedicationSearchResult>>(
      future: _localService.searchMedications(query),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Ошибка: ${snapshot.error}'));
        }
        final results = snapshot.data ?? [];
        if (results.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Ничего не найдено'),
            ),
          );
        }
        return ListView.builder(
          itemCount: results.length,
          itemBuilder: (context, index) {
            final r = results[index];
            return ListTile(
              title: Text(r.tradeName, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (r.mnn != null && r.mnn!.isNotEmpty)
                    Text('МНН: ${r.mnn}', style: const TextStyle(fontSize: 11)),
                  Row(children: [
                    Expanded(
                      child: Text(
                        r.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: r.parseStatus == 'unparsed'
                              ? Colors.grey.shade600
                              : Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    if (r.rx == 1)
                      const Icon(Icons.receipt_long, size: 14, color: Colors.red),
                    if (r.requiresReconst)
                      const Icon(Icons.water_drop, size: 14, color: Colors.blue),
                  ]),
                ],
              ),
              onTap: () => close(context, r),
            );
          },
        );
      },
    );
  }
}
