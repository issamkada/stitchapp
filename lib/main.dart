import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'providers/session_provider.dart';
import 'screens/home_screen.dart';
import 'screens/login_page.dart';
import 'services/airtable_service.dart';
import 'theme/app_theme.dart';
import 'config/airtable_config.dart'; // ← new import

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ── Load all Airtable config from SharedPreferences BEFORE the app starts.
  // This ensures every AirtableConfig getter is ready synchronously
  // throughout the rest of the app lifecycle.
  await AirtableConfig.load();

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  runApp(
    ChangeNotifierProvider(
      create: (_) => SessionProvider(),
      child: const StitchProductionApp(),
    ),
  );
}

class StitchProductionApp extends StatefulWidget {
  const StitchProductionApp({super.key});

  @override
  State<StitchProductionApp> createState() => _StitchProductionAppState();
}

class _StitchProductionAppState extends State<StitchProductionApp> {
  bool _isDark = true;
  final _airtable = AirtableService();

  @override
  void initState() {
    super.initState();
    _initDevice();
  }

  Future<void> _initDevice() async {
    final prefs = await SharedPreferences.getInstance();
    var deviceId = prefs.getString('device_id') ?? '';
    if (deviceId.isEmpty) {
      deviceId = const Uuid().v4();
      await prefs.setString('device_id', deviceId);
    }

    if (!mounted) return;
    final session = context.read<SessionProvider>();

    session.setDevice(deviceId, deviceId.substring(0, 8).toUpperCase());

    try {
      final machine = await _airtable.findMachineByDeviceId(deviceId);
      if (machine != null && mounted) {
        session.setMachineRecord(machine);
        session.setSuccess('Connected · ${machine.name}');
      } else if (mounted) {
        session.setError(
            'Device not registered — add Device ID to Machines table');
      }
    } catch (e) {
      if (mounted) {
        session.setError(e.toString().replaceAll('Exception: ', ''));
      }
    }
  }

  void _toggleTheme() => setState(() => _isDark = !_isDark);

  @override
  Widget build(BuildContext context) {
    final themeData = AppThemeData(_isDark);
    return AppTheme(
      data: themeData,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Stitch Production',
        theme: (_isDark ? ThemeData.dark() : ThemeData.light()).copyWith(
          scaffoldBackgroundColor: themeData.bg,
          colorScheme:
              (_isDark ? const ColorScheme.dark() : const ColorScheme.light())
                  .copyWith(
                      primary: AppThemeData.accent, surface: themeData.surface),
        ),
        home: Consumer<SessionProvider>(
          builder: (context, session, _) {
            if (session.currentEmployee == null) {
              return LoginPage(onToggleTheme: _toggleTheme);
            }
            return HomeScreen(onToggleTheme: _toggleTheme);
          },
        ),
      ),
    );
  }
}
