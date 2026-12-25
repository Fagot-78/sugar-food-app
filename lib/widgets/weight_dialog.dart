import 'package:flutter/material.dart';

class WeightDialogWithUnits extends StatefulWidget {
  final String productName;
  final List<Map<String, dynamic>> units;
  final double initialGrams;

  const WeightDialogWithUnits({
    super.key,
    required this.productName,
    required this.units,
    this.initialGrams = 100.0,
  });

  @override
  State<WeightDialogWithUnits> createState() => _WeightDialogWithUnitsState();
}

class _WeightDialogWithUnitsState extends State<WeightDialogWithUnits> {
  late final Map<String, dynamic> _base;
  late final List<Map<String, dynamic>> _availableUnits;
  late final List<double?> _gramsPerUnit;

  int _selected = 0;
  double _current = 0;
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    _base = widget.units.firstWhere(
      (u) => (u['idx'] as int?) == 0,
      orElse: () => widget.units.isNotEmpty
          ? widget.units.first
          : {
              'name': 'грамм',
              'cals': 0.0,
              'prot': 0.0,
              'fats': 0.0,
              'carb': 0.0,
              'idx': 0,
              'unit_type': 'per_gram',
            },
    );

    _availableUnits = [];
    _gramsPerUnit = [];

    _availableUnits.add(_base);
    _gramsPerUnit.add(1.0);

    for (final u in widget.units) {
      if ((u['idx'] as int?) == 0) continue;
      if ((u['unit_type'] ?? '') != 'absolute') continue;
      final g = _computeGramsPerUnit(u);
      if (g != null && g > 0) {
        _availableUnits.add(u);
        _gramsPerUnit.add(g);
      }
    }

    // Если есть абсолютные единицы, выбираем первую и устанавливаем 1
    if (_availableUnits.length > 1) {
      _selected = 1;
      _current = 1.0;
    } else {
      _current = widget.initialGrams;
    }

    _c = TextEditingController(text: _formatValue(_current));
    _c.addListener(() {
      final v = double.tryParse(_c.text.replaceAll(',', '.'));
      if (v != null && v >= 0) _current = v;
    });
  }

  double? _computeGramsPerUnit(Map<String, dynamic> unit) {
    final candidates = <(dynamic, dynamic)>[
      (unit['carb'], _base['carb']),
      (unit['prot'], _base['prot']),
      (unit['fats'], _base['fats']),
    ];
    for (final (perUnit, per100) in candidates) {
      final pu = (perUnit as num?)?.toDouble() ?? 0;
      final p100 = (per100 as num?)?.toDouble() ?? 0;
      if (pu > 0 && p100 > 0) {
        return pu / p100 * 100;
      }
    }
    return null;
  }

  bool get _isAbsolute =>
      (_availableUnits[_selected]['unit_type'] ?? '') == 'absolute';
  double? get _gPerUnit => _gramsPerUnit[_selected];
  String get _unitName =>
      (_availableUnits[_selected]['name'] ?? 'грамм').toString();

  double get _grams => _isAbsolute ? _current * (_gPerUnit ?? 1) : _current;

  double get _mainStep => _isAbsolute ? 1.0 : 100.0;
  double get _quickStep => _isAbsolute ? 0.5 : 50.0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _selectUnit(int index) {
    final grams = _grams;
    setState(() {
      _selected = index;
      // Если переключаемся на абсолютную единицу и текущее значение было в граммах (не изменено пользователем),
      // устанавливаем 1. Иначе пересчитываем.
      if (_isAbsolute && _current == widget.initialGrams) {
        _current = 1.0;
      } else {
        _current = _isAbsolute ? grams / (_gPerUnit ?? 1) : grams;
      }
      _c.text = _formatValue(_current);
    });
  }

  void _adjust(double delta) {
    final newValue = (_current + delta).clamp(0.0, 99999.0);
    setState(() {
      _current = newValue;
      _c.text = _formatValue(newValue);
    });
  }

  String _formatValue(double v) {
    if (_isAbsolute) {
      final rounded = v.roundToDouble();
      if ((v - rounded).abs() < 0.001) {
        return rounded.toStringAsFixed(0);
      }
      return v.toStringAsFixed(1);
    }
    return v.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final hasMultipleUnits = _availableUnits.length > 1;
    final gPerUnit = _gPerUnit ?? 0;

    return AlertDialog(
      title: Text(widget.productName, textAlign: TextAlign.center),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasMultipleUnits) ...[
            DropdownButtonFormField<int>(
              value: _selected,
              decoration: const InputDecoration(
                labelText: 'Единица измерения',
                border: OutlineInputBorder(),
              ),
              items: List.generate(_availableUnits.length, (i) {
                final u = _availableUnits[i];
                final name = (u['name'] ?? 'грамм').toString();
                final isAbs = (u['unit_type'] ?? '') == 'absolute';
                final gp = _gramsPerUnit[i];
                return DropdownMenuItem<int>(
                  value: i,
                  child: Text(isAbs && gp != null
                      ? '$name (≈ ${gp.toStringAsFixed(1)} г)'
                      : name),
                );
              }),
              onChanged: (v) {
                if (v != null) _selectUnit(v);
              },
            ),
            const SizedBox(height: 16),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Material(
                color: Theme.of(context).colorScheme.primaryContainer,
                shape: const CircleBorder(),
                child: IconButton(
                  icon: const Icon(Icons.remove, size: 28),
                  onPressed: () => _adjust(-_mainStep),
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 140,
                child: TextField(
                  controller: _c,
                  textAlign: TextAlign.center,
                  style:
                      const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Количество',
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Material(
                color: Theme.of(context).colorScheme.primaryContainer,
                shape: const CircleBorder(),
                child: IconButton(
                  icon: const Icon(Icons.add, size: 28),
                  onPressed: () => _adjust(_mainStep),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isAbsolute)
            Text(
              '1 $_unitName ≈ ${gPerUnit.toStringAsFixed(1)} г · всего ≈ ${_grams.toStringAsFixed(0)} г',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () => _adjust(-_quickStep),
                icon: const Icon(Icons.remove, size: 16),
                label: Text(_isAbsolute
                    ? '${_quickStep.toStringAsFixed(1)} $_unitName'
                    : '${_quickStep.round()} г'),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () => _adjust(_quickStep),
                icon: const Icon(Icons.add, size: 16),
                label: Text(_isAbsolute
                    ? '${_quickStep.toStringAsFixed(1)} $_unitName'
                    : '${_quickStep.round()} г'),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: () {
            final v = double.tryParse(_c.text.replaceAll(',', '.'));
            if (v != null && v > 0) {
              Navigator.pop(context, {
                'grams': _grams,
                'unit': _unitName,
                'amount': v,
              });
            }
          },
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}
