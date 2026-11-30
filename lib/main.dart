import 'package:flutter/material.dart';
import 'screens/splash_screen.dart';
import 'screens/sugar_diary_screen.dart';
import 'screens/food_screen.dart';
import 'screens/summary_screen.dart';
import 'screens/settings_screen.dart';
import 'services/sync_service.dart';
import 'database/database_helper.dart';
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
      initialRoute: '/',
      routes: {
        '/': (context) => const SplashScreen(),
        '/home': (context) => const MainTabsScreen(),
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
  int _selectedIndex = 2; // Default to summary
  SyncService? _syncService;

  @override
  void initState() {
    super.initState();
    _initSync();
  }

  Future<void> _initSync() async {
    final syncService = SyncService(
      baseUrl: AppConfig.serverBaseUrl,
      token: AppConfig.syncToken,
    );
    await syncService.startPeriodicSync();
    _syncService = syncService;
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
