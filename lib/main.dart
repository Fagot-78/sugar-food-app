import 'package:flutter/material.dart';
import 'screens/sugar_diary_screen.dart';
import 'screens/food_screen.dart';
import 'screens/summary_screen.dart';
import 'screens/settings_screen.dart';
import 'services/sync_service.dart';
import 'config.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SugarFoodApp());
}

class SugarFoodApp extends StatefulWidget {
  const SugarFoodApp({super.key});

  @override
  State<SugarFoodApp> createState() => _SugarFoodAppState();
}

class _SugarFoodAppState extends State<SugarFoodApp> {
  ThemeMode _themeMode = ThemeMode.system;

  void _toggleTheme(bool isDark) {
    setState(() {
      _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Дневник сахара и питания',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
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
  }
}

class MainTabsScreen extends StatefulWidget {
  const MainTabsScreen({super.key});

  @override
  State<MainTabsScreen> createState() => _MainTabsScreenState();
}

class _MainTabsScreenState extends State<MainTabsScreen> {
  int _selectedIndex = 0; // По умолчанию вкладка "Сахар"
  SyncService? _syncService;

  @override
  void initState() {
    super.initState();
    // Запускаем синхронизацию в фоне, не блокируя UI
    _initSyncAsync();
  }

  void _initSyncAsync() {
    // Не используем await — запускаем в фоне
    Future(() async {
      try {
        final syncService = SyncService(
          baseUrl: AppConfig.serverBaseUrl,
          token: AppConfig.syncToken,
        );
        await syncService.startPeriodicSync();
        if (mounted) {
          setState(() {
            _syncService = syncService;
          });
        }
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
          SummaryScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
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
