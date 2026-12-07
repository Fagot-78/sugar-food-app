import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'screens/sugar_diary_screen.dart';
import 'screens/food_screen.dart';
import 'screens/medication_screen.dart';
import 'screens/summary_screen.dart';
import 'screens/settings_screen.dart';
import 'services/sync_service.dart';
import 'config.dart';
import 'utils/theme_manager.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ru', null);
  await ThemeManager.instance.load();
  runApp(const SugarFoodApp());
}

class SugarFoodApp extends StatelessWidget {
  const SugarFoodApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeManager.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'Дневник сахара и питания',
          debugShowCheckedModeBanner: false,
          themeMode: ThemeManager.instance.themeMode,
          theme: ThemeData(
            colorSchemeSeed: Colors.teal,
            useMaterial3: true,
            brightness: Brightness.light,
          ),
          darkTheme: ThemeData(
            colorSchemeSeed: Colors.teal,
            useMaterial3: true,
            brightness: Brightness.dark,
          ),
          home: const MainTabsScreen(),
        );
      },
    );
  }
}

class MainTabsScreen extends StatefulWidget {
  const MainTabsScreen({super.key});

  @override
  State<MainTabsScreen> createState() => _MainTabsScreenState();
}

class _MainTabsScreenState extends State<MainTabsScreen> {
  int _selectedIndex = 0;
  SyncService? _syncService;

  @override
  void initState() {
    super.initState();
    _initSyncAsync();
  }

  void _initSyncAsync() {
    Future(() async {
      try {
        final syncService = SyncService(
          baseUrl: AppConfig.serverBaseUrl,
          token: AppConfig.syncToken,
        );
        await syncService.startPeriodicSync();
        if (mounted) setState(() => _syncService = syncService);
      } catch (e) {
        print('Ошибка инициализации синхронизации: $e');
      }
    });
  }

  @override
  void dispose() {
    _syncService?.stopSync();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: const [
          SugarDiaryScreen(),
          FoodScreen(),
          MedicationScreen(),
          SummaryScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.monitor_heart_outlined),
            selectedIcon: Icon(Icons.monitor_heart),
            label: 'Сахар',
          ),
          NavigationDestination(
            icon: Icon(Icons.restaurant_outlined),
            selectedIcon: Icon(Icons.restaurant),
            label: 'Питание',
          ),
          NavigationDestination(
            icon: Icon(Icons.medication_outlined),
            selectedIcon: Icon(Icons.medication),
            label: 'Лекарства',
          ),
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today),
            label: 'Сводка',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Настройки',
          ),
        ],
      ),
    );
  }
}
