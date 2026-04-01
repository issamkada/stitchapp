import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config/airtable_config.dart';
import '../models/article.dart';
import '../models/employee.dart';
import '../models/operation.dart';
import '../models/paquet.dart';
import '../models/production_log.dart';
import '../providers/session_provider.dart';
import '../services/airtable_service.dart';
import '../services/cache_service.dart';
import '../theme/app_theme.dart';
import '../screens/admin_screen.dart'; // Admin config page
import '../screens/history_screen.dart'; // History browser

// ─── HMI COLOUR PALETTE ──────────────────────────────────────────────────────
const _kSurface = Color(0xFF1A1E24);
const _kCard = Color(0xFF21262E);
const _kBorder = Color(0xFF2C323C);
const _kGreen = Color(0xFF27C93F);
const _kOrange = Color(0xFFFF9F0A);
const _kRed = Color(0xFFFF453A);
const _kBlue = Color(0xFF3A86FF);
const _kGold = Color(0xFFFFD60A);
const _kText = Color(0xFFF0F2F5);
const _kDim = Color(0xFF8A919E);
const _kPauseReasonFallbacks = <String>[
  'Pause operatrice',
  'Panne machine',
  'Changement fil',
  'Manque matiere',
  'Controle qualite',
  'Probleme technique',
];
const _kStopReasonFallbacks = <String>[
  'Priere',
  'Pause repas',
  'Autre',
];

// ─── SESSION CHOICE ────────────────────────────────────────────────────────────
enum _SessionChoice { history, newSession, cancel }

// ─── RESPONSIVE SIZING ───────────────────────────────────────────────────────
/// Computed once per build from MediaQuery — every hard-coded pixel derives
/// from actual screen width/height so the HMI fits any phone or tablet.
class _Dims {
  final double sw; // screen width
  final double sh; // screen height
  final bool isLandscape;
  final bool isTablet; // short side >= 600

  _Dims(BuildContext ctx)
      : sw = MediaQuery.of(ctx).size.width,
        sh = MediaQuery.of(ctx).size.height,
        isLandscape = MediaQuery.of(ctx).orientation == Orientation.landscape,
        isTablet = MediaQuery.of(ctx).size.shortestSide >= 600;

  // ── Top bar ────────────────────────────────────────────────────────────
  double get topBarH => isTablet ? 78 : (isLandscape ? 48 : 52);
  double get topClockSize => isTablet ? 30 : (isLandscape ? 18 : 16);
  double get topNameSize => isTablet ? 20 : (isLandscape ? 13 : 12);
  double get topPadH => isTablet ? 22 : 10;
  bool get topShowMachine => isTablet || isLandscape;
  bool get topShowArticleOp => isTablet || isLandscape;

  // ── Camera strip ───────────────────────────────────────────────────────
  double get cameraH => isTablet
      ? (sh * 0.22).clamp(170, 240)
      : isLandscape
          ? (sh * 0.28).clamp(120, 180)
          : (sh * 0.16).clamp(100, 140);

  // ── Bottom zone ────────────────────────────────────────────────────────
  double get bottomH => isTablet ? 140 : (isLandscape ? 80 : 76);
  double get btnW => isTablet ? 164 : (isLandscape ? 96 : 88);
  double get btnFontSz => isTablet ? 16 : 10;
  double get btnIconSz => isTablet ? 34 : 22;

  // ── Earnings bar (landscape side column) ──────────────────────────────
  double get earningsBarW => isTablet ? 138 : 80;

  // ── Progress zone ──────────────────────────────────────────────────────
  double get progressPadH => isTablet ? 20 : 8;
  double get progressPadV => isTablet ? 18 : 6;
  double get tagFontSz => isTablet ? 14 : 10;
  double get batchNameSz => isTablet ? 24 : 13;
  double get statusFontSz => isTablet ? 18 : 11;

  // ── Portrait earnings strip ────────────────────────────────────────────
  double get earningsStripH => isTablet ? 70 : 40;

  // ── General tablet scale ───────────────────────────────────────────────
  double get sectionRadius => isTablet ? 24 : 16;
  double get panelStroke => isTablet ? 1.6 : 1.0;
}

// ─── COMPLETED BATCH MODEL ────────────────────────────────────────────────────
class _CompletedBatch {
  final String batchId;
  final int qty;
  final int durationSeconds;
  final double targetSeconds;
  final double justSalarySeconds;
  final DateTime completedAt;

  const _CompletedBatch({
    required this.batchId,
    required this.qty,
    required this.durationSeconds,
    required this.targetSeconds,
    required this.justSalarySeconds,
    required this.completedAt,
  });

  Color get perfColor {
    if (durationSeconds <= targetSeconds) return _kGreen;
    if (durationSeconds <= justSalarySeconds) return _kOrange;
    return _kRed;
  }

  String get perfEmoji {
    if (durationSeconds <= targetSeconds) return '🙂';
    if (durationSeconds <= justSalarySeconds) return '😐';
    return '⚠️';
  }

  String get durationLabel {
    final m = durationSeconds ~/ 60;
    final s = durationSeconds % 60;
    return m > 0 ? '${m}m ${s.toString().padLeft(2, '0')}s' : '${s}s';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class HomeScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  const HomeScreen({super.key, required this.onToggleTheme});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  AppThemeData get _theme => AppTheme.of(context);
  Color get _bg => _theme.bg;
  Color get _surface => _theme.surface;
  Color get _card => _theme.card;
  Color get _border => _theme.border;
  Color get _text => _theme.textPrimary;
  Color get _dim => _theme.textSecondary;

  // ── Services ────────────────────────────────────────────────────────────
  final _barcodeCtrl = TextEditingController();
  final _barcodeFocus = FocusNode();
  final _airtable = AirtableService();
  final _player = AudioPlayer();

  late final MobileScannerController _cameraCtrl;
  bool _cameraDetecting = false;
  bool _cameraPermissionGranted = false;
  bool _cameraDesiredRunning = true;
  bool _cameraStarted = false;
  Future<void> _cameraOp = Future.value();

  // ── Animation controllers ───────────────────────────────────────────────
  late AnimationController _pulseCtrl; // camera scan line
  late AnimationController _flashCtrl; // scan success flash
  late AnimationController _earningsCtrl; // earnings bar fill
  late AnimationController _slideCtrl; // entry slide

  late Animation<double> _pulseAnim;
  late Animation<double> _flashAnim;
  late Animation<double> _earningsAnim; // 0..1 fraction of (targetDA * 1.5)
  late Animation<Offset> _slideAnim;
  bool _scannerFocusSuspended = false;

  // ── Clock ────────────────────────────────────────────────────────────────
  final ValueNotifier<DateTime> _clock = ValueNotifier(DateTime.now());
  Timer? _clockTimer;
  Timer? _cacheRefreshTimer;
  DateTime? _lastHardwareKeyAt;

  // ── Batch history & earnings ─────────────────────────────────────────────
  final List<_CompletedBatch> _completedBatches = [];
  double _totalEarnings = 0;
  List<String>? _pauseReasons;
  List<String>? _stopReasons;

  double get _targetDayDA {
    final salary =
        context.read<SessionProvider>().currentEmployee?.salaryDay ?? 0;
    return salary > 0 ? salary : 2400;
  }

  double get _realSalaryDA {
    final salary =
        context.read<SessionProvider>().currentEmployee?.salaryDay ?? 0;
    return salary > 0 ? salary : 1700;
  }

  final ScrollController _batchScrollCtrl = ScrollController();

  // ════════════════════════════════════════════════════════════════════════
  //  LIFECYCLE
  // ════════════════════════════════════════════════════════════════════════
  @override
  void initState() {
    super.initState();

    _cameraCtrl = MobileScannerController(
      facing: CameraFacing.back,
      detectionSpeed: DetectionSpeed.unrestricted,
      autoStart: true,
    );
    WidgetsBinding.instance.addObserver(this);

    // ── Animation setup ─────────────────────────────────────────────────
    _pulseCtrl =
        AnimationController(vsync: this, duration: const Duration(seconds: 2))
          ..repeat(reverse: true);

    _flashCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));

    _earningsCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900));

    _slideCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));

    _pulseAnim = Tween<double>(begin: 0.0, end: 1.0)
        .animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));

    _flashAnim = Tween<double>(begin: 0.0, end: 1.0)
        .animate(CurvedAnimation(parent: _flashCtrl, curve: Curves.easeOut));

    // Start with a zero-range tween; replaced whenever earnings increase
    _earningsAnim = Tween<double>(begin: 0.0, end: 0.0).animate(
        CurvedAnimation(parent: _earningsCtrl, curve: Curves.easeOutCubic));

    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero)
        .animate(
            CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));

    _slideCtrl.forward();

    // ── Clock tick ──────────────────────────────────────────────────────
    _clockTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _clock.value = DateTime.now(),
    );

    // ── Focus reclaim ────────────────────────────────────────────────────
    _barcodeFocus.addListener(() {
      if (!_barcodeFocus.hasFocus && mounted && !_scannerFocusSuspended) {
        Future.delayed(const Duration(milliseconds: 100), _reclaimFocus);
      }
    });

    _loadOperations();
    _warmCache();
    _requestCameraPermission();
    unawaited(_getPauseReasons());
    unawaited(_getStopReasons());
    _reclaimFocus();

    // Background cache refresh every 4 hours
    _cacheRefreshTimer =
        Timer.periodic(kCacheTTL, (_) => _warmCache(force: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clockTimer?.cancel();
    _cacheRefreshTimer?.cancel();
    _clock.dispose();
    _cameraCtrl.dispose();
    _pulseCtrl.dispose();
    _flashCtrl.dispose();
    _earningsCtrl.dispose();
    _slideCtrl.dispose();
    _barcodeCtrl.dispose();
    _barcodeFocus.dispose();
    _batchScrollCtrl.dispose();
    _player.dispose();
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

  // ════════════════════════════════════════════════════════════════════════
  //  INPUT HANDLING
  // ════════════════════════════════════════════════════════════════════════
  Future<void> _requestCameraPermission() async {
    final status = await Permission.camera.status;
    if (status.isGranted) {
      _cameraPermissionGranted = true;
      await _startCameraSafely();
      return;
    }
    final result = await Permission.camera.request();
    _cameraPermissionGranted = result.isGranted;
    if (_cameraPermissionGranted && mounted) {
      await _restartCameraSafely();
    }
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

  void _reclaimFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _scannerFocusSuspended) return;
      FocusScope.of(context).requestFocus(_barcodeFocus);
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    });
  }

  /// Handles characters coming from a USB/Bluetooth hardware barcode scanner.
  KeyEventResult _onScannerKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      final value = _barcodeCtrl.text.trim();
      if (value.isNotEmpty) _processBarcode(value);
      _barcodeCtrl.clear();
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      final t = _barcodeCtrl.text;
      if (t.isNotEmpty) _barcodeCtrl.text = t.substring(0, t.length - 1);
      return KeyEventResult.handled;
    }

    final char = event.character;
    if (char == null || char.isEmpty) return KeyEventResult.ignored;
    final code = char.codeUnitAt(0);
    if (code < 32 || code == 127) return KeyEventResult.ignored;

    // Reset buffer if gap > 700 ms (human typing vs. scanner burst)
    final now = DateTime.now();
    if (_lastHardwareKeyAt != null &&
        now.difference(_lastHardwareKeyAt!).inMilliseconds > 700) {
      _barcodeCtrl.clear();
    }
    _lastHardwareKeyAt = now;
    _barcodeCtrl.text += char;
    return KeyEventResult.handled;
  }

  Future<void> _onCameraDetect(BarcodeCapture capture) async {
    if (_cameraDetecting) return;
    String? code;
    for (final b in capture.barcodes) {
      final v = b.rawValue?.trim();
      if (v != null && v.isNotEmpty) {
        code = v;
        break;
      }
    }
    if (code == null) return;
    _cameraDetecting = true;
    await _processBarcode(code);
    await Future.delayed(const Duration(seconds: 2));
    _cameraDetecting = false;
  }

  // ════════════════════════════════════════════════════════════════════════
  //  BARCODE LOGIC
  // ════════════════════════════════════════════════════════════════════════
  void _triggerFlash() => _flashCtrl.forward(from: 0);

  Future<void> _playSound(bool success) async {
    try {
      await _player.play(
          AssetSource(success ? 'sounds/success.mp3' : 'sounds/error.mp3'));
    } catch (_) {}
  }

  Future<void> _loadOperations() async {
    final session = context.read<SessionProvider>();
    if (session.operationsLoaded) return;
    // Use cached ops if available, otherwise fetch
    final cache = CacheService.instance;
    if (cache.hasOperations) {
      session.setOperations(cache.operations);
      return;
    }
    try {
      final ops = await _airtable.fetchOperations();
      if (mounted) session.setOperations(ops);
      await cache.saveOperations(ops);
    } catch (e) {
      if (mounted) session.setError('Erreur chargement opérations: $e');
    }
  }

  /// Pre-loads operations, articles and paquets into the local cache.
  /// Called at startup and every [kCacheTTL] hours in the background.
  /// [force] = true skips the staleness check and always refreshes.
  Future<void> _warmCache({bool force = false}) async {
    final cache = CacheService.instance;
    debugPrint('Cache: warming (force=$force)…');

    // ── Operations ────────────────────────────────────────────────────────
    if (force || await cache.isOperationsStale()) {
      try {
        final ops = await _airtable.fetchOperations();
        await cache.saveOperations(ops);
        if (mounted) {
          context.read<SessionProvider>().setOperations(ops);
        }
        debugPrint('Cache: operations refreshed (${ops.length})');
      } catch (e) {
        debugPrint('Cache: operations refresh failed — $e');
      }
    }

    // ── Articles ──────────────────────────────────────────────────────────
    if (force || await cache.isArticlesStale()) {
      try {
        final arts = await _airtable.fetchArticles();
        await cache.saveArticles(arts);
        debugPrint('Cache: articles refreshed (${arts.length})');
      } catch (e) {
        debugPrint('Cache: articles refresh failed — $e');
      }
    }

    // ── Paquets ───────────────────────────────────────────────────────────
    if (force || await cache.isPaquetsStale()) {
      try {
        final paquets = await _airtable.fetchAllPaquets();
        await cache.savePaquets(paquets);
        debugPrint('Cache: paquets refreshed (${paquets.length})');
      } catch (e) {
        debugPrint('Cache: paquets refresh failed — $e');
      }
    }
  }

  Future<void> _processBarcode(String raw) async {
    final barcode = raw.trim();
    if (barcode.isEmpty) return;
    _barcodeCtrl.clear();
    final session = context.read<SessionProvider>();
    session.setProcessing('Recherche en cours...');
    HapticFeedback.lightImpact();

    try {
      // ── EMPLOYEE LOGIN ────────────────────────────────────────────────
      if (session.currentEmployee == null) {
        final emp = await _airtable.findEmployeeByBarcode(barcode);
        if (emp == null) {
          await _playSound(false);
          HapticFeedback.heavyImpact();
          session.setError(_employeeNotFoundMessage(barcode));
          _reclaimFocus();
          return;
        }

        if (!mounted) return;
        FocusScope.of(context).unfocus();
        final passwordOk = await _showEmployeePasswordDialog(emp);
        if (!mounted) return;
        if (!passwordOk) {
          await _playSound(false);
          HapticFeedback.heavyImpact();
          session.setError('Mot de passe incorrect');
          _reclaimFocus();
          return;
        }

        // ── Show HISTORIQUE vs NOUVELLE SESSION choice ────────────────
        session.setProcessing('Bienvenue ${emp.name}…');
        FocusScope.of(context).unfocus();
        await Future.delayed(const Duration(milliseconds: 150));
        if (!mounted) return;

        final choice = await _showSessionChoiceDialog(emp);
        if (!mounted) return;

        if (choice == _SessionChoice.history) {
          session.setStatus(ScanStatus.idle, 'Consulter l\'historique…');
          await _openHistoryForEmployee(emp);
          session.setStatus(ScanStatus.idle, 'Scannez votre badge');
          _reclaimFocus();
          return;
        }

        if (choice == null || choice == _SessionChoice.cancel) {
          session.setStatus(ScanStatus.idle, 'Connexion annulée');
          _reclaimFocus();
          return;
        }

        // ── NOUVELLE SESSION ──────────────────────────────────────────
        session.setProcessing('Création journée employé...');
        final employeeDay =
            await _airtable.findOrCreateEmployeeDay(emp.recordId);
        if (!mounted) return;

        session.setProcessing('Choisissez un article...');
        FocusScope.of(context).unfocus();
        await Future.delayed(const Duration(milliseconds: 150));
        if (!mounted) return;

        final result = await _showArticleOperationPicker();
        if (result == null) {
          session.setStatus(ScanStatus.idle, 'Connexion annulée');
          _reclaimFocus();
          return;
        }

        session.setProcessing('Création Sewing Set...');
        try {
          final sewingSet = await _airtable.createSewingSet(
            machineRecordId: session.machineRecordId,
            articleRecordId: result.$1.recordId,
            operationRecordId: result.$2.recordId,
            employeeDayRecordId: employeeDay?.recordId ?? '',
            employeeRecordId: emp.recordId,
            dateRecordId: employeeDay?.dateRecordId ?? '',
            startTime: DateTime.now(),
          );
          session.loginEmployee(emp, employeeDay: employeeDay);
          session.setSessionArticleAndOperation(result.$1, result.$2);
          session.setCurrentSewingSet(sewingSet);
          _triggerFlash();
          await _playSound(true);
          HapticFeedback.mediumImpact();
          session.setSuccess('Session démarrée ✓');
        } catch (e) {
          await _playSound(false);
          if (mounted) {
            await _showErrorDialog('Erreur Sewing Set', e.toString());
          }
          session.setError('Sewing Set échoué');
        }
        _reclaimFocus();
        return;
      }

      if (session.isPaused) {
        await _playSound(false);
        HapticFeedback.heavyImpact();
        final reason = session.activePauseReason;
        final label = session.isStop ? 'Session en stop' : 'Session en pause';
        session.setError(
            reason == null || reason.isEmpty ? label : '$label · $reason');
        _reclaimFocus();
        return;
      }

      // ── PAQUET SCAN ───────────────────────────────────────────────────
      // Check cache first — instant lookup, no network call
      Paquet? paquet = CacheService.instance.getPaquetByBarcode(barcode);
      if (paquet == null) {
        // Not in cache → fetch from Airtable and upsert into cache
        paquet = await _airtable.findPaquetByBarcode(barcode);
        if (paquet != null) CacheService.instance.upsertPaquet(paquet);
      }
      if (paquet == null) {
        await _playSound(false);
        HapticFeedback.heavyImpact();
        session.setError('Paquet introuvable');
        _reclaimFocus();
        return;
      }

      // ── AUTO-END previous paquet before starting the new one ─────────
      if (session.hasActivePacket) {
        await _endPacket(autoTriggered: true);
      }

      final currentOperation = session.sessionOperation!;
      if (!currentOperation.isProductionReady) {
        await _playSound(false);
        session.setError('Opération invalide · Temps/Prix manquant');
        await _showInvalidOperationDialog(currentOperation);
        _reclaimFocus();
        return;
      }

      _triggerFlash();
      await _playSound(true);
      HapticFeedback.mediumImpact();

      if (session.packetEntries.isEmpty) {
        await _closeSewingSetProductionLogIfNeeded(endTime: DateTime.now());
      }

      final entryIndex = session.addPacketScan(paquet, currentOperation);

      try {
        final entry = session.packetEntries[entryIndex];
        final targetPaquetTimeSeconds =
            _targetSecondsForQty(currentOperation, paquet.feuilles);
        final justSalaryPaquetTimeSeconds =
            _justSalarySecondsForQty(currentOperation, paquet.feuilles);
        final targetTimeCoutPaquet = paquet.feuilles > 0
            ? paquet.feuilles * currentOperation.priceOperation
            : 0.0;
        session.setProductionLogMetrics(
          entryIndex,
          targetPaquetTimeSeconds:
              targetPaquetTimeSeconds > 0 ? targetPaquetTimeSeconds : null,
          justSalaryPaquetTimeSeconds: justSalaryPaquetTimeSeconds > 0
              ? justSalaryPaquetTimeSeconds
              : null,
          targetTimeCoutPaquet:
              targetTimeCoutPaquet > 0 ? targetTimeCoutPaquet : null,
        );
        final log = ProductionLog(
          employeeRecordId: session.currentEmployee!.recordId,
          employeeName: session.currentEmployee!.name,
          machineRecordId: session.machineRecordId,
          employeeDayRecordId: session.currentEmployeeDay?.recordId ?? '',
          paquetRecordId: paquet.recordId,
          paquetName: paquet.displayName,
          operationRecordId: currentOperation.recordId,
          operationName: currentOperation.displayName,
          qtyPaquet: paquet.feuilles,
          startTime: entry.startTime,
          sewingSetRecordId: session.currentSewingSet?.recordId ?? '',
          targetPaquetTimeSeconds:
              targetPaquetTimeSeconds > 0 ? targetPaquetTimeSeconds : null,
          justSalaryPaquetTimeSeconds: justSalaryPaquetTimeSeconds > 0
              ? justSalaryPaquetTimeSeconds
              : null,
          targetTimeCoutPaquet:
              targetTimeCoutPaquet > 0 ? targetTimeCoutPaquet : null,
          type: 'Production',
        );
        final logId = await _airtable.createProductionLog(log);
        session.setProductionLogId(entryIndex, logId);
        try {
          final metrics = await _airtable.fetchProductionLogMetrics(logId);
          session.setProductionLogMetrics(
            entryIndex,
            targetPaquetTimeSeconds: metrics.targetPaquetTimeSeconds,
            justSalaryPaquetTimeSeconds: metrics.justSalaryPaquetTimeSeconds,
            targetTimeCoutPaquet: metrics.targetTimeCoutPaquet,
          );
        } catch (e) {
          debugPrint('ProductionLog metrics fetch failed for $logId: $e');
        }
      } catch (e) {
        debugPrint('ProductionLog create error: $e');
        if (mounted) {
          await _showErrorDialog('Erreur Production Log', e.toString());
        }
      }
    } catch (e) {
      await _playSound(false);
      session.setError(_friendlyScanError(e));
    }
    _reclaimFocus();
  }

  String _friendlyScanError(Object error) {
    final text = error.toString().replaceAll('Exception: ', '');
    if (text.contains('SocketException') ||
        text.contains('Failed host lookup') ||
        text.contains('ClientException')) {
      return 'Pas de connexion internet ou Airtable indisponible';
    }
    return 'Erreur: $text';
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

  Future<void> _openHistoryForEmployee(Employee employee) async {
    if (!mounted) return;
    await Navigator.of(context).push(PageRouteBuilder(
      pageBuilder: (_, __, ___) => HistoryScreen(
        employee: employee,
        airtable: _airtable,
      ),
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
    ));
  }

  // ════════════════════════════════════════════════════════════════════════
  //  ADMIN ACCESS
  // ════════════════════════════════════════════════════════════════════════
  static const _kAdminPassword = 'ORS';

  Future<void> _openAdminPage() async {
    final ctrl = TextEditingController();
    final pwdFocus = FocusNode();
    var obscure = true;
    _scannerFocusSuspended = true;

    final granted = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black87,
      builder: (ctx) {
        // Show keyboard immediately
        WidgetsBinding.instance.addPostFrameCallback((_) {
          pwdFocus.requestFocus();
          SystemChannels.textInput.invokeMethod<void>('TextInput.show');
        });

        return StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            backgroundColor: _kSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: _kBlue.withOpacity(0.45), width: 1.5),
            ),
            titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            title: Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _kBlue.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _kBlue.withOpacity(0.35)),
                ),
                child: const Icon(Icons.admin_panel_settings_rounded,
                    color: _kBlue, size: 20),
              ),
              const SizedBox(width: 12),
              const Text(
                'Accès Administrateur',
                style: TextStyle(
                    color: _kText, fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ]),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Entrez le mot de passe administrateur pour accéder à la configuration.',
                  style: TextStyle(color: _kDim, fontSize: 12, height: 1.5),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: ctrl,
                  focusNode: pwdFocus,
                  autofocus: true,
                  obscureText: obscure,
                  keyboardType: TextInputType.visiblePassword,
                  textInputAction: TextInputAction.done,
                  onTap: () => SystemChannels.textInput
                      .invokeMethod<void>('TextInput.show'),
                  onSubmitted: (_) => Navigator.of(ctx)
                      .pop(ctrl.text.trim() == _kAdminPassword),
                  style: const TextStyle(
                      color: _kText,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace',
                      letterSpacing: 2),
                  decoration: InputDecoration(
                    hintText: '••••••',
                    hintStyle: TextStyle(
                        color: _kDim.withOpacity(0.5), letterSpacing: 0),
                    filled: true,
                    fillColor: _kCard,
                    prefixIcon:
                        const Icon(Icons.lock_rounded, color: _kDim, size: 18),
                    suffixIcon: IconButton(
                      onPressed: () => setS(() => obscure = !obscure),
                      icon: Icon(
                        obscure
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        color: _kDim,
                        size: 18,
                      ),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _kBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _kBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _kBlue, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('ANNULER',
                    style:
                        TextStyle(color: _kDim, fontWeight: FontWeight.w700)),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kBlue,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: const Text('ENTRER',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, letterSpacing: 0.8)),
                onPressed: () =>
                    Navigator.of(ctx).pop(ctrl.text.trim() == _kAdminPassword),
              ),
            ],
          ),
        );
      },
    );

    ctrl.dispose();
    pwdFocus.dispose();
    _scannerFocusSuspended = false;

    if (granted != true) {
      // Wrong password — show brief error feedback
      if (mounted && granted == false) {
        _showToast('Mot de passe incorrect', _kRed);
      }
      _reclaimFocus();
      return;
    }

    // Correct password — open admin page
    if (!mounted) return;
    await Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const AdminConfigPage(),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
                    begin: const Offset(0, 0.04), end: Offset.zero)
                .animate(
                    CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
            child: child,
          ),
        ),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );

    _reclaimFocus();
  }

  // ════════════════════════════════════════════════════════════════════════
  //  SESSION CHOICE (HISTORIQUE vs NOUVELLE SESSION)
  // ════════════════════════════════════════════════════════════════════════

  Future<_SessionChoice?> _showSessionChoiceDialog(Employee employee) async {
    _scannerFocusSuspended = true;

    final result = await showDialog<_SessionChoice>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog(
        backgroundColor: _kSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _kBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Header ──────────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppThemeData.primary.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.person_rounded,
                      color: AppThemeData.primaryLight, size: 32),
                ),
                const SizedBox(height: 14),
                Text(
                  employee.name.toUpperCase(),
                  style: const TextStyle(
                      color: _kText,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5),
                ),
                const SizedBox(height: 4),
                Text(
                  employee.department.isNotEmpty
                      ? employee.department
                      : 'Employée',
                  style: const TextStyle(color: _kDim, fontSize: 13),
                ),
                const SizedBox(height: 28),

                // ── Two big buttons ──────────────────────────────────────
                Row(children: [
                  // HISTORIQUE
                  Expanded(
                    child: _ChoiceButton(
                      icon: Icons.history_rounded,
                      label: 'HISTORIQUE',
                      sublabel: 'Voir mes\njournées de travail',
                      color: _kBlue,
                      onTap: () =>
                          Navigator.of(ctx).pop(_SessionChoice.history),
                    ),
                  ),
                  const SizedBox(width: 14),
                  // NOUVELLE SESSION
                  Expanded(
                    child: _ChoiceButton(
                      icon: Icons.play_circle_rounded,
                      label: 'NOUVELLE\nSESSION',
                      sublabel: 'Démarrer\nla production',
                      color: _kGreen,
                      onTap: () =>
                          Navigator.of(ctx).pop(_SessionChoice.newSession),
                    ),
                  ),
                ]),

                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(_SessionChoice.cancel),
                  child: const Text('ANNULER',
                      style:
                          TextStyle(color: _kDim, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    _scannerFocusSuspended = false;
    _reclaimFocus();
    return result;
  }

  Future<bool> _showEmployeePasswordDialog(Employee employee) async {
    if (employee.password.isEmpty) {
      if (mounted) {
        await _showErrorDialog(
          'Mot de passe manquant',
          'Aucun mot de passe n\'est configuré pour ${employee.name} dans Airtable.',
        );
      }
      return false;
    }

    final ctrl = TextEditingController();
    final passwordFocus = FocusNode();
    var obscure = true;
    _scannerFocusSuspended = true;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black87,
      builder: (ctx) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!passwordFocus.hasFocus) {
            passwordFocus.requestFocus();
          }
          SystemChannels.textInput.invokeMethod<void>('TextInput.show');
        });

        return StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            backgroundColor: _surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: _kBlue.withOpacity(0.35)),
            ),
            title: Text(
              'Mot de Passe',
              style: TextStyle(color: _text, fontWeight: FontWeight.w900),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  employee.name,
                  style: TextStyle(
                    color: _dim,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: ctrl,
                  focusNode: passwordFocus,
                  autofocus: true,
                  keyboardType: TextInputType.visiblePassword,
                  obscureText: obscure,
                  textInputAction: TextInputAction.done,
                  onTap: () => SystemChannels.textInput
                      .invokeMethod<void>('TextInput.show'),
                  onSubmitted: (_) => Navigator.of(ctx)
                      .pop(ctrl.text.trim() == employee.password.trim()),
                  decoration: InputDecoration(
                    hintText: 'Entrez votre mot de passe',
                    hintStyle: TextStyle(color: _dim),
                    filled: true,
                    fillColor: _card,
                    suffixIcon: IconButton(
                      onPressed: () => setS(() => obscure = !obscure),
                      icon: Icon(
                        obscure
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        color: _dim,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: _border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _kBlue),
                    ),
                  ),
                  style: TextStyle(color: _text, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text('ANNULER', style: TextStyle(color: _dim)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => Navigator.of(ctx)
                    .pop(ctrl.text.trim() == employee.password.trim()),
                child: const Text(
                  'VALIDER',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        );
      },
    );

    _scannerFocusSuspended = false;
    ctrl.dispose();
    passwordFocus.dispose();
    _reclaimFocus();
    return result ?? false;
  }

  // ════════════════════════════════════════════════════════════════════════
  //  PAUSE / RESUME
  // ════════════════════════════════════════════════════════════════════════
  Future<List<String>> _getPauseReasons() async {
    if (_pauseReasons != null && _pauseReasons!.isNotEmpty) {
      return _pauseReasons!;
    }

    try {
      final reasons = await _airtable.fetchPauseReasons();
      if (reasons.isNotEmpty) {
        _pauseReasons = reasons;
        return reasons;
      }
    } catch (e) {
      debugPrint('fetchPauseReasons failed: $e');
    }

    _pauseReasons = _kPauseReasonFallbacks;
    return _pauseReasons!;
  }

  Future<String?> _showPauseReasonPicker() async {
    final reasons = await _getPauseReasons();
    if (!mounted) return null;

    return showDialog<String>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog(
        backgroundColor: _surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _kOrange.withOpacity(0.35)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RAISON DE LA PAUSE',
                  style: TextStyle(
                    color: _text,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Choisissez la raison avant de mettre le paquet en pause.',
                  style: TextStyle(color: _dim, fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: reasons
                      .map(
                        (reason) => SizedBox(
                          width: 240,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _kOrange.withOpacity(0.14),
                              foregroundColor: _kOrange,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 18),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(
                                    color: _kOrange.withOpacity(0.3)),
                              ),
                              elevation: 0,
                            ),
                            onPressed: () => Navigator.of(ctx).pop(reason),
                            child: Text(
                              reason,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('ANNULER'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _resumePause({bool showFeedback = true}) async {
    final session = context.read<SessionProvider>();
    final pauseId = session.activePauseRecordId;
    final pauseLogId = session.activePauseProductionLogId;
    if (!session.isPaused) {
      return true;
    }
    if (pauseId == null || pauseId.isEmpty) {
      session.setError('Pause en cours de synchronisation...');
      if (showFeedback && mounted) {
        _showToast('Veuillez patienter...', _kOrange);
      }
      _reclaimFocus();
      return false;
    }

    final endedAt = DateTime.now();
    final isStop = session.isStop;
    session.setProcessing('Reprise en cours...');

    try {
      if (isStop) {
        await _airtable.updateStopEndTime(recordId: pauseId, endStop: endedAt);
      } else {
        await _airtable.updatePauseEndTime(
            recordId: pauseId, endPause: endedAt);
      }
      if (pauseLogId != null && pauseLogId.isNotEmpty) {
        await _airtable.updateProductionLogEndTime(
          recordId: pauseLogId,
          endTime: endedAt,
          durationSeconds: endedAt
              .difference(session.activePauseStartTime ?? endedAt)
              .inSeconds,
        );
      }
      session.endPause(endedAt: endedAt);
      session.setSuccess('Production reprise');
      if (showFeedback && mounted) {
        _showToast(isStop ? 'Stop terminé' : 'Pause terminée', _kGreen);
      }
      return true;
    } catch (e) {
      session.setError(isStop ? 'Erreur reprise stop' : 'Erreur reprise pause');
      if (mounted) {
        await _showErrorDialog(
            isStop ? 'Erreur Stop' : 'Erreur Pause', e.toString());
      }
      return false;
    } finally {
      _reclaimFocus();
    }
  }

  Future<List<String>> _awaitActiveProductionLogIds(
    SessionProvider session, {
    int attempts = 8,
    Duration delay = const Duration(milliseconds: 250),
  }) async {
    for (var attempt = 0; attempt < attempts; attempt++) {
      final activeEntries = List<PacketEntry>.from(session.activeBatchEntries);
      final activeLogIds = activeEntries
          .map((entry) => entry.productionLogRecordId)
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toList(growable: false);

      if (activeEntries.isNotEmpty &&
          activeLogIds.length == activeEntries.length) {
        return activeLogIds;
      }

      await Future.delayed(delay);
    }

    return session.activeBatchEntries
        .map((entry) => entry.productionLogRecordId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
  }

  Future<void> _togglePause() async {
    final session = context.read<SessionProvider>();
    if (!session.hasActivePacket) return;

    if (session.isPaused) {
      await _resumePause();
      return;
    }

    final reason = await _showPauseReasonPicker();
    if (reason == null || reason.isEmpty) {
      _reclaimFocus();
      return;
    }

    final startedAt = DateTime.now();
    session.startPause(
      reason: reason,
      startedAt: startedAt,
    );
    _showToast('Pause · $reason', _kOrange);

    try {
      final activeLogIds = await _awaitActiveProductionLogIds(session);
      if (activeLogIds.isEmpty) {
        session.endPause(endedAt: startedAt);
        session.setError('Pause impossible · Production Log manquant');
        if (mounted) {
          _showToast('Pause impossible', _kRed);
        }
        return;
      }

      final pauseLogFuture = _createStatusProductionLog(
        type: _pauseProductionLogType(reason),
        startedAt: startedAt,
      );
      final pauseFuture = _airtable.createPause(
        productionLogRecordIds: activeLogIds,
        startPause: startedAt,
        reason: reason,
      );
      final results = await Future.wait<String>([pauseLogFuture, pauseFuture]);
      session.setActivePauseIds(
        productionLogRecordId: results[0],
        pauseRecordId: results[1],
      );
    } catch (e) {
      session.endPause(endedAt: startedAt);
      session.setError('Erreur création pause');
      if (mounted) {
        await _showErrorDialog('Erreur Pause', e.toString());
      }
    } finally {
      _reclaimFocus();
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  //  STOP
  // ════════════════════════════════════════════════════════════════════════
  Future<List<String>> _getStopReasons() async {
    if (_stopReasons != null && _stopReasons!.isNotEmpty) {
      return _stopReasons!;
    }
    try {
      final reasons = await _airtable.fetchStopReasons();
      if (reasons.isNotEmpty) {
        _stopReasons = reasons;
        return reasons;
      }
    } catch (e) {
      debugPrint('fetchStopReasons failed: $e');
    }
    _stopReasons = _kStopReasonFallbacks;
    return _stopReasons!;
  }

  Future<String?> _showStopReasonPicker() async {
    final reasons = await _getStopReasons();
    if (!mounted) return null;

    return showDialog<String>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog(
        backgroundColor: _surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _kRed.withOpacity(0.35)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RAISON DU STOP',
                  style: TextStyle(
                    color: _text,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Choisissez la raison avant de mettre en stop.',
                  style: TextStyle(color: _dim, fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: reasons
                      .map(
                        (reason) => SizedBox(
                          width: 240,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _kRed.withOpacity(0.14),
                              foregroundColor: _kRed,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 18),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(color: _kRed.withOpacity(0.3)),
                              ),
                              elevation: 0,
                            ),
                            onPressed: () => Navigator.of(ctx).pop(reason),
                            child: Text(
                              reason,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('ANNULER'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleStop() async {
    final session = context.read<SessionProvider>();
    if (!session.hasActivePacket) return;

    // Resume if already in stop
    if (session.isPaused) {
      await _resumePause();
      return;
    }

    final reason = await _showStopReasonPicker();
    if (reason == null || reason.isEmpty) {
      _reclaimFocus();
      return;
    }

    final startedAt = DateTime.now();
    session.startPause(
      reason: reason,
      startedAt: startedAt,
      isStop: true,
    );
    _showToast('Stop · $reason', _kRed);

    try {
      final activeLogIds = await _awaitActiveProductionLogIds(session);
      if (activeLogIds.isEmpty) {
        session.endPause(endedAt: startedAt);
        session.setError('Stop impossible · Production Log manquant');
        _showToast('Stop impossible', _kRed);
        return;
      }

      final updateStopReasonFuture = Future.wait<void>([
        for (final logId in activeLogIds)
          _airtable.updateProductionLogStopReason(
            recordId: logId,
            reason: reason,
          ),
      ]);

      final stopLogFuture = _createStatusProductionLog(
        type: 'Stop',
        startedAt: startedAt,
      );
      final stopFuture = _airtable.createStop(
        productionLogRecordIds: activeLogIds,
        startStop: startedAt,
        reason: reason,
      );
      await updateStopReasonFuture;
      final results = await Future.wait<String>([stopLogFuture, stopFuture]);
      session.setActivePauseIds(
        productionLogRecordId: results[0],
        pauseRecordId: results[1],
      );
    } catch (e) {
      session.endPause(endedAt: startedAt);
      session.setError('Erreur stop');
      if (mounted) {
        await _showErrorDialog('Erreur Stop', e.toString());
      }
    } finally {
      _reclaimFocus();
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  //  END PACKET
  // ════════════════════════════════════════════════════════════════════════
  Future<void> _endPacket({bool autoTriggered = false}) async {
    final session = context.read<SessionProvider>();
    final activeEntries = List<PacketEntry>.from(session.activeBatchEntries);
    if (!session.hasActivePacket || activeEntries.isEmpty) return;

    final endTime = DateTime.now();
    final durationSec =
        endTime.difference(activeEntries.first.startTime).inSeconds;
    final durationLabel = _fmtSecs(durationSec);

    session.setEndingPacket(true);
    session.setProcessing('Enregistrement paquet précédent...');

    bool anyFailed = false;
    int totalQty = 0;

    for (final entry in activeEntries) {
      totalQty += entry.qty;
      final logId = entry.productionLogRecordId;
      if (logId == null || logId.isEmpty) continue;
      try {
        await _airtable.updateProductionLogEndTime(
          recordId: logId,
          endTime: endTime,
          durationSeconds: durationSec,
        );
      } catch (e) {
        anyFailed = true;
        debugPrint('updateProductionLogEndTime failed for $logId: $e');
        if (mounted) {
          await _showErrorDialog('Erreur mise à jour Paquet', e.toString());
        }
      }
    }

    final refreshedEntries = <PacketEntry>[];
    for (final entry in activeEntries) {
      final logId = entry.productionLogRecordId;
      if (logId == null || logId.isEmpty) {
        refreshedEntries.add(entry);
        continue;
      }

      if (entry.targetPaquetTimeSeconds != null &&
          entry.justSalaryPaquetTimeSeconds != null &&
          entry.targetTimeCoutPaquet != null) {
        refreshedEntries.add(entry);
        continue;
      }

      try {
        final metrics = await _airtable.fetchProductionLogMetrics(
          logId,
          attempts: 6,
        );
        final entryIndex = session.packetEntries.indexOf(entry);
        if (entryIndex >= 0) {
          session.setProductionLogMetrics(
            entryIndex,
            targetPaquetTimeSeconds: metrics.targetPaquetTimeSeconds,
            justSalaryPaquetTimeSeconds: metrics.justSalaryPaquetTimeSeconds,
            targetTimeCoutPaquet: metrics.targetTimeCoutPaquet,
          );
        }
        refreshedEntries.add(entry.copyWith(
          targetPaquetTimeSeconds:
              metrics.targetPaquetTimeSeconds ?? entry.targetPaquetTimeSeconds,
          justSalaryPaquetTimeSeconds: metrics.justSalaryPaquetTimeSeconds ??
              entry.justSalaryPaquetTimeSeconds,
          targetTimeCoutPaquet:
              metrics.targetTimeCoutPaquet ?? entry.targetTimeCoutPaquet,
        ));
      } catch (e) {
        debugPrint('ProductionLog metrics refresh failed for $logId: $e');
        refreshedEntries.add(entry);
      }
    }

    final resolvedEntries =
        refreshedEntries.isNotEmpty ? refreshedEntries : activeEntries;

    // ── Record in timeline ─────────────────────────────────────────────
    final targetSecs = resolvedEntries.fold<double>(
      0,
      (sum, entry) =>
          sum +
          (entry.targetPaquetTimeSeconds ??
              _targetSecondsForQty(entry.operation, entry.qty)),
    );
    final justSalSecs = resolvedEntries.fold<double>(
      0,
      (sum, entry) =>
          sum +
          (entry.justSalaryPaquetTimeSeconds ??
              _justSalarySecondsForQty(entry.operation, entry.qty)),
    );

    final batch = _CompletedBatch(
      batchId: resolvedEntries.last.paquet.displayName,
      qty: totalQty,
      durationSeconds: durationSec,
      targetSeconds: targetSecs > 0 ? targetSecs : durationSec * 0.7,
      justSalarySeconds: justSalSecs > 0 ? justSalSecs : durationSec * 1.4,
      completedAt: endTime,
    );

    // ── Earnings animation ─────────────────────────────────────────────
    // Capture previous fraction BEFORE setState changes _totalEarnings
    final prevFrac = _totalEarnings / (_targetDayDA * 1.5);
    final earned = resolvedEntries.fold<double>(
      0,
      (sum, entry) =>
          sum +
          (entry.targetTimeCoutPaquet ??
              (entry.qty * entry.operation.priceOperation)),
    );

    setState(() {
      _completedBatches.add(batch);
      _totalEarnings += earned;
    });

    final newFrac = (_totalEarnings / (_targetDayDA * 1.5)).clamp(0.0, 1.0);

    // Re-create the tween so AnimatedBuilder reads the new range
    _earningsAnim = Tween<double>(begin: prevFrac.clamp(0.0, 1.0), end: newFrac)
        .animate(
            CurvedAnimation(parent: _earningsCtrl, curve: Curves.easeOutCubic));
    _earningsCtrl.forward(from: 0);

    // Scroll timeline to newest card
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_batchScrollCtrl.hasClients) {
        _batchScrollCtrl.animateTo(
          _batchScrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOut,
        );
      }
    });

    _triggerFlash();
    if (!autoTriggered) {
      await _playSound(!anyFailed);
      HapticFeedback.mediumImpact();
    }
    session.clearActivePacket();
    session.setSuccess('Enregistré ✓ — $durationLabel');
    session.setEndingPacket(false);
    if (!autoTriggered) _reclaimFocus();
  }

  // ════════════════════════════════════════════════════════════════════════
  //  END SESSION
  // ════════════════════════════════════════════════════════════════════════
  Future<void> _endSession() async {
    final session = context.read<SessionProvider>();

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => _EndSessionDialog(session: session),
    );
    if (confirmed != true) {
      _reclaimFocus();
      return;
    }

    session.setEndingSession(true);

    if (session.isPaused) {
      final resumed = await _resumePause(showFeedback: false);
      if (!resumed) {
        session.setEndingSession(false);
        _reclaimFocus();
        return;
      }
    }

    // Auto-end the last active paquet before closing the session
    if (session.hasActivePacket) {
      await _endPacket(autoTriggered: true);
    }

    await _closeSewingSetProductionLogIfNeeded(endTime: DateTime.now());

    final sewingSetId = session.currentSewingSet?.recordId ?? '';
    if (sewingSetId.isNotEmpty) {
      try {
        await _airtable.updateSewingSetEndTime(
          sewingSetRecordId: sewingSetId,
          endTime: DateTime.now(),
        );
      } catch (e) {
        debugPrint('updateSewingSetEndTime failed: $e');
      }
    }

    await Future.delayed(const Duration(milliseconds: 300));
    final total = session.grandTotalQty;
    session.logoutEmployee();
    session.setEndingSession(false);

    // Reset earnings bar
    setState(() {
      _completedBatches.clear();
      _totalEarnings = 0;
    });
    _earningsAnim = Tween<double>(begin: 0.0, end: 0.0).animate(
        CurvedAnimation(parent: _earningsCtrl, curve: Curves.easeOutCubic));
    _earningsCtrl.value = 0;

    _slideCtrl.forward(from: 0);
    if (mounted) _showToast('Session terminée · $total pièces', _kGreen);
    _reclaimFocus();
  }

  // ════════════════════════════════════════════════════════════════════════
  //  HELPERS
  // ════════════════════════════════════════════════════════════════════════
  Future<void> _showErrorDialog(String title, String body) async {
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: _kRed)),
        title: Text(title,
            style: TextStyle(color: _text, fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(
            child: SelectableText(body,
                style: TextStyle(color: _dim, fontSize: 12))),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK', style: TextStyle(color: _kBlue))),
        ],
      ),
    );
  }

  void _showToast(String msg, Color color) {
    final overlay = Overlay.of(context);
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        top: 18,
        left: 100,
        right: 100,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withOpacity(0.5)),
              boxShadow: [
                BoxShadow(color: color.withOpacity(0.25), blurRadius: 20)
              ],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.check_circle_rounded, color: color, size: 18),
              const SizedBox(width: 10),
              Text(msg,
                  style: TextStyle(
                      color: _text, fontSize: 14, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    Future.delayed(const Duration(seconds: 3), entry.remove);
  }

  Future<void> _copyDeviceId() async {
    final session = context.read<SessionProvider>();
    await Clipboard.setData(ClipboardData(text: session.deviceId));
    if (!mounted) return;
    _showToast('Device ID copié', _kBlue);
  }

  static String _fmtSecs(int secs) {
    if (secs <= 0) return '—';
    final m = secs ~/ 60;
    final s = secs % 60;
    return m > 0 ? '${m}m ${s.toString().padLeft(2, '0')}s' : '${s}s';
  }

  double _targetSecondsPerPiece(Operation? op) {
    if (op == null) return 0;
    if (op.standardTime > 0) return op.standardTime;
    if (op.primaryTime > 0) return op.primaryTime;
    return 0;
  }

  double _justSalarySecondsPerPiece(Operation? op) {
    if (op == null) return 0;
    if (op.primaryTime > 0) return op.primaryTime;
    if (op.standardTime > 0) return op.standardTime;
    return 0;
  }

  double _targetSecondsForQty(Operation? op, int qty) {
    final perPiece = _targetSecondsPerPiece(op);
    return perPiece > 0 && qty > 0 ? perPiece * qty : 0;
  }

  double _justSalarySecondsForQty(Operation? op, int qty) {
    final perPiece = _justSalarySecondsPerPiece(op);
    return perPiece > 0 && qty > 0 ? perPiece * qty : 0;
  }

  String _pauseProductionLogType(String reason) {
    return reason.trim().toLowerCase() == 'repos' ? 'Repos' : 'Pause';
  }

  Future<String> _createStatusProductionLog({
    required String type,
    required DateTime startedAt,
  }) async {
    final session = context.read<SessionProvider>();
    final employee = session.currentEmployee;
    final operation = session.sessionOperation;
    if (employee == null || operation == null) {
      throw Exception('Session incomplète pour Production Log $type');
    }

    return _airtable.createProductionLog(
      ProductionLog(
        employeeRecordId: employee.recordId,
        employeeName: employee.name,
        machineRecordId: session.machineRecordId,
        employeeDayRecordId: session.currentEmployeeDay?.recordId ?? '',
        paquetRecordId: '',
        paquetName: '',
        operationRecordId: operation.recordId,
        operationName: operation.displayName,
        qtyPaquet: 0,
        startTime: startedAt,
        sewingSetRecordId: session.currentSewingSet?.recordId ?? '',
        type: type,
      ),
    );
  }

  Future<void> _closeSewingSetProductionLogIfNeeded({
    required DateTime endTime,
  }) async {
    final session = context.read<SessionProvider>();
    final logId = session.sewingSetProductionLogId;
    final startedAt = session.sewingSetProductionLogStartTime;
    if (logId == null || logId.isEmpty) return;

    await _airtable.updateProductionLogEndTime(
      recordId: logId,
      endTime: endTime,
      durationSeconds:
          startedAt == null ? 0 : endTime.difference(startedAt).inSeconds,
    );
    session.clearSewingSetProductionLog();
  }

  Future<void> _showInvalidOperationDialog(Operation operation) async {
    if (!mounted) return;
    await _showErrorDialog(
      'Opération invalide',
      'L\'opération "${operation.displayName}" ne peut pas démarrer.\n\n'
          'Temps standard: ${operation.standardTime > 0 ? operation.standardTime.toStringAsFixed(1) : '0'}\n'
          'Temps prime: ${operation.primaryTime > 0 ? operation.primaryTime.toStringAsFixed(1) : '0'}\n'
          'Prix opération: ${operation.priceOperation > 0 ? operation.priceOperation.toStringAsFixed(2) : '0'}\n\n'
          'Complétez les valeurs dans Airtable avant de scanner un paquet.',
    );
  }

  // ════════════════════════════════════════════════════════════════════════
  //  ARTICLE + OPERATION PICKER DIALOG
  // ════════════════════════════════════════════════════════════════════════
  Future<(Article, Operation)?> _showArticleOperationPicker() async {
    // Use cached articles if available — no network call needed
    List<Article> articles = CacheService.instance.articles;
    if (articles.isEmpty) {
      try {
        articles = await _airtable.fetchArticles();
        await CacheService.instance.saveArticles(articles);
      } catch (e) {
        if (mounted) {
          context.read<SessionProvider>().setError('Erreur articles: $e');
        }
        return null;
      }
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
      barrierColor: Colors.black87,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        Future<void> onArticleSelected(Article art) async {
          setS(() {
            selectedArticle = art;
            selectedOperation = null;
            operations = [];
            loadingOps = true;
            opQuery = '';
          });
          try {
            final ops = await _airtable.fetchOperationsForArticle(art.recordId);
            setS(() {
              operations = ops;
              loadingOps = false;
            });
          } catch (_) {
            setS(() => loadingOps = false);
          }
        }

        final filteredArts = articleQuery.isEmpty
            ? articles
            : articles
                .where((a) =>
                    a.name.toLowerCase().contains(articleQuery.toLowerCase()))
                .toList();
        final filteredOps = opQuery.isEmpty
            ? operations
            : operations
                .where((o) =>
                    o.displayName.toLowerCase().contains(opQuery.toLowerCase()))
                .toList();

        return Dialog(
          backgroundColor: _kSurface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: _kBorder)),
          child: SizedBox(
            width: 800,
            height: 520,
            child: Column(children: [
              // ── Header ────────────────────────────────────────────────
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: const BoxDecoration(
                  color: _kCard,
                  borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20)),
                  border: Border(bottom: BorderSide(color: _kBorder)),
                ),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppThemeData.primary.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.inventory_2_rounded,
                        color: AppThemeData.primary, size: 22),
                  ),
                  const SizedBox(width: 14),
                  const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('SÉLECTION ARTICLE & OPÉRATION',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: _kText,
                                letterSpacing: 1)),
                        Text('Choisissez l\'article puis l\'opération',
                            style: TextStyle(fontSize: 12, color: _kDim)),
                      ]),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.of(ctx).pop(null),
                    child:
                        const Icon(Icons.close_rounded, color: _kDim, size: 22),
                  ),
                ]),
              ),

              // ── Two-column list ───────────────────────────────────────
              Expanded(
                child: Row(children: [
                  // Articles
                  Expanded(
                      child: Column(children: [
                    _pickerSearchBar(
                        'Rechercher article...',
                        AppThemeData.primary,
                        (v) => setS(() => articleQuery = v)),
                    Expanded(
                        child: ListView.builder(
                      itemCount: filteredArts.length,
                      itemBuilder: (_, i) {
                        final art = filteredArts[i];
                        final sel = selectedArticle?.recordId == art.recordId;
                        return GestureDetector(
                          onTap: () => onArticleSelected(art),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: sel
                                  ? AppThemeData.primary.withOpacity(0.2)
                                  : _kCard,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: sel
                                      ? AppThemeData.primary
                                      : _kBorder.withOpacity(0.4)),
                            ),
                            child: Text(art.name,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: sel
                                        ? AppThemeData.primaryLight
                                        : _kText)),
                          ),
                        );
                      },
                    )),
                  ])),

                  const VerticalDivider(color: _kBorder, width: 1),

                  // Operations
                  Expanded(
                      child: Column(children: [
                    _pickerSearchBar('Rechercher opération...',
                        AppThemeData.accent, (v) => setS(() => opQuery = v)),
                    Expanded(
                        child: selectedArticle == null
                            ? const Center(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                    Icon(Icons.arrow_back_rounded,
                                        color: _kDim, size: 28),
                                    SizedBox(height: 8),
                                    Text("Choisir un article\nd'abord",
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            color: _kDim, fontSize: 13)),
                                  ]))
                            : loadingOps
                                ? const Center(
                                    child: CircularProgressIndicator(
                                        color: AppThemeData.accent,
                                        strokeWidth: 2))
                                : filteredOps.isEmpty
                                    ? const Center(
                                        child: Text('Aucune opération',
                                            style: TextStyle(color: _kDim)))
                                    : ListView.builder(
                                        itemCount: filteredOps.length,
                                        itemBuilder: (_, i) {
                                          final op = filteredOps[i];
                                          final isReady = op.isProductionReady;
                                          final sel =
                                              selectedOperation?.recordId ==
                                                  op.recordId;
                                          return GestureDetector(
                                            onTap: isReady
                                                ? () => setS(() =>
                                                    selectedOperation = op)
                                                : () async {
                                                    await _showInvalidOperationDialog(
                                                        op);
                                                  },
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                  milliseconds: 200),
                                              margin:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 3),
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(
                                                gradient: sel
                                                    ? const LinearGradient(
                                                        colors: [
                                                            AppThemeData.accent,
                                                            Color(0xFFFF9500)
                                                          ])
                                                    : const LinearGradient(
                                                        colors: [
                                                            _kCard,
                                                            _kCard
                                                          ]),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border: Border.all(
                                                    color: sel
                                                        ? AppThemeData.accent
                                                        : _kBorder
                                                            .withOpacity(0.4)),
                                              ),
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(children: [
                                                      Expanded(
                                                        child: Text(
                                                            op.displayName,
                                                            style: TextStyle(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: sel
                                                                    ? Colors
                                                                        .white
                                                                    : isReady
                                                                        ? _kText
                                                                        : _kDim)),
                                                      ),
                                                      if (!isReady)
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal: 6,
                                                                  vertical: 2),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: _kRed
                                                                .withOpacity(
                                                                    0.14),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        999),
                                                            border: Border.all(
                                                              color: _kRed
                                                                  .withOpacity(
                                                                      0.3),
                                                            ),
                                                          ),
                                                          child: const Text(
                                                            'CONFIG',
                                                            style: TextStyle(
                                                              color: _kRed,
                                                              fontSize: 9,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w900,
                                                            ),
                                                          ),
                                                        ),
                                                    ]),
                                                    if (op.standardTime > 0)
                                                      Text(
                                                          'Std: ${op.standardTime.toStringAsFixed(1)}s/pièce',
                                                          style: TextStyle(
                                                              fontSize: 10,
                                                              color: sel
                                                                  ? Colors
                                                                      .white70
                                                                  : _kDim)),
                                                    if (!isReady)
                                                      Text(
                                                        'Temps ou prix Airtable manquant',
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          color: sel
                                                              ? Colors.white70
                                                              : _kRed,
                                                        ),
                                                      ),
                                                  ]),
                                            ),
                                          );
                                        })),
                  ])),
                ]),
              ),

              // ── START button ──────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: _kBorder))),
                child: GestureDetector(
                  onTap: (selectedArticle != null &&
                          selectedOperation != null &&
                          selectedOperation!.isProductionReady)
                      ? () => Navigator.of(ctx)
                          .pop((selectedArticle!, selectedOperation!))
                      : null,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      gradient: (selectedArticle != null &&
                              selectedOperation != null &&
                              selectedOperation!.isProductionReady)
                          ? const LinearGradient(
                              colors: [
                                  AppThemeData.primary,
                                  AppThemeData.accent
                                ],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight)
                          : const LinearGradient(colors: [_kBorder, _kBorder]),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: (selectedArticle != null &&
                              selectedOperation != null &&
                              selectedOperation!.isProductionReady)
                          ? [
                              BoxShadow(
                                  color: AppThemeData.primary.withOpacity(0.35),
                                  blurRadius: 16,
                                  offset: const Offset(0, 4))
                            ]
                          : [],
                    ),
                    child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.play_arrow_rounded,
                              color: Colors.white, size: 22),
                          SizedBox(width: 10),
                          Text('DÉMARRER LA SESSION',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: 1.5)),
                        ]),
                  ),
                ),
              ),
            ]),
          ),
        );
      }),
    );
  }

  Widget _pickerSearchBar(
      String hint, Color iconColor, ValueChanged<String> onChanged) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _kBorder))),
      child: TextField(
        style: const TextStyle(color: _kText, fontSize: 13),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: _kDim, fontSize: 12),
          prefixIcon: Icon(Icons.search_rounded, color: iconColor, size: 18),
          filled: true,
          fillColor: _kCard,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kBorder)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kBorder)),
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
        ),
        onChanged: onChanged,
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════
  //  ROOT BUILD — adapts to portrait (phone) and landscape (tablet/phone)
  // ════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final d = _Dims(context); // computed fresh every build from MediaQuery
    return Focus(
      focusNode: _barcodeFocus,
      autofocus: true,
      onKeyEvent: _onScannerKeyEvent,
      child: GestureDetector(
        onTap: _reclaimFocus,
        child: Scaffold(
          backgroundColor: _bg,
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          _bg,
                          _surface.withOpacity(0.92),
                          _bg,
                        ],
                        stops: const [0.0, 0.52, 1.0],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: -90,
                  right: -40,
                  child: IgnorePointer(
                    child: Container(
                      width: 260,
                      height: 260,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            AppThemeData.accent.withOpacity(0.10),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 100,
                  left: -50,
                  child: IgnorePointer(
                    child: Container(
                      width: 220,
                      height: 220,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            AppThemeData.primary.withOpacity(0.08),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Consumer<SessionProvider>(
                  builder: (_, session, __) => AnimatedBuilder(
                    animation: _flashAnim,
                    builder: (_, child) => ColoredBox(
                      color: _kGreen.withOpacity(_flashAnim.value * 0.04),
                      child: child,
                    ),
                    child: SlideTransition(
                      position: _slideAnim,
                      child: d.isLandscape
                          ? _buildLandscapeLayout(session, d)
                          : _buildPortraitLayout(session, d),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── LANDSCAPE layout ─────────────────────────────────────────────────────
  Widget _buildLandscapeLayout(SessionProvider session, _Dims d) {
    return Column(children: [
      _buildTopBar(session, d),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            flex: 7,
            child: Column(children: [
              Expanded(child: _buildProgressZone(session, d)),
              _buildBottomZone(session, d),
            ]),
          ),
          _buildEarningsBar(session, d),
        ]),
      ),
      SizedBox(height: d.cameraH, child: _buildCameraStrip(session)),
    ]);
  }

  // ── PORTRAIT layout ───────────────────────────────────────────────────────
  Widget _buildPortraitLayout(SessionProvider session, _Dims d) {
    return Column(children: [
      _buildTopBar(session, d),
      _buildEarningsStripPortrait(session, d),
      Expanded(child: _buildProgressZone(session, d)),
      SizedBox(height: d.cameraH, child: _buildCameraStrip(session)),
      _buildBottomZone(session, d),
    ]);
  }

  double _activePacketEarnings(SessionProvider session) {
    final entry = session.currentPacketEntry;
    if (!session.hasActivePacket || entry == null) return 0;
    return entry.targetTimeCoutPaquet ??
        (entry.qty * entry.operation.priceOperation);
  }

  /// Compact horizontal earnings bar for portrait mode.
  /// Shows: current DA (animated) + mini progress bar + thresholds.
  Widget _buildEarningsStripPortrait(SessionProvider session, _Dims d) {
    return Container(
      height: d.earningsStripH,
      margin: EdgeInsets.fromLTRB(
          d.isTablet ? 18 : 10, d.isTablet ? 10 : 5, d.isTablet ? 18 : 10, 0),
      padding: EdgeInsets.symmetric(
          horizontal: d.isTablet ? 18 : 10, vertical: d.isTablet ? 10 : 5),
      decoration: _panelDecoration(d, accent: _kBlue, elevated: true),
      child: AnimatedBuilder(
        animation: _earningsAnim,
        builder: (_, __) {
          final maxDA = _targetDayDA * 1.5;
          final disp =
              ((_earningsAnim.value * maxDA) + _activePacketEarnings(session))
                  .clamp(0.0, double.infinity);
          final c = disp >= _targetDayDA
              ? _kGold
              : disp >= _realSalaryDA
                  ? _kGreen
                  : _kBlue;
          final realFrac = (_realSalaryDA / maxDA).clamp(0.0, 1.0);
          final targFrac = (_targetDayDA / maxDA).clamp(0.0, 1.0);
          final fillFrac = (disp / maxDA).clamp(0.0, 1.0);

          return Row(children: [
            // Label
            Text('GAINS',
                style: TextStyle(
                    fontSize: d.isTablet ? 12 : 9,
                    fontWeight: FontWeight.w900,
                    color: _dim,
                    letterSpacing: d.isTablet ? 2.2 : 1.5)),
            SizedBox(width: d.isTablet ? 12 : 8),
            // Amount
            Text('${disp.toStringAsFixed(0)} DA',
                style: TextStyle(
                    fontSize: d.isTablet ? 20 : 13,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'monospace',
                    color: c)),
            SizedBox(width: d.isTablet ? 14 : 10),
            // Horizontal progress bar
            Expanded(
              child: LayoutBuilder(builder: (_, box) {
                final w = box.maxWidth;
                return Stack(children: [
                  // Background
                  Container(
                    height: d.isTablet ? 12 : 8,
                    decoration: BoxDecoration(
                      color: _kCard,
                      borderRadius: BorderRadius.circular(d.isTablet ? 8 : 4),
                      border: Border.all(color: _kBorder),
                    ),
                  ),
                  // Fill
                  Container(
                    height: d.isTablet ? 12 : 8,
                    width: (w * fillFrac).clamp(0.0, w),
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(d.isTablet ? 8 : 4),
                      boxShadow: [
                        BoxShadow(color: c.withOpacity(0.5), blurRadius: 6)
                      ],
                    ),
                  ),
                  // Real salary marker
                  Positioned(
                    left: (w * realFrac - 1).clamp(0, w - 2),
                    top: 0,
                    bottom: 0,
                    width: 2,
                    child: Container(color: _kBlue.withOpacity(0.8)),
                  ),
                  // Target marker
                  Positioned(
                    left: (w * targFrac - 1).clamp(0, w - 2),
                    top: 0,
                    bottom: 0,
                    width: 2,
                    child: Container(color: _kGold.withOpacity(0.8)),
                  ),
                ]);
              }),
            ),
            SizedBox(width: d.isTablet ? 12 : 8),
            // Goal
            Text('/ ${_targetDayDA.round()} DA',
                style: TextStyle(fontSize: d.isTablet ? 12 : 9, color: _dim)),
          ]);
        },
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════════
  //  ZONE 1 — TOP INFO BAR
  // ════════════════════════════════════════════════════════════════════════
  Widget _buildTopBar(SessionProvider session, _Dims d) {
    final isNarrow = !d.topShowMachine; // narrow = phone portrait
    final currentOperation =
        session.currentPacketEntry?.operation ?? session.sessionOperation;
    final targetPerPiece = _targetSecondsPerPiece(currentOperation);

    return Container(
      height: d.topBarH,
      padding: EdgeInsets.symmetric(horizontal: d.topPadH),
      decoration: BoxDecoration(
        color: _surface.withOpacity(0.92),
        border: Border(
          bottom: BorderSide(
            color: AppThemeData.primary.withOpacity(0.2),
            width: d.panelStroke,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(children: [
        // ── Clock ────────────────────────────────────────────────────────
        ValueListenableBuilder<DateTime>(
          valueListenable: _clock,
          builder: (_, now, __) => Text(
            '${now.hour.toString().padLeft(2, '0')}:'
            '${now.minute.toString().padLeft(2, '0')}:'
            '${now.second.toString().padLeft(2, '0')}',
            style: TextStyle(
                fontSize: d.topClockSize,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w900,
                color: _kGold,
                letterSpacing: d.isTablet ? 1.6 : 1),
          ),
        ),
        SizedBox(width: d.isTablet ? 14 : 10),
        const _VDivider(),
        SizedBox(width: d.isTablet ? 14 : 10),

        // ── Employee ─────────────────────────────────────────────────────
        Icon(Icons.person_rounded, color: _dim, size: d.isTablet ? 20 : 14),
        SizedBox(width: d.isTablet ? 8 : 4),
        Flexible(
          child: Text(
            session.currentEmployee?.name ?? '— Badge requis —',
            style: TextStyle(
                fontSize: d.topNameSize,
                fontWeight: FontWeight.w700,
                color: session.currentEmployee != null ? _text : _dim),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),

        if (!isNarrow) ...[
          SizedBox(width: d.isTablet ? 14 : 10),
          const _VDivider(),
          SizedBox(width: d.isTablet ? 14 : 10),
          // ── Machine ────────────────────────────────────────────────────
          Icon(Icons.precision_manufacturing_rounded,
              color: _dim, size: d.isTablet ? 20 : 14),
          SizedBox(width: d.isTablet ? 8 : 4),
          Text(
            session.machineRegistered ? session.machineId : 'NON ENREG.',
            style: TextStyle(
                fontSize: d.isTablet ? 16 : 12,
                fontWeight: FontWeight.w700,
                color: session.machineRegistered
                    ? AppThemeData.primaryLight
                    : _kRed),
          ),
        ],

        // ── Center: article · operation (hidden on very narrow) ───────
        if (!isNarrow) ...[
          const Spacer(),
          if (session.sessionArticle != null) ...[
            _topPill(session.sessionArticle!.name, AppThemeData.primary,
                AppThemeData.primaryLight, d),
            SizedBox(width: d.isTablet ? 10 : 6),
          ],
          if (session.sessionOperation != null) ...[
            _topPill(session.sessionOperation!.displayName, AppThemeData.accent,
                AppThemeData.accent, d),
            SizedBox(width: d.isTablet ? 10 : 6),
            if (targetPerPiece > 0) ...[
              Icon(Icons.timer_rounded,
                  color: _dim, size: d.isTablet ? 18 : 13),
              SizedBox(width: d.isTablet ? 6 : 3),
              Text(
                '${targetPerPiece.toStringAsFixed(0)}s/p',
                style: TextStyle(
                    fontSize: d.isTablet ? 16 : 12,
                    fontWeight: FontWeight.w800,
                    color: _kGreen),
              ),
            ],
          ],
        ],

        const Spacer(),

        // ── Right: totals ─────────────────────────────────────────────
        if (session.hasActivePacket) ...[
          _infoChip(Icons.inventory_2_rounded, '${session.grandTotalQty}',
              'PCS', _kBlue, d),
          SizedBox(width: d.isTablet ? 10 : 6),
          if (!isNarrow) ...[
            _infoChip(Icons.layers_rounded, '${session.packetEntries.length}',
                'PAQ', AppThemeData.primaryLight, d),
            SizedBox(width: d.isTablet ? 12 : 8),
          ],
        ],

        // ── Device ID warning ─────────────────────────────────────────
        if (!session.machineRegistered)
          GestureDetector(
            onTap: _copyDeviceId,
            child: Container(
              padding: EdgeInsets.symmetric(
                  horizontal: d.isTablet ? 10 : 7,
                  vertical: d.isTablet ? 6 : 3),
              decoration: BoxDecoration(
                color: _kRed.withOpacity(0.1),
                borderRadius: BorderRadius.circular(d.isTablet ? 10 : 6),
                border: Border.all(color: _kRed.withOpacity(0.4)),
              ),
              child: Row(children: [
                Icon(Icons.warning_amber_rounded,
                    color: _kRed, size: d.isTablet ? 18 : 12),
                SizedBox(width: d.isTablet ? 6 : 3),
                Text('ID',
                    style: TextStyle(
                        fontSize: d.isTablet ? 13 : 10,
                        fontWeight: FontWeight.w800,
                        color: _kRed)),
              ]),
            ),
          ),

        if (session.currentEmployee != null) ...[
          SizedBox(width: d.isTablet ? 10 : 6),
          GestureDetector(
            onTap: () async {
              await _openHistoryForEmployee(session.currentEmployee!);
              _reclaimFocus();
            },
            child: Container(
              padding: EdgeInsets.symmetric(
                  horizontal: d.isTablet ? 12 : 8,
                  vertical: d.isTablet ? 8 : 5),
              decoration: BoxDecoration(
                color: _kGold.withOpacity(0.1),
                borderRadius: BorderRadius.circular(d.isTablet ? 10 : 7),
                border: Border.all(color: _kGold.withOpacity(0.28)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.history_rounded,
                    color: _kGold,
                    size: 15,
                  ),
                  if (!isNarrow) ...[
                    SizedBox(width: d.isTablet ? 8 : 5),
                    Text(
                      'HISTORIQUE',
                      style: TextStyle(
                        fontSize: d.isTablet ? 13 : 10,
                        fontWeight: FontWeight.w900,
                        color: _kGold,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],

        SizedBox(width: d.isTablet ? 10 : 6),
        // ── Admin button ──────────────────────────────────────────────
        GestureDetector(
          onTap: _openAdminPage,
          child: Container(
            padding: EdgeInsets.all(d.isTablet ? 10 : 5),
            decoration: BoxDecoration(
              color: _kBlue.withOpacity(0.08),
              borderRadius: BorderRadius.circular(d.isTablet ? 10 : 7),
              border: Border.all(color: _kBlue.withOpacity(0.25)),
            ),
            child: Icon(
              Icons.admin_panel_settings_rounded,
              color: _kBlue,
              size: d.isTablet ? 22 : 16,
            ),
          ),
        ),
        SizedBox(width: d.isTablet ? 10 : 6),
        GestureDetector(
          onTap: () {
            widget.onToggleTheme();
            _reclaimFocus();
          },
          child: Icon(
            _theme.isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            color: _dim,
            size: d.isTablet ? 24 : 18,
          ),
        ),
      ]),
    );
  }

  Widget _topPill(String text, Color bg, Color fg, _Dims d) => Container(
        padding: EdgeInsets.symmetric(
            horizontal: d.isTablet ? 14 : 10, vertical: d.isTablet ? 7 : 4),
        decoration: BoxDecoration(
          color: bg.withOpacity(0.12),
          borderRadius: BorderRadius.circular(d.isTablet ? 10 : 6),
          border: Border.all(color: bg.withOpacity(0.3)),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: d.isTablet ? 15 : 12,
                fontWeight: FontWeight.w700,
                color: fg)),
      );

  Widget _infoChip(IconData icon, String val, String label, Color c, _Dims d) =>
      Container(
        padding: EdgeInsets.symmetric(
            horizontal: d.isTablet ? 14 : 10, vertical: d.isTablet ? 7 : 4),
        decoration: BoxDecoration(
          color: c.withOpacity(0.1),
          borderRadius: BorderRadius.circular(d.isTablet ? 12 : 8),
          border: Border.all(color: c.withOpacity(0.3)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: c, size: d.isTablet ? 20 : 14),
          SizedBox(width: d.isTablet ? 8 : 5),
          Text(val,
              style: TextStyle(
                  fontSize: d.isTablet ? 20 : 15,
                  fontWeight: FontWeight.w800,
                  color: c,
                  fontFamily: 'monospace')),
          SizedBox(width: d.isTablet ? 5 : 3),
          Text(label,
              style: TextStyle(
                  fontSize: d.isTablet ? 11 : 9,
                  fontWeight: FontWeight.w700,
                  color: c.withOpacity(0.7),
                  letterSpacing: 0.5)),
        ]),
      );

  // ════════════════════════════════════════════════════════════════════════
  //  ZONE 2 — CENTRAL PROGRESS BAR ZONE
  // ════════════════════════════════════════════════════════════════════════
  Widget _buildProgressZone(SessionProvider session, _Dims d) {
    final currentEntry = session.currentPacketEntry;
    final currentOperation =
        currentEntry?.operation ?? session.sessionOperation;
    // Use ACTIVE paquet qty (not cumulative session total) for time targets
    final activeQty = session.hasActivePacket ? currentEntry?.qty ?? 0 : 0;
    final targetSec = currentEntry?.targetPaquetTimeSeconds ??
        _targetSecondsForQty(currentOperation, activeQty);
    final justSalSec = currentEntry?.justSalaryPaquetTimeSeconds ??
        _justSalarySecondsForQty(currentOperation, activeQty);

    return Container(
      margin: EdgeInsets.fromLTRB(
          d.progressPadV + 6, d.progressPadH, d.progressPadV, d.progressPadV),
      padding: EdgeInsets.fromLTRB(
          d.progressPadH, d.progressPadH, d.progressPadH, d.progressPadV),
      decoration: _panelDecoration(
        d,
        accent: session.isPaused
            ? (session.isStop ? _kRed : _kOrange)
            : AppThemeData.primary,
        elevated: true,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header row — uses Wrap so tags never overflow ─────────────
          _buildProgressHeader(session, activeQty, targetSec, justSalSec, d),
          SizedBox(height: d.isTablet ? 14 : 8),

          // ── Progress bar — takes all available height ─────────────────
          Expanded(child: _buildProgressBar(session, targetSec, justSalSec)),

          SizedBox(height: d.isTablet ? 10 : 6),

          // ── Status row ───────────────────────────────────────────────
          _buildStatusRow(session, d),
        ],
      ),
    );
  }

  Widget _buildProgressHeader(SessionProvider session, int activeQty,
      double targetSec, double justSalSec, _Dims d) {
    final currentEntry = session.currentPacketEntry;
    if (!session.hasActivePacket || currentEntry == null) {
      return Text('— EN ATTENTE DE SCAN —',
          style: TextStyle(
              fontSize: d.batchNameSz,
              fontWeight: FontWeight.w700,
              color: _dim,
              letterSpacing: 1));
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Wrap(
            spacing: 5,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                currentEntry.paquet.displayName.toUpperCase(),
                style: TextStyle(
                    fontSize: d.batchNameSz,
                    fontWeight: FontWeight.w900,
                    color: _text,
                    letterSpacing: 1),
              ),
              _Tag('$activeQty PCS', _kBlue, d.tagFontSz),
              if (session.isPaused)
                _Tag(
                  session.isStop
                      ? 'STOP: ${session.activePauseReason ?? 'ACTIF'}'
                      : 'PAUSE: ${session.activePauseReason ?? 'ACTIVE'}',
                  session.isStop ? _kRed : _kOrange,
                  d.tagFontSz,
                ),
              if (targetSec > 0)
                _Tag('CIBLE: ${_fmtSecs(targetSec.round())}', _kGreen,
                    d.tagFontSz),
              if (justSalSec > 0)
                _Tag('SEUIL: ${_fmtSecs(justSalSec.round())}', _kOrange,
                    d.tagFontSz),
            ],
          ),
        ),
        const SizedBox(width: 6),
        AnimatedBuilder(
          animation: _clock,
          builder: (_, __) =>
              _buildPerfEmoji(session, targetSec, justSalSec, d),
        ),
      ],
    );
  }

  Widget _buildPerfEmoji(
      SessionProvider session, double targetSec, double justSalSec, _Dims d) {
    final elapsed = session.activePacketElapsedSeconds;
    String emoji;
    Color color;
    String label;
    if (session.isStop) {
      emoji = '🛑';
      color = _kRed;
      label = d.isTablet ? 'EN STOP' : 'STOP';
    } else if (session.isPaused) {
      emoji = '⏸';
      color = _kOrange;
      label = d.isTablet ? 'EN PAUSE' : 'PAUSE';
    } else if (targetSec <= 0 || elapsed <= targetSec) {
      emoji = '🙂';
      color = _kGreen;
      label = d.isTablet ? 'DANS LE VERT' : 'VERT';
    } else if (justSalSec <= 0 || elapsed <= justSalSec) {
      emoji = '😐';
      color = _kOrange;
      label = d.isTablet ? 'RALENTI' : 'LENT';
    } else {
      emoji = '⚠️';
      color = _kRed;
      label = d.isTablet ? 'EN RETARD' : 'RETARD';
    }
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: d.isTablet ? 12 : 8, vertical: d.isTablet ? 5 : 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(d.isTablet ? 22 : 20),
        border: Border.all(color: color.withOpacity(0.4)),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.14),
            blurRadius: d.isTablet ? 14 : 8,
          ),
        ],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(emoji, style: TextStyle(fontSize: d.isTablet ? 18 : 14)),
        const SizedBox(width: 5),
        Text(label,
            style: TextStyle(
                fontSize: d.isTablet ? 11 : 9,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: 1)),
      ]),
    );
  }

  /// The main tri-color progress bar with animated fill + cursor + timer.
  /// Everything inside is driven by AnimatedBuilder(_clock) so it repaints
  /// every second without triggering a full widget rebuild.
  Widget _buildProgressBar(
      SessionProvider session, double targetSec, double justSalSec) {
    // Total bar width = 150 % of "just salary" duration so there is red room
    final redEndSec = justSalSec > 0 ? justSalSec * 1.5 : 300.0;

    // Stable segment fractions — computed once per build, not per second
    final fracG =
        targetSec > 0 ? (targetSec / redEndSec).clamp(0.0, 1.0) : 0.50;
    final fracO = justSalSec > 0
        ? ((justSalSec - targetSec) / redEndSec).clamp(0.0, 1.0)
        : 0.20;
    final fracR = (1.0 - fracG - fracO).clamp(0.01, 1.0);

    return LayoutBuilder(builder: (_, box) {
      final w = box.maxWidth;
      final h = box.maxHeight;
      // Clamp timer font — never smaller than 28 or larger than 90
      final timerFont = (h *
              (MediaQuery.of(context).size.shortestSide >= 600 ? 0.48 : 0.44))
          .clamp(28.0,
              MediaQuery.of(context).size.shortestSide >= 600 ? 124.0 : 90.0);

      return AnimatedBuilder(
        animation: _clock, // redraws every second
        builder: (_, __) {
          final elapsed = session.hasActivePacket
              ? session.activePacketElapsedSeconds.toDouble()
              : 0.0;
          final frac = (elapsed / redEndSec).clamp(0.0, 1.0);
          final barColor = frac <= fracG
              ? _kGreen
              : frac <= fracG + fracO
                  ? _kOrange
                  : _kRed;

          return Stack(clipBehavior: Clip.hardEdge, children: [
            // ── Segment backgrounds (always visible) ─────────────────
            Positioned.fill(
              child: Row(children: [
                Flexible(
                  flex: (fracG * 1000).round(),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Color(0xFF0D2E14),
                      borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(10),
                          bottomLeft: Radius.circular(10)),
                    ),
                    alignment: Alignment.center,
                    child: _SegLabel(
                        'VERT', _kGreen, '0 → ${_fmtSecs(targetSec.round())}'),
                  ),
                ),
                Flexible(
                  flex: (fracO * 1000).round(),
                  child: Container(
                    color: const Color(0xFF2E1E04),
                    alignment: Alignment.center,
                    child: _SegLabel('ORANGE', _kOrange,
                        '${_fmtSecs(targetSec.round())} → ${_fmtSecs(justSalSec.round())}'),
                  ),
                ),
                Flexible(
                  flex: (fracR * 1000).round(),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Color(0xFF2E0A0A),
                      borderRadius: BorderRadius.only(
                          topRight: Radius.circular(10),
                          bottomRight: Radius.circular(10)),
                    ),
                    alignment: Alignment.center,
                    child: _SegLabel(
                        'ROUGE', _kRed, '> ${_fmtSecs(justSalSec.round())}'),
                  ),
                ),
              ]),
            ),

            // ── Animated fill overlay ─────────────────────────────────
            if (session.hasActivePacket)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: (w * frac).clamp(0.0, w),
                child: Container(
                  decoration: BoxDecoration(
                    color: barColor.withOpacity(0.22),
                    borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(10),
                        bottomLeft: Radius.circular(10)),
                  ),
                ),
              ),

            // ── Moving cursor line ────────────────────────────────────
            if (session.hasActivePacket)
              Positioned(
                left: (w * frac - 1.5).clamp(0.0, w - 3),
                top: 0,
                bottom: 0,
                width: 3,
                child: Container(
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(2),
                    boxShadow: [
                      BoxShadow(
                          color: barColor.withOpacity(0.85),
                          blurRadius: 10,
                          spreadRadius: 1)
                    ],
                  ),
                ),
              ),

            // ── Zone boundary markers (inside bar) ────────────────────
            if (targetSec > 0) ...[
              Positioned(
                left: (w * fracG - 1).clamp(0.0, w - 2),
                top: 0,
                bottom: 0,
                width: 2,
                child: Container(color: _kGreen.withOpacity(0.5)),
              ),
              Positioned(
                left: (w * fracG - 38).clamp(2.0, w - 42),
                top: 6,
                child: _markerLabel(_fmtSecs(targetSec.round()), _kGreen),
              ),
            ],
            if (justSalSec > 0) ...[
              Positioned(
                left: (w * (fracG + fracO) - 1).clamp(0.0, w - 2),
                top: 0,
                bottom: 0,
                width: 2,
                child: Container(color: _kOrange.withOpacity(0.5)),
              ),
              Positioned(
                left: (w * (fracG + fracO) - 38).clamp(2.0, w - 42),
                top: 6,
                child: _markerLabel(_fmtSecs(justSalSec.round()), _kOrange),
              ),
            ],

            // ── Large central elapsed timer ───────────────────────────
            if (session.hasActivePacket)
              Positioned.fill(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (session.isPaused) ...[
                        Text(
                          session.isStop ? 'STOP' : 'PAUSE',
                          style: TextStyle(
                            fontSize: (timerFont * 0.28).clamp(12.0, 24.0),
                            fontWeight: FontWeight.w900,
                            letterSpacing: 4,
                            color: session.isStop ? _kRed : _kOrange,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if ((session.activePauseReason ?? '').trim().isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: (session.isStop ? _kRed : _kOrange)
                                  .withOpacity(0.14),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: (session.isStop ? _kRed : _kOrange)
                                    .withOpacity(0.35),
                              ),
                            ),
                            child: Text(
                              session.isStop
                                  ? 'EN STOP · ${session.activePauseReason}'
                                  : 'EN PAUSE · ${session.activePauseReason}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: (timerFont * 0.16).clamp(11.0, 18.0),
                                fontWeight: FontWeight.w800,
                                color: session.isStop ? _kRed : _kOrange,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                      ],
                      Text(
                        session.elapsedLabel,
                        style: TextStyle(
                          fontSize: timerFont,
                          fontWeight: FontWeight.w900,
                          fontFamily: 'monospace',
                          color: session.isStop
                              ? _kRed
                              : session.isPaused
                                  ? _kOrange
                                  : barColor,
                          shadows: [
                            Shadow(
                              color: (session.isStop
                                      ? _kRed
                                      : session.isPaused
                                          ? _kOrange
                                          : barColor)
                                  .withOpacity(0.6),
                              blurRadius: 24,
                            )
                          ],
                        ),
                      ),
                      if (session.isPaused) ...[
                        const SizedBox(height: 6),
                        Text(
                          _fmtSecs(session.activePauseElapsedSeconds),
                          style: TextStyle(
                            fontSize: (timerFont * 0.22).clamp(12.0, 22.0),
                            fontWeight: FontWeight.w800,
                            fontFamily: 'monospace',
                            color: (session.isStop ? _kRed : _kOrange)
                                .withOpacity(0.85),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            if (session.isPaused)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color:
                          (session.isStop ? _kRed : _kOrange).withOpacity(0.06),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
          ]);
        },
      );
    });
  }

  Widget _markerLabel(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.55),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 10, color: color, fontWeight: FontWeight.w800)),
      );

  Widget _buildStatusRow(SessionProvider session, _Dims d) {
    final isProc = session.status == ScanStatus.processing;
    final isErr = session.status == ScanStatus.error;
    final dotClr = isProc
        ? _kOrange
        : isErr
            ? _kRed
            : session.status == ScanStatus.success
                ? _kGreen
                : _kDim;

    return Row(children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dotClr,
          boxShadow: [BoxShadow(color: dotClr.withOpacity(0.7), blurRadius: 8)],
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          session.statusMessage,
          style: TextStyle(
              fontSize: d.statusFontSz,
              fontWeight: FontWeight.w700,
              color: isErr ? _kRed : _dim),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ]);
  }

  // ════════════════════════════════════════════════════════════════════════
  //  ZONE 4 — BOTTOM ZONE (timeline + action buttons)
  // ════════════════════════════════════════════════════════════════════════
  Widget _buildBottomZone(SessionProvider session, _Dims d) {
    final canPause = session.hasActivePacket &&
        !session.isEndingPacket &&
        !session.isEndingSession;
    final canStop = session.hasActivePacket &&
        !session.isEndingPacket &&
        !session.isEndingSession;
    final canEndSession = session.currentEmployee != null &&
        session.packetEntries.isNotEmpty &&
        !session.isEndingSession;

    return SizedBox(
      height: d.bottomH,
      child: Row(children: [
        // PAUSE button
        Padding(
          padding: EdgeInsets.fromLTRB(d.isTablet ? 18 : 10,
              d.isTablet ? 12 : 5, 4, d.isTablet ? 12 : 5),
          child: _BigButton(
            label:
                (session.isPaused && !session.isStop) ? 'REPRENDRE' : 'PAUSE',
            icon: (session.isPaused && !session.isStop)
                ? Icons.play_arrow_rounded
                : Icons.pause_rounded,
            color: canPause
                ? ((session.isPaused && !session.isStop) ? _kGreen : _kOrange)
                : _kBorder,
            onTap: (canPause && !session.isStop) ? _togglePause : null,
            width: d.btnW,
            iconSize: d.btnIconSz,
            fontSize: d.btnFontSz,
          ),
        ),

        // STOP button
        Padding(
          padding: EdgeInsets.fromLTRB(
              0, d.isTablet ? 12 : 5, 4, d.isTablet ? 12 : 5),
          child: _BigButton(
            label: session.isStop ? 'REPRENDRE' : 'STOP',
            icon:
                session.isStop ? Icons.play_arrow_rounded : Icons.stop_rounded,
            color: canStop ? (session.isStop ? _kGreen : _kRed) : _kBorder,
            onTap: (canStop && !session.isPaused || session.isStop)
                ? _toggleStop
                : null,
            width: d.btnW,
            iconSize: d.btnIconSz,
            fontSize: d.btnFontSz,
          ),
        ),

        // Completed batch timeline
        Expanded(
          child: Container(
            margin: EdgeInsets.symmetric(
                vertical: d.isTablet ? 12 : 5, horizontal: 4),
            padding: EdgeInsets.symmetric(
                vertical: d.isTablet ? 10 : 5, horizontal: d.isTablet ? 10 : 4),
            decoration: _panelDecoration(d, accent: _kBlue),
            child: _completedBatches.isEmpty
                ? Center(
                    child: Text('Aucun paquet terminé',
                        style:
                            TextStyle(fontSize: d.statusFontSz, color: _dim)))
                : ListView.builder(
                    controller: _batchScrollCtrl,
                    scrollDirection: Axis.horizontal,
                    itemCount: _completedBatches.length,
                    itemBuilder: (_, i) =>
                        _BatchCard(batch: _completedBatches[i], dims: d),
                  ),
          ),
        ),

        // FIN SESSION button
        Padding(
          padding: EdgeInsets.fromLTRB(4, d.isTablet ? 12 : 5,
              d.isTablet ? 18 : 10, d.isTablet ? 12 : 5),
          child: _BigButton(
            label: session.isEndingSession ? 'FIN...' : 'FIN\nSESSION',
            icon: Icons.stop_circle_rounded,
            color: canEndSession ? _kRed : _kBorder,
            onTap: canEndSession ? _endSession : null,
            loading: session.isEndingSession,
            width: d.btnW,
            iconSize: d.btnIconSz,
            fontSize: d.btnFontSz,
          ),
        ),
      ]),
    );
  }

  // ════════════════════════════════════════════════════════════════════════
  //  ZONE 3 — EARNINGS BAR (right column)
  // ════════════════════════════════════════════════════════════════════════
  Widget _buildEarningsBar(SessionProvider session, _Dims d) {
    return Container(
      width: d.earningsBarW,
      margin: EdgeInsets.fromLTRB(
          0, d.isTablet ? 18 : 10, d.isTablet ? 14 : 10, d.isTablet ? 10 : 6),
      padding: EdgeInsets.all(d.isTablet ? 12 : 8),
      decoration: _panelDecoration(d, accent: _kGold, elevated: true),
      child: Column(children: [
        Text('GAINS',
            style: TextStyle(
                fontSize: d.isTablet ? 13 : 10,
                fontWeight: FontWeight.w900,
                color: _dim,
                letterSpacing: 2)),
        SizedBox(height: d.isTablet ? 8 : 4),

        // DA counter — animated via _earningsAnim
        AnimatedBuilder(
          animation: _earningsAnim,
          builder: (_, __) {
            final maxDA = _targetDayDA * 1.5;
            final disp =
                ((_earningsAnim.value * maxDA) + _activePacketEarnings(session))
                    .clamp(0.0, double.infinity);
            final c = disp >= _targetDayDA
                ? _kGold
                : disp >= _realSalaryDA
                    ? _kGreen
                    : _kBlue;
            return Text(
              '${disp.toStringAsFixed(0)} DA',
              style: TextStyle(
                  fontSize: d.isTablet ? 20 : 15,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'monospace',
                  color: c),
            );
          },
        ),

        SizedBox(height: d.isTablet ? 14 : 8),

        // Vertical fill bar
        Expanded(
          child: LayoutBuilder(builder: (_, c) {
            final barH = c.maxHeight;
            // Marker fractions — stable; bar max = target * 1.5
            final realFrac =
                (_realSalaryDA / (_targetDayDA * 1.5)).clamp(0.0, 1.0);
            final targFrac =
                (_targetDayDA / (_targetDayDA * 1.5)).clamp(0.0, 1.0);

            return AnimatedBuilder(
              animation: _earningsAnim,
              builder: (_, __) {
                final maxDA = _targetDayDA * 1.5;
                final disp = ((_earningsAnim.value * maxDA) +
                        _activePacketEarnings(session))
                    .clamp(0.0, double.infinity);
                final fillFrac = (disp / maxDA).clamp(0.0, 1.0);
                final fillClr = disp >= _targetDayDA
                    ? _kGold
                    : disp >= _realSalaryDA
                        ? _kGreen
                        : _kBlue;

                return Stack(children: [
                  // Background
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: _kCard,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _kBorder),
                      ),
                    ),
                  ),
                  // Fill — grows from bottom
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: (barH * fillFrac).clamp(0.0, barH),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [fillClr, fillClr.withOpacity(0.45)],
                        ),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                              color: fillClr.withOpacity(0.45), blurRadius: 14)
                        ],
                      ),
                    ),
                  ),
                  // Real salary threshold line
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: (barH * realFrac).clamp(0.0, barH),
                    height: 1.5,
                    child: Container(color: _kBlue.withOpacity(0.8)),
                  ),
                  Positioned(
                    left: 3,
                    bottom: (barH * realFrac + 3).clamp(0.0, barH - 12),
                    child: Text('${_realSalaryDA.round()}',
                        style: TextStyle(
                            fontSize: d.isTablet ? 10 : 8,
                            color: _kBlue,
                            fontWeight: FontWeight.w800)),
                  ),
                  // Target salary threshold line
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: (barH * targFrac).clamp(0.0, barH),
                    height: 1.5,
                    child: Container(color: _kGold.withOpacity(0.8)),
                  ),
                  Positioned(
                    left: 3,
                    bottom: (barH * targFrac + 3).clamp(0.0, barH - 12),
                    child: Text('${_targetDayDA.round()}',
                        style: TextStyle(
                            fontSize: d.isTablet ? 10 : 8,
                            color: _kGold,
                            fontWeight: FontWeight.w800)),
                  ),
                ]);
              },
            );
          }),
        ),

        SizedBox(height: d.isTablet ? 10 : 6),
        Text('/ ${_targetDayDA.round()} DA',
            style: TextStyle(fontSize: d.isTablet ? 12 : 9, color: _dim)),
      ]),
    );
  }

  // ════════════════════════════════════════════════════════════════════════
  //  CAMERA STRIP
  // ════════════════════════════════════════════════════════════════════════
  Widget _buildCameraStrip(SessionProvider session) {
    final mq = MediaQuery.of(context);
    final isLandscape = mq.orientation == Orientation.landscape;
    final isTablet = mq.size.shortestSide >= 600;
    final frameWidth = isTablet ? 520.0 : (isLandscape ? 360.0 : 300.0);
    final frameHeight = isTablet ? 148.0 : (isLandscape ? 96.0 : 108.0);

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF06080C),
            Color(0xFF10151C),
          ],
        ),
        border: Border(
          top: BorderSide(color: AppThemeData.primary.withOpacity(0.18)),
        ),
      ),
      child: Stack(fit: StackFit.expand, children: [
        // Live camera
        MobileScanner(controller: _cameraCtrl, onDetect: _onCameraDetect),

        // Vignette
        Container(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              colors: [Colors.transparent, Colors.black.withOpacity(0.45)],
              radius: 0.8,
            ),
          ),
        ),

        // Scan frame
        Center(
          child: Container(
            width: frameWidth,
            height: frameHeight,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: AppThemeData.accent.withOpacity(0.8), width: 1.5),
            ),
            child: Stack(children: [
              // Animated scan line
              AnimatedBuilder(
                animation: _pulseAnim,
                builder: (_, __) => Positioned(
                  top: _pulseAnim.value * (frameHeight - 4),
                  left: 0,
                  right: 0,
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [
                        Colors.transparent,
                        AppThemeData.accent.withOpacity(0.9),
                        Colors.transparent,
                      ]),
                    ),
                  ),
                ),
              ),
              ..._corners(),
            ]),
          ),
        ),

        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _IndustrialGridPainter(),
            ),
          ),
        ),

        // SCANNER ACTIF badge
        Positioned(
          top: isTablet ? 12 : 8,
          left: 0,
          right: 0,
          child: Center(
            child: AnimatedBuilder(
              animation: _pulseAnim,
              builder: (_, __) => Container(
                padding: EdgeInsets.symmetric(
                    horizontal: isTablet ? 18 : 12, vertical: isTablet ? 7 : 4),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.65),
                  borderRadius: BorderRadius.circular(isTablet ? 24 : 20),
                  border: Border.all(
                      color: AppThemeData.accent
                          .withOpacity(0.3 + _pulseAnim.value * 0.4)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: isTablet ? 9 : 6,
                    height: isTablet ? 9 : 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppThemeData.accent
                          .withOpacity(0.5 + _pulseAnim.value * 0.5),
                    ),
                  ),
                  SizedBox(width: isTablet ? 10 : 6),
                  Text('SCANNER ACTIF',
                      style: TextStyle(
                          color: AppThemeData.accent,
                          fontSize: isTablet ? 13 : 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: isTablet ? 2.8 : 2)),
                ]),
              ),
            ),
          ),
        ),

        // Switch camera
        Positioned(
          bottom: isTablet ? 12 : 8,
          right: isTablet ? 18 : 12,
          child: GestureDetector(
            onTap: () => _cameraCtrl.switchCamera(),
            child: Container(
              padding: EdgeInsets.all(isTablet ? 12 : 8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [AppThemeData.primary, AppThemeData.primaryLight]),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: AppThemeData.primary.withOpacity(0.4),
                      blurRadius: 8)
                ],
              ),
              child: Icon(Icons.cameraswitch_rounded,
                  color: Colors.white, size: isTablet ? 22 : 16),
            ),
          ),
        ),

        // Restart camera
        Positioned(
          bottom: isTablet ? 12 : 8,
          left: isTablet ? 18 : 12,
          child: GestureDetector(
            onTap: _restartCameraSafely,
            child: Container(
              padding: EdgeInsets.symmetric(
                  horizontal: isTablet ? 14 : 10, vertical: isTablet ? 9 : 6),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.6),
                borderRadius: BorderRadius.circular(isTablet ? 24 : 20),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.refresh_rounded,
                    color: Colors.white, size: isTablet ? 18 : 14),
                SizedBox(width: isTablet ? 8 : 4),
                Text('Relancer',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: isTablet ? 13 : 10,
                        fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),

        // Success flash
        AnimatedBuilder(
          animation: _flashAnim,
          builder: (_, __) => IgnorePointer(
            child:
                Container(color: _kGreen.withOpacity(_flashAnim.value * 0.16)),
          ),
        ),

        // "Scan your badge" overlay when no employee logged in
        if (session.currentEmployee == null)
          Positioned.fill(
            child: Container(
              color: Colors.black.withOpacity(0.5),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.badge_rounded,
                      color: _kDim, size: isTablet ? 40 : 28),
                  SizedBox(height: isTablet ? 10 : 6),
                  Text('Scannez votre badge pour commencer',
                      style: TextStyle(
                          color: _kDim,
                          fontSize: isTablet ? 18 : 13,
                          fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  List<Widget> _corners() {
    const s = 14.0;
    const th = 2.0;
    const c = AppThemeData.accent;
    return [
      Positioned(
          top: 0, left: 0, child: Container(width: s, height: th, color: c)),
      Positioned(
          top: 0, left: 0, child: Container(width: th, height: s, color: c)),
      Positioned(
          top: 0, right: 0, child: Container(width: s, height: th, color: c)),
      Positioned(
          top: 0, right: 0, child: Container(width: th, height: s, color: c)),
      Positioned(
          bottom: 0, left: 0, child: Container(width: s, height: th, color: c)),
      Positioned(
          bottom: 0, left: 0, child: Container(width: th, height: s, color: c)),
      Positioned(
          bottom: 0,
          right: 0,
          child: Container(width: s, height: th, color: c)),
      Positioned(
          bottom: 0,
          right: 0,
          child: Container(width: th, height: s, color: c)),
    ];
  }

  BoxDecoration _panelDecoration(
    _Dims d, {
    Color? accent,
    bool elevated = false,
  }) {
    final accentColor = accent ?? AppThemeData.primary;
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          _surface.withOpacity(0.98),
          _card.withOpacity(0.96),
        ],
      ),
      borderRadius: BorderRadius.circular(d.sectionRadius),
      border: Border.all(
        color: Color.lerp(_border, accentColor, 0.18) ?? _border,
        width: d.panelStroke,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(elevated ? 0.16 : 0.08),
          blurRadius: elevated ? 22 : 10,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
//  SMALL EXTRACTED WIDGETS
// ════════════════════════════════════════════════════════════════════════════

class _VDivider extends StatelessWidget {
  const _VDivider();
  @override
  Widget build(BuildContext context) => Container(
      width: 1,
      height: MediaQuery.of(context).size.shortestSide >= 600 ? 28 : 18,
      color: AppTheme.of(context).border);
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  final double fontSize;
  const _Tag(this.text, this.color, [this.fontSize = 11]);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(
              MediaQuery.of(context).size.shortestSide >= 600 ? 10 : 6),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: 0.4)),
      );
}

class _SegLabel extends StatelessWidget {
  final String name;
  final Color color;
  final String range;
  const _SegLabel(this.name, this.color, this.range);

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(name,
            style: TextStyle(
                fontSize: isTablet ? 13 : 11,
                fontWeight: FontWeight.w900,
                color: color.withOpacity(0.7),
                letterSpacing: 1)),
        const SizedBox(height: 2),
        Text(range,
            style: TextStyle(
                fontSize: isTablet ? 11 : 9, color: color.withOpacity(0.5))),
      ],
    );
  }
}

class _BigButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final bool loading;
  final double width;
  final double iconSize;
  final double fontSize;

  const _BigButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.loading = false,
    this.width = 116,
    this.iconSize = 26,
    this.fontSize = 11,
  });

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: onTap != null ? 1.0 : 0.35,
        child: Container(
          width: width,
          height: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withOpacity(onTap != null ? 0.22 : 0.08),
                color.withOpacity(onTap != null ? 0.10 : 0.04),
              ],
            ),
            borderRadius: BorderRadius.circular(isTablet ? 18 : 10),
            border: Border.all(
                color: color.withOpacity(onTap != null ? 0.75 : 0.2),
                width: isTablet ? 1.8 : 1),
            boxShadow: onTap != null
                ? [
                    BoxShadow(
                      color: color.withOpacity(0.18),
                      blurRadius: isTablet ? 18 : 10,
                      offset: const Offset(0, 8),
                    )
                  ]
                : [],
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            loading
                ? SizedBox(
                    width: isTablet ? 28 : 18,
                    height: isTablet ? 28 : 18,
                    child:
                        CircularProgressIndicator(strokeWidth: 2, color: color))
                : Icon(icon, color: color, size: iconSize),
            SizedBox(height: isTablet ? 10 : 5),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w900,
                    color: color,
                    letterSpacing: isTablet ? 1.2 : 0.8,
                    height: 1.15)),
          ]),
        ),
      ),
    );
  }
}

class _BatchCard extends StatelessWidget {
  final _CompletedBatch batch;
  final _Dims dims;
  const _BatchCard({required this.batch, required this.dims});

  @override
  Widget build(BuildContext context) {
    final c = batch.perfColor;
    final theme = AppTheme.of(context);
    final cardW = dims.isTablet ? 112.0 : (dims.isLandscape ? 96.0 : 88.0);
    return Container(
      width: cardW,
      margin: EdgeInsets.symmetric(horizontal: dims.isTablet ? 5 : 3),
      padding: EdgeInsets.all(dims.isTablet ? 10 : 6),
      decoration: BoxDecoration(
        color: c.withOpacity(0.08),
        borderRadius: BorderRadius.circular(dims.isTablet ? 14 : 8),
        border: Border.all(color: c.withOpacity(0.35)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(batch.perfEmoji,
                style: TextStyle(fontSize: dims.isTablet ? 14 : 12)),
            const Spacer(),
            Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(shape: BoxShape.circle, color: c)),
          ]),
          const SizedBox(height: 3),
          Text(batch.batchId,
              style: TextStyle(
                  fontSize: dims.isTablet ? 11 : 10,
                  fontWeight: FontWeight.w700,
                  color: theme.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text('${batch.qty} pcs',
              style: TextStyle(
                  fontSize: dims.isTablet ? 10 : 9,
                  color: theme.textSecondary)),
          Text(batch.durationLabel,
              style: TextStyle(
                  fontSize: dims.isTablet ? 11 : 10,
                  fontWeight: FontWeight.w800,
                  color: c,
                  fontFamily: 'monospace')),
        ],
      ),
    );
  }
}

class _IndustrialGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.03)
      ..strokeWidth = 1;
    const step = 28.0;

    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _EndSessionDialog extends StatelessWidget {
  final SessionProvider session;
  const _EndSessionDialog({required this.session});

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(context);
    return Dialog(
      backgroundColor: theme.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _kRed.withOpacity(0.4))),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: _kRed.withOpacity(0.1), shape: BoxShape.circle),
            child:
                const Icon(Icons.stop_circle_rounded, color: _kRed, size: 40),
          ),
          const SizedBox(height: 16),
          Text('FIN DE SESSION',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: theme.textPrimary,
                  letterSpacing: 2)),
          const SizedBox(height: 10),
          Text(
            'Terminer la session de ${session.currentEmployee?.name}?\n'
            'Total: ${session.grandTotalQty} pièces produites.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 14, color: theme.textSecondary, height: 1.6),
          ),
          const SizedBox(height: 24),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: theme.border),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => Navigator.of(context).pop(false),
                child: Text('ANNULER',
                    style: TextStyle(
                        color: theme.textSecondary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kRed,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('TERMINER',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

// ─── CHOICE BUTTON ─────────────────────────────────────────────────────────────
class _ChoiceButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String sublabel;
  final Color color;
  final VoidCallback onTap;

  const _ChoiceButton({
    required this.icon,
    required this.label,
    required this.sublabel,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.45), width: 1.5),
          boxShadow: [
            BoxShadow(color: color.withOpacity(0.15), blurRadius: 16),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 32),
            ),
            const SizedBox(height: 12),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              sublabel,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _kDim,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
