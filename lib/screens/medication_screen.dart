import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/medication_entry.dart';
import '../database/database_helper.dart';
import 'add_medication_screen.dart';

class MedicationScreen extends StatefulWidget {
  const MedicationScreen({super.key});

  @override
  State<MedicationScreen> createState() => _MedicationScreenState();
}

class _MedicationScreenState extends State<MedicationScreen> {
  final DatabaseHelper _db = DatabaseHelper.instance;
  List<MedicationEntry> _allEntries = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final entries = await _db.getAllMedicationEntries();
      if (mounted) {
        setState(() {
          _allEntries = entries;
          _isLoading = false;
        });
      }
    } catch (e) {
      print('[MedicationScreen] ОШИБКА: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List<MedicationEntry> _entriesOn(DateTime date) {
    final key = _dateKey(date);
    return _allEntries.where((e) => _dateKey(e.dateTime) == key).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final dateSet = <String>{};
    for (final e in _allEntries) dateSet.add(_dateKey(e.dateTime));
    final sortedDates = dateSet.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Лекарства'),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addMedication(context),
        child: const Icon(Icons.add),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: sortedDates.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 40),
                            child: Column(
                              children: [
                                Icon(Icons.medication, size: 48, color: theme.disabledColor),
                                const SizedBox(height: 16),
                                const Text('Нет записей'),
                                const SizedBox(height: 8),
                                Text('Нажмите + чтобы добавить',
                                    style: TextStyle(color: theme.disabledColor)),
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
                        final date = DateTime(
                            int.parse(parts[0]),
                            int.parse(parts[1]),
                            int.parse(parts[2]));
                        final entries = _entriesOn(date);
                        final isToday = key == _dateKey(today);

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                isToday
                                    ? 'Сегодня ${DateFormat('dd.MM.yyyy').format(date)}'
                                    : DateFormat('dd.MM.yyyy EEEE', 'ru').format(date),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isToday ? theme.colorScheme.primary : null,
                                ),
                              ),
                            ),
                            ...entries.map((e) => _buildMedicationCard(theme, e)),
                            const SizedBox(height: 16),
                          ],
                        );
                      },
                    ),
            ),
    );
  }

  Widget _buildMedicationCard(ThemeData theme, MedicationEntry entry) {
    final time = DateFormat('HH:mm').format(entry.dateTime);
    final items = entry.items;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => _editMedication(entry),
        onLongPress: () => _duplicateToNewForm(entry),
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
                      color: Colors.blue.shade400,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      time,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: () => _deleteMedication(entry),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (items.isEmpty)
                Text('Нет лекарств', style: TextStyle(color: Colors.grey.shade600, fontSize: 13))
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ...items.map((item) => Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '• ${item.productName} — ${item.amount} ${item.unit}'
                            '${(item.dosage != null && item.dosage!.isNotEmpty) ? ' · ${item.dosage}' : ''}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                          ),
                        )),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _duplicateToNewForm(MedicationEntry entry) async {
    final draftEntry = MedicationEntry(
      id: null,
      dateTime: DateTime.now(),
      items: entry.items.map((item) => MedicationProductItem(
        productName: item.productName,
        mnn: item.mnn,
        dosageForm: item.dosageForm,
        amount: item.amount,
        unit: item.unit,
        dosage: item.dosage,
      )).toList(),
    );

    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddMedicationScreen(editEntry: draftEntry)),
    );
    if (result == true) _loadData();
  }

  Future<void> _addMedication(BuildContext context) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddMedicationScreen(initialDateTime: DateTime.now())),
    );
    if (result == true) _loadData();
  }

  Future<void> _editMedication(MedicationEntry entry) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddMedicationScreen(editEntry: entry)),
    );
    if (result == true) _loadData();
  }

  Future<void> _deleteMedication(MedicationEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить приём?'),
        content: Text('Удалить приём лекарств от ${DateFormat('dd.MM.yyyy HH:mm').format(entry.dateTime)}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (confirmed == true && entry.id != null) {
      await _db.deleteMedicationEntry(entry.id!);
      _loadData();
    }
  }
}
