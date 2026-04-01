import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../config/airtable_config.dart';
import '../models/article.dart';
import '../models/employee.dart';
import '../models/operation.dart';
import '../models/production_log.dart';
import '../providers/session_provider.dart';
import '../services/airtable_service.dart';
import '../services/cache_service.dart';
import '../theme/app_theme.dart';
import 'admin_screen.dart';

class LoginPage extends StatefulWidget {
  final VoidCallback onToggleTheme;

  const LoginPage({super.key, required this.onToggleTheme});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _AdminPasswordPage extends StatefulWidget {
  final String adminPassword;

  const _AdminPasswordPage({required this.adminPassword});

  @override
  State<_AdminPasswordPage> createState() => _AdminPasswordPageState();
}

class _AdminPasswordPageState extends State<_AdminPasswordPage> {
  static const _kBlue = Color(0xFF3A86FF);
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
      _focus.requestFocus();
      await SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_ctrl.text.trim() == widget.adminPassword);
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(context);
    return Scaffold(
      backgroundColor: Colors.black87,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Material(
                color: theme.surface,
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: theme.surface,
                    borderRadius: BorderRadius.circular(24),
                    border:
                        Border.all(color: _kBlue.withOpacity(0.35), width: 1.5),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: _kBlue.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.admin_panel_settings_rounded,
                              color: _kBlue,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Accès Administrateur',
                            style: TextStyle(
                              color: theme.textPrimary,
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Entrez le mot de passe administrateur pour accéder à la configuration.',
                        style: TextStyle(
                          color: theme.textSecondary,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _ctrl,
                        focusNode: _focus,
                        autofocus: true,
                        obscureText: _obscure,
                        keyboardType: TextInputType.visiblePassword,
                        textInputAction: TextInputAction.done,
                        onTap: () => SystemChannels.textInput
                            .invokeMethod<void>('TextInput.show'),
                        onSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Mot de passe admin',
                          prefixIcon: const Icon(Icons.lock_rounded),
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_rounded
                                  : Icons.visibility_off_rounded,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () => Navigator.of(context).pop(false),
                              child: const Text('Annuler'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: _submit,
                              child: const Text('Entrer'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginPageState extends State<LoginPage> with WidgetsBindingObserver {
  static const _kGreen = Color(0xFF27C93F);
  static const _kRed = Color(0xFFFF453A);
  static const _kBlue = Color(0xFF3A86FF);
  static const _kAdminPassword = 'ORS';

  AppThemeData get _theme => AppTheme.of(context);
  Color get _bg => _theme.bg;
  Color get _surface => _theme.surface;
  Color get _card => _theme.card;
  Color get _border => _theme.border;
  Color get _text => _theme.textPrimary;
  Color get _dim => _theme.textSecondary;

  final _airtable = AirtableService();
  final _badgeCtrl = TextEditingController();
  final _badgeFocus = FocusNode();
  final _cameraCtrl = MobileScannerController(
    facing: CameraFacing.back,
    detectionSpeed: DetectionSpeed.normal,
    autoStart: true,
  );

  bool _cameraDetecting = false;
  bool _submitting = false;
  bool _badgeFocusSuspended = false;
  bool _cameraPermissionGranted = false;
  bool _cameraDesiredRunning = true;
  bool _cameraStarted = false;
  Future<void> _cameraOp = Future.value();
  Employee? _employee;
  DateTime? _lastHardwareKeyAt;
  String? _lastCameraCode;
  DateTime? _lastCameraCodeAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _requestCameraPermission();
    _badgeFocus.addListener(() {
      if (!_badgeFocus.hasFocus &&
          mounted &&
          _employee == null &&
          !_badgeFocusSuspended) {
        Future.delayed(const Duration(milliseconds: 80), _focusBadgeInput);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusBadgeInput());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraCtrl.dispose();
    _badgeCtrl.dispose();
    _badgeFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    switch (state) {
      case AppLifecycleState.resumed:
        _cameraDesiredRunning = true;
        unawaited(_startCameraSafely());
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
        _cameraDesiredRunning = false;
        unawaited(_stopCameraSafely());
        break;
      default:
        break;
    }
  }

  Future<void> _requestCameraPermission() async {
    final status = await Permission.camera.status;
    if (status.isGranted) {
      _cameraPermissionGranted = true;
      await _startCameraSafely();
      return;
    }
    final result = await Permission.camera.request();
    _cameraPermissionGranted = result.isGranted;
    if (_cameraPermissionGranted) {
      await _restartCameraSafely();
    }
  }

  void _focusBadgeInput() {
    if (!mounted || _employee != null || _badgeFocusSuspended) return;
    FocusScope.of(context).requestFocus(_badgeFocus);
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  KeyEventResult _onScannerKeyEvent(FocusNode node, KeyEvent event) {
    if (_employee != null || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      final value = _badgeCtrl.text.trim();
      if (value.isNotEmpty) {
        _lookupEmployee(value);
      }
      _badgeCtrl.clear();
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      final text = _badgeCtrl.text;
      if (text.isNotEmpty) {
        _badgeCtrl.text = text.substring(0, text.length - 1);
      }
      return KeyEventResult.handled;
    }

    final char = event.character;
    if (char == null || char.isEmpty) return KeyEventResult.ignored;
    final code = char.codeUnitAt(0);
    if (code < 32 || code == 127) return KeyEventResult.ignored;

    final now = DateTime.now();
    if (_lastHardwareKeyAt != null &&
        now.difference(_lastHardwareKeyAt!).inMilliseconds > 700) {
      _badgeCtrl.clear();
    }
    _lastHardwareKeyAt = now;
    _badgeCtrl.text += char;
    return KeyEventResult.handled;
  }

  Future<void> _onCameraDetect(BarcodeCapture capture) async {
    if (_cameraDetecting || _employee != null) return;
    final values = capture.barcodes
        .map((barcode) => barcode.rawValue?.trim() ?? '')
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (values.isEmpty) return;

    values.sort(_compareBadgeCandidates);
    final code = values.first;

    final now = DateTime.now();
    if (_lastCameraCode == code &&
        _lastCameraCodeAt != null &&
        now.difference(_lastCameraCodeAt!).inMilliseconds < 1800) {
      return;
    }
    _lastCameraCode = code;
    _lastCameraCodeAt = now;

    _cameraDetecting = true;
    try {
      await _lookupEmployeeCandidates(values);
    } finally {
      await Future.delayed(const Duration(milliseconds: 900));
      _cameraDetecting = false;
    }
  }

  int _compareBadgeCandidates(String a, String b) {
    final scoreDiff = _badgeCandidateScore(b) - _badgeCandidateScore(a);
    if (scoreDiff != 0) return scoreDiff;
    return b.length.compareTo(a.length);
  }

  int _badgeCandidateScore(String value) {
    final trimmed = value.trim();
    final compact = trimmed.replaceAll(RegExp(r'[\s\r\n\t]+'), '');
    final hasWhitespace = trimmed.length != compact.length;
    final alnumOnly = RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(compact);

    var score = 0;
    if (alnumOnly) score += 4;
    if (!hasWhitespace) score += 2;
    if (compact.length >= 4 && compact.length <= 32) score += 3;
    if (RegExp(r'^\d+$').hasMatch(compact)) score += 1;
    return score;
  }

  Future<void> _lookupEmployeeCandidates(List<String> candidates) async {
    final session = context.read<SessionProvider>();
    Object? lastError;
    String? lastCandidate;

    for (final candidate in candidates) {
      lastCandidate = candidate;
      try {
        final found = await _lookupEmployee(candidate, silentNotFound: true);
        if (found) {
          return;
        }
      } catch (e) {
        lastError = e;
        final text = e.toString();
        final isRecoverableMiss = text.contains('Employé introuvable');
        if (!isRecoverableMiss) {
          break;
        }
      }
    }

    if (!mounted) return;
    if (lastError != null) {
      session.setError(_friendlyLoginError(lastError));
    } else {
      session.setError(_employeeNotFoundMessage(lastCandidate ?? ''));
    }
    _focusBadgeInput();
  }

  Future<bool> _lookupEmployee(
    String barcode, {
    bool silentNotFound = false,
  }) async {
    final session = context.read<SessionProvider>();
    session.setProcessing('Recherche badge...');

    try {
      final employee = await _airtable.findEmployeeByBarcode(barcode.trim());
      if (!mounted) return false;
      if (employee == null) {
        if (!silentNotFound) {
          session.setError(_employeeNotFoundMessage(barcode));
          _focusBadgeInput();
        }
        return false;
      }

      setState(() {
        _employee = employee;
      });
      session.setSuccess('Badge détecté · ${employee.name}');
      await _pauseLoginCamera();
      final passwordOk = await _showEmployeePasswordDialog(employee);
      if (!mounted) return false;

      if (!passwordOk) {
        session.setError('Mot de passe incorrect');
        _resetEmployee();
        await _restartLoginCamera();
        return true;
      }

      await _startNewSessionForEmployee(employee);
      return true;
    } catch (e) {
      if (!silentNotFound) {
        session.setError(_friendlyLoginError(e));
        _focusBadgeInput();
        return false;
      }
      rethrow;
    }
  }

  void _resetEmployee() {
    setState(() {
      _employee = null;
    });
    context.read<SessionProvider>().setStatus(
          ScanStatus.idle,
          'Scannez votre badge',
        );
    _focusBadgeInput();
  }

  Future<void> _startNewSessionForEmployee(Employee employee) async {
    final session = context.read<SessionProvider>();
    if (_submitting) return;
    setState(() => _submitting = true);
    final loginAt = DateTime.now();

    try {
      session.setProcessing('Création journée employé...');
      final employeeDay =
          await _airtable.findOrCreateEmployeeDay(employee.recordId);
      if (!mounted) return;

      final result = await _showArticleOperationPicker();
      if (!mounted) return;
      if (result == null) {
        session.setStatus(ScanStatus.idle, 'Connexion annulée');
        _resetEmployee();
        await _restartLoginCamera();
        return;
      }

      session.setProcessing('Création Sewing Set...');
      final sewingSet = await _airtable.createSewingSet(
        machineRecordId: session.machineRecordId,
        articleRecordId: result.$1.recordId,
        operationRecordId: result.$2.recordId,
        employeeDayRecordId: employeeDay?.recordId ?? '',
        employeeRecordId: employee.recordId,
        dateRecordId: employeeDay?.dateRecordId ?? '',
        startTime: loginAt,
      );

      final sewingSetLogId = await _airtable.createProductionLog(
        ProductionLog(
          employeeRecordId: employee.recordId,
          employeeName: employee.name,
          machineRecordId: session.machineRecordId,
          employeeDayRecordId: employeeDay?.recordId ?? '',
          paquetRecordId: '',
          paquetName: '',
          operationRecordId: result.$2.recordId,
          operationName: result.$2.displayName,
          qtyPaquet: 0,
          startTime: loginAt,
          sewingSetRecordId: sewingSet.recordId,
          type: 'Sewing Set',
        ),
      );

      session.loginEmployee(
        employee,
        employeeDay: employeeDay,
        sessionStartTime: loginAt,
      );
      session.setSessionArticleAndOperation(result.$1, result.$2);
      session.setCurrentSewingSet(sewingSet);
      session.setSewingSetProductionLog(
        recordId: sewingSetLogId,
        startedAt: loginAt,
      );

      session.setSuccess('Session démarrée');
    } catch (e) {
      session.setError(_friendlyLoginError(e));
      _resetEmployee();
      await _restartLoginCamera();
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<(Article, Operation)?> _showArticleOperationPicker() async {
    List<Article> articles = CacheService.instance.articles;
    if (articles.isEmpty) {
      articles = await _airtable.fetchArticles();
      await CacheService.instance.saveArticles(articles);
    }
    if (!mounted) return null;

    Article? selectedArticle;
    Operation? selectedOperation;
    List<Operation> operations = [];
    bool loadingOps = false;
    String articleQuery = '';
    String opQuery = '';

    return showDialog<(Article, Operation)?>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) {
          Future<void> onArticleSelected(Article article) async {
            setStateDialog(() {
              selectedArticle = article;
              selectedOperation = null;
              operations = [];
              loadingOps = true;
              opQuery = '';
            });
            try {
              final fetched =
                  await _airtable.fetchOperationsForArticle(article.recordId);
              setStateDialog(() {
                operations = fetched;
                loadingOps = false;
              });
            } catch (_) {
              setStateDialog(() => loadingOps = false);
            }
          }

          final filteredArticles = articleQuery.isEmpty
              ? articles
              : articles
                  .where((a) =>
                      a.name.toLowerCase().contains(articleQuery.toLowerCase()))
                  .toList();
          final filteredOperations = opQuery.isEmpty
              ? operations
              : operations
                  .where((o) => o.displayName
                      .toLowerCase()
                      .contains(opQuery.toLowerCase()))
                  .toList();

          return Dialog(
            backgroundColor: _surface,
            child: SizedBox(
              width: 820,
              height: 520,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
                    child: Row(
                      children: [
                        Text(
                          'Choisissez l\'article et l\'opération',
                          style: TextStyle(
                            color: _text,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon:
                              Icon(Icons.close_rounded, color: _dim, size: 22),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              _searchField(
                                hint: 'Rechercher article',
                                onChanged: (value) =>
                                    setStateDialog(() => articleQuery = value),
                              ),
                              Expanded(
                                child: ListView.builder(
                                  itemCount: filteredArticles.length,
                                  itemBuilder: (_, index) {
                                    final article = filteredArticles[index];
                                    final selected =
                                        selectedArticle?.recordId ==
                                            article.recordId;
                                    return ListTile(
                                      selected: selected,
                                      selectedTileColor: AppThemeData.primary
                                          .withOpacity(0.14),
                                      title: Text(
                                        article.name,
                                        style: TextStyle(
                                          color: _text,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      onTap: () => onArticleSelected(article),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                        VerticalDivider(color: _border, width: 1),
                        Expanded(
                          child: Column(
                            children: [
                              _searchField(
                                hint: 'Rechercher opération',
                                onChanged: (value) =>
                                    setStateDialog(() => opQuery = value),
                              ),
                              Expanded(
                                child: selectedArticle == null
                                    ? Center(
                                        child: Text(
                                          'Sélectionnez un article',
                                          style: TextStyle(color: _dim),
                                        ),
                                      )
                                    : loadingOps
                                        ? const Center(
                                            child: CircularProgressIndicator())
                                        : ListView.builder(
                                            itemCount:
                                                filteredOperations.length,
                                            itemBuilder: (_, index) {
                                              final operation =
                                                  filteredOperations[index];
                                              final selected =
                                                  selectedOperation?.recordId ==
                                                      operation.recordId;
                                              return ListTile(
                                                selected: selected,
                                                selectedTileColor: AppThemeData
                                                    .accent
                                                    .withOpacity(0.14),
                                                title: Text(
                                                  operation.displayName,
                                                  style: TextStyle(
                                                    color: operation
                                                            .isProductionReady
                                                        ? _text
                                                        : _kRed,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                subtitle: operation
                                                        .isProductionReady
                                                    ? null
                                                    : const Text(
                                                        'Temps ou prix manquant'),
                                                onTap: operation
                                                        .isProductionReady
                                                    ? () => setStateDialog(() =>
                                                        selectedOperation =
                                                            operation)
                                                    : null,
                                              );
                                            },
                                          ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: selectedArticle != null &&
                                selectedOperation != null &&
                                selectedOperation!.isProductionReady
                            ? () => Navigator.of(ctx)
                                .pop((selectedArticle!, selectedOperation!))
                            : null,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Text('Démarrer la session'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _searchField({
    required String hint,
    required ValueChanged<String> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: TextField(
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search_rounded),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Future<bool> _showEmployeePasswordDialog(Employee employee) async {
    final ctrl = TextEditingController();
    final focus = FocusNode();
    var obscure = true;

    final granted = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          barrierColor: Colors.black87,
          builder: (ctx) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              if (!focus.hasFocus) {
                focus.requestFocus();
              }
              SystemChannels.textInput.invokeMethod<void>('TextInput.show');
            });

            return StatefulBuilder(
              builder: (ctx, setStateDialog) => AlertDialog(
                backgroundColor: _surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side:
                      BorderSide(color: AppThemeData.primary.withOpacity(0.35)),
                ),
                title: Text(
                  employee.name,
                  style: TextStyle(
                    color: _text,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Entrez votre mot de passe pour continuer.',
                      style: TextStyle(color: _dim, fontSize: 13, height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: ctrl,
                      focusNode: focus,
                      autofocus: true,
                      obscureText: obscure,
                      keyboardType: TextInputType.visiblePassword,
                      textInputAction: TextInputAction.done,
                      onTap: () => SystemChannels.textInput
                          .invokeMethod<void>('TextInput.show'),
                      onSubmitted: (_) => Navigator.of(ctx)
                          .pop(ctrl.text.trim() == employee.password.trim()),
                      decoration: InputDecoration(
                        labelText: 'Mot de passe',
                        prefixIcon: const Icon(Icons.lock_rounded),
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
                    child: const Text('Annuler'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx)
                        .pop(ctrl.text.trim() == employee.password.trim()),
                    child: const Text('Valider'),
                  ),
                ],
              ),
            );
          },
        ) ??
        false;

    ctrl.dispose();
    focus.dispose();
    return granted;
  }

  Future<void> _openAdminPage() async {
    await _pauseLoginCamera();
    _badgeFocusSuspended = true;
    FocusScope.of(context).unfocus();

    final granted = await Navigator.of(context).push<bool>(
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (_, __, ___) => const _AdminPasswordPage(
          adminPassword: _kAdminPassword,
        ),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(
          opacity: anim,
          child: child,
        ),
        transitionDuration: const Duration(milliseconds: 180),
      ),
    );
    _badgeFocusSuspended = false;

    if (granted != true) {
      if (mounted && granted == false) {
        context
            .read<SessionProvider>()
            .setError('Mot de passe admin incorrect');
      }
      await _restartLoginCamera();
      _focusBadgeInput();
      return;
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const AdminConfigPage(),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position:
                Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
                    .animate(
              CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        ),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );

    await _restartLoginCamera();
    _focusBadgeInput();
  }

  Future<void> _restartLoginCamera() async {
    _cameraDesiredRunning = true;
    await _restartCameraSafely();
  }

  Future<void> _pauseLoginCamera() async {
    _cameraDesiredRunning = false;
    await _stopCameraSafely();
  }

  Future<void> _queueCameraOp(Future<void> Function() action) {
    _cameraOp = _cameraOp.then((_) => action()).catchError((_) {});
    return _cameraOp;
  }

  Future<void> _startCameraSafely() {
    return _queueCameraOp(() async {
      if (!mounted || !_cameraPermissionGranted || !_cameraDesiredRunning) {
        return;
      }
      if (_cameraStarted) return;
      try {
        await _cameraCtrl.start();
        _cameraStarted = true;
      } catch (_) {
        _cameraStarted = false;
      }
    });
  }

  Future<void> _stopCameraSafely() {
    return _queueCameraOp(() async {
      if (!_cameraStarted) return;
      try {
        await _cameraCtrl.stop();
      } catch (_) {
      } finally {
        _cameraStarted = false;
      }
    });
  }

  Future<void> _restartCameraSafely() {
    return _queueCameraOp(() async {
      if (!mounted || !_cameraPermissionGranted || !_cameraDesiredRunning) {
        return;
      }
      try {
        if (_cameraStarted) {
          await _cameraCtrl.stop();
          _cameraStarted = false;
        }
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 220));
      if (!mounted || !_cameraPermissionGranted || !_cameraDesiredRunning) {
        return;
      }
      try {
        await _cameraCtrl.start();
        _cameraStarted = true;
      } catch (_) {
        _cameraStarted = false;
      }
    });
  }

  Future<void> _copyDeviceId() async {
    final session = context.read<SessionProvider>();
    if (session.deviceId.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: session.deviceId));
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('UUID copié')),
    );
  }

  String _friendlyLoginError(Object error) {
    final text = error.toString().replaceAll('Exception: ', '');
    if (error is SocketException ||
        text.contains('SocketException') ||
        text.contains('Failed host lookup') ||
        text.contains('ClientException')) {
      return 'Pas de connexion internet ou Airtable indisponible';
    }
    return text;
  }

  String _employeeNotFoundMessage(String barcode) {
    final value = barcode.trim();
    final field = AirtableConfig.fldEmpBarcode;
    final table = AirtableConfig.employeesTable;
    final base = AirtableConfig.baseId;
    if (value.isEmpty) {
      return 'Employé introuvable · base: $base · table: $table · champ: $field';
    }
    return 'Employé introuvable · badge: $value · base: $base · table: $table · champ: $field';
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    final employee = _employee;
    final machineReady = session.machineRegistered;
    final size = MediaQuery.of(context).size;
    final isCompact = size.width < 900;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Focus(
          focusNode: _badgeFocus,
          onKeyEvent: _onScannerKeyEvent,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  _bg,
                  _surface.withOpacity(0.92),
                  _bg,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 16 : 24,
                vertical: isCompact ? 14 : 24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(isCompact),
                      SizedBox(height: isCompact ? 16 : 22),
                      if (isCompact) ...[
                        _buildOperatorPanel(
                          session: session,
                          employee: employee,
                          machineReady: machineReady,
                          isCompact: true,
                        ),
                        const SizedBox(height: 16),
                        _buildAdminPanel(isCompact: true),
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _buildOperatorPanel(
                                session: session,
                                employee: employee,
                                machineReady: machineReady,
                                isCompact: false,
                              ),
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              child: _buildAdminPanel(isCompact: false),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(bool isCompact) {
    return Container(
      padding: EdgeInsets.all(isCompact ? 18 : 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppThemeData.primary.withOpacity(0.18),
            _surface.withOpacity(0.98),
            AppThemeData.accent.withOpacity(0.10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Connexion operatrice',
                  style: TextStyle(
                    color: _text,
                    fontSize: isCompact ? 24 : 34,
                    fontWeight: FontWeight.w900,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Badge, mot de passe, choix article/operation, puis demarrage de la production.',
                  style: TextStyle(
                    color: _dim,
                    fontSize: isCompact ? 13 : 15,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: IconButton(
              onPressed: widget.onToggleTheme,
              icon: Icon(Icons.brightness_6_rounded, color: _text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOperatorPanel({
    required SessionProvider session,
    required Employee? employee,
    required bool machineReady,
    required bool isCompact,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.14),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      padding: EdgeInsets.all(isCompact ? 18 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppThemeData.primary.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.badge_rounded,
                  color: AppThemeData.primaryLight,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Badge operatrice',
                      style: TextStyle(
                        color: _text,
                        fontSize: isCompact ? 22 : 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Scannez le badge puis entrez le mot de passe.',
                      style: TextStyle(color: _dim, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: isCompact ? 190 : 260,
                    width: double.infinity,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: MobileScanner(
                            controller: _cameraCtrl,
                            onDetect: _onCameraDetect,
                          ),
                        ),
                        Positioned(
                          top: 10,
                          right: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.55),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: IconButton(
                              tooltip: 'Redémarrer caméra',
                              onPressed: _restartLoginCamera,
                              icon: const Icon(
                                Icons.refresh_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _statusChip(
                      label: machineReady
                          ? 'Machine connectee'
                          : 'Machine non connectee',
                      color: machineReady ? _kGreen : _kRed,
                    ),
                    Text(
                      session.machineId.isEmpty
                          ? 'Machine inconnue'
                          : session.machineId,
                      style: TextStyle(
                        color: _text,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  session.statusMessage,
                  style: TextStyle(color: _dim, fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        session.deviceId.isEmpty
                            ? 'UUID indisponible'
                            : 'UUID: ${session.deviceId.substring(0, session.deviceId.length.clamp(0, 16))}${session.deviceId.length > 16 ? '...' : ''}',
                        style: TextStyle(
                          color: _dim,
                          fontSize: 12,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed:
                          session.deviceId.isEmpty ? null : _copyDeviceId,
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Copy UUID'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _badgeCtrl,
            readOnly: true,
            decoration: InputDecoration(
              labelText: 'Badge',
              hintText: 'Scanner badge camera ou douchette',
              prefixIcon: const Icon(Icons.badge_rounded),
              suffixIcon: employee != null
                  ? IconButton(
                      onPressed: _resetEmployee,
                      icon: const Icon(Icons.refresh_rounded),
                    )
                  : null,
            ),
          ),
          if (employee != null) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppThemeData.primary.withOpacity(0.14),
                    AppThemeData.primary.withOpacity(0.07),
                  ],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppThemeData.primary.withOpacity(0.24),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppThemeData.primary.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.person_rounded,
                      color: AppThemeData.primaryLight,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          employee.name,
                          style: TextStyle(
                            color: _text,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (employee.department.isNotEmpty)
                          Text(
                            employee.department,
                            style: TextStyle(color: _dim, fontSize: 13),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          'Mot de passe valide. Choisissez ensuite l article et l operation.',
                          style: TextStyle(color: _dim, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: null,
              style: FilledButton.styleFrom(
                backgroundColor: AppThemeData.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Scanner le badge pour commencer',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdminPanel({required bool isCompact}) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 24,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      padding: EdgeInsets.all(isCompact ? 18 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  _kBlue.withOpacity(0.18),
                  AppThemeData.accent.withOpacity(0.14),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: _kBlue.withOpacity(0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.admin_panel_settings_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Configuration admin',
                  style: TextStyle(
                    color: _text,
                    fontSize: isCompact ? 22 : 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Acces reserve a l administrateur pour modifier la configuration Airtable et les parametres machine.',
                  style: TextStyle(
                    color: _text.withOpacity(0.82),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _adminFeature(
                  Icons.table_chart_rounded,
                  'Tables et champs Airtable',
                ),
                const SizedBox(height: 12),
                _adminFeature(
                  Icons.precision_manufacturing_rounded,
                  'Parametres machine et mapping',
                ),
                const SizedBox(height: 12),
                _adminFeature(
                  Icons.security_rounded,
                  'Acces protege par mot de passe',
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _openAdminPage,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppThemeData.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    icon: const Icon(Icons.settings_rounded),
                    label: const Text(
                      'Ouvrir la configuration admin',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _adminFeature(IconData icon, String label) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppThemeData.accent.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppThemeData.accent, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: _text,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _statusChip({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
