import 'package:flutter/material.dart';
import '../services/local_food_service.dart';
import '../utils/app_logger.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  String _status = 'Инициализация...';
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      setState(() => _status = 'Копирование базы продуктов...');
      await AppLogger.log('Splash: старт инициализации');
      final service = LocalFoodService();
      await service.copyDatabaseFromAssets();
      final available = await service.isDbAvailable();
      if (!available) {
        setState(() {
          _status = 'Ошибка: база продуктов не найдена в APK';
          _error = true;
        });
        await AppLogger.log('Splash: база не скопирована', level: 'ERROR');
        return;
      }
      final size = await service.getDatabaseSizeMb();
      await AppLogger.log('Splash: база готова (${size} МБ)');
      if (!mounted) return;
      setState(() => _status = 'Запуск приложения...');
      await Future.delayed(const Duration(milliseconds: 400));
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/home');
      }
    } catch (e) {
      await AppLogger.log('Splash error: $e', level: 'ERROR');
      if (mounted) {
        setState(() {
          _status = 'Ошибка: $e';
          _error = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _error ? Icons.error_outline : Icons.local_hospital,
                size: 64,
                color: _error
                    ? Colors.red
                    : Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 24),
              Text(
                'Дневник сахара и питания',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              if (!_error)
                const CircularProgressIndicator()
              else
                const Icon(Icons.refresh, size: 32),
              const SizedBox(height: 16),
              Text(
                _status,
                style: TextStyle(
                  color: _error ? Colors.red : Colors.grey.shade600,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              if (_error) ...[
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _error = false;
                      _status = 'Повторная попытка...';
                    });
                    _init();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Повторить'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
