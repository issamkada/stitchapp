import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../screens/camera_scanner.dart';
import '../screens/admin_screen.dart';
import '../screens/home_screen.dart';
import '../models/employee.dart';
import '../services/airtable_service.dart';
import '../services/cache_service.dart';
import '../providers/session_provider.dart';
import '../theme/app_theme.dart';

class LoginPage extends StatefulWidget {
  final VoidCallback onToggleTheme;
  const LoginPage({super.key, required this.onToggleTheme});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late AppThemeData _theme;
  bool _isScanning = false;
  String _statusMessage = 'Ready to scan employee badge';
  bool _isLoading = false;
  final _airtable = AirtableService();

  Future<bool> _showEmployeePasswordDialog(Employee employee) async {
    if (employee.password.isEmpty) {
      return true;
    }

    final ctrl = TextEditingController();
    final focusNode = FocusNode();
    var obscure = true;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black87,
      builder: (ctx) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!focusNode.hasFocus) {
            focusNode.requestFocus();
          }
          SystemChannels.textInput.invokeMethod<void>('TextInput.show');
        });

        return StatefulBuilder(
          builder: (ctx, setStateDialog) => AlertDialog(
            title: const Text('Mot de Passe'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(employee.name),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  focusNode: focusNode,
                  autofocus: true,
                  keyboardType: TextInputType.visiblePassword,
                  obscureText: obscure,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => Navigator.of(ctx)
                      .pop(ctrl.text.trim() == employee.password.trim()),
                  decoration: InputDecoration(
                    hintText: 'Entrez votre mot de passe',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setStateDialog(() => obscure = !obscure),
                      icon: Icon(
                        obscure
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('ANNULER'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx)
                    .pop(ctrl.text.trim() == employee.password.trim()),
                child: const Text('VALIDER'),
              ),
            ],
          ),
        );
      },
    );

    ctrl.dispose();
    focusNode.dispose();
    return result ?? false;
  }

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    try {
      // Load cache from disk
      await CacheService.instance.loadFromDisk();
      
      // Request camera permission
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (mounted) {
          setState(() => _statusMessage = 'Camera permission denied');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Initialization error');
      }
    }
  }

  Future<void> _scanBadge() async {
    final cameraStatus = await Permission.camera.request();
    if (!cameraStatus.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Camera permission required')),
        );
      }
      return;
    }

    if (!mounted) return;
    setState(() => _isScanning = true);

    final scannedCode = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (ctx) => const CameraScannerPage(),
      ),
    );

    if (!mounted) return;
    setState(() => _isScanning = false);

    if (scannedCode == null || scannedCode.isEmpty) return;

    await _loginEmployee(scannedCode.trim());
  }

  Future<void> _loginEmployee(String badgeCode) async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      // Find employee by scanned barcode
      final employee = await _airtable.findEmployeeByBarcode(badgeCode);
      if (employee == null) {
        throw Exception('Badge not found');
      }

      final passwordOk = await _showEmployeePasswordDialog(employee);
      if (!mounted) return;
      if (!passwordOk) {
        throw Exception('Mot de passe incorrect');
      }

      // Create or fetch EmployeeDay for today
      final today = DateTime.now();
      final employeeDay = await _airtable.getOrCreateEmployeeDay(
        employeeRecordId: employee.recordId,
        date: '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}',
      );

      if (!mounted) return;

      // Login and navigate
      final session = context.read<SessionProvider>();
      session.loginEmployee(employee, employeeDay: employeeDay);

      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (ctx) =>
                HomeScreen(onToggleTheme: widget.onToggleTheme),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Login failed: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _theme = AppTheme.of(context);

    return Scaffold(
      backgroundColor: _theme.bg,
      body: SafeArea(
        child: Stack(
          children: [
            // Main content
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Logo / Title
                    Text(
                      'Stitch Production',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: _theme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Employee Login',
                      style: TextStyle(
                        fontSize: 16,
                        color: _theme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 48),

                    // Scan button
                    GestureDetector(
                      onTap: _isLoading ? null : _scanBadge,
                      child: Container(
                        width: 160,
                        height: 160,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppThemeData.primary,
                          boxShadow: [
                            BoxShadow(
                              color: AppThemeData.primary.withOpacity(0.3),
                              blurRadius: 16,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _isLoading ? null : _scanBadge,
                            customBorder: const CircleBorder(),
                            child: Center(
                              child: _isLoading
                                  ? SizedBox(
                                      width: 48,
                                      height: 48,
                                      child: CircularProgressIndicator(
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                          _theme.surface,
                                        ),
                                        strokeWidth: 3,
                                      ),
                                    )
                                  : Icon(
                                      Icons.badge,
                                      size: 64,
                                      color: _theme.surface,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Status text
                    Text(
                      _statusMessage,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: _theme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 48),

                    // OR divider
                    Row(
                      children: [
                        Expanded(
                          child: Divider(
                            color: _theme.border,
                            thickness: 1,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            'OR',
                            style: TextStyle(
                              color: _theme.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            color: _theme.border,
                            thickness: 1,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Admin button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _isLoading
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (ctx) =>
                                        const AdminConfigPage(),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.settings, size: 20),
                        label: const Text('Admin Configuration'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _theme.cardAlt,
                          foregroundColor: _theme.textPrimary,
                          disabledBackgroundColor: _theme.border,
                          disabledForegroundColor: _theme.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Version info
            Positioned(
              bottom: 16,
              right: 16,
              child: Text(
                'v1.0.0',
                style: TextStyle(
                  fontSize: 10,
                  color: _theme.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
