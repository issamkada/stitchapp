import 'package:flutter/foundation.dart';
import '../models/article.dart';
import '../models/employee.dart';
import '../models/employee_day.dart';
import '../models/sewing_set.dart';
import '../models/machine.dart';
import '../models/paquet.dart';
import '../models/operation.dart';

// ─── SCANNED PACKET ENTRY ────────────────────────────────────────────────────
class PacketEntry {
  final Paquet paquet;
  final Operation operation;
  final int qty;
  final DateTime startTime;
  final double? targetPaquetTimeSeconds;
  final double? justSalaryPaquetTimeSeconds;
  final double? targetTimeCoutPaquet;

  /// Airtable record ID of the Production Log created on scan.
  /// Null until the API call completes.
  final String? productionLogRecordId;

  const PacketEntry({
    required this.paquet,
    required this.operation,
    required this.qty,
    required this.startTime,
    this.targetPaquetTimeSeconds,
    this.justSalaryPaquetTimeSeconds,
    this.targetTimeCoutPaquet,
    this.productionLogRecordId,
  });

  PacketEntry copyWith({
    String? productionLogRecordId,
    double? targetPaquetTimeSeconds,
    double? justSalaryPaquetTimeSeconds,
    double? targetTimeCoutPaquet,
  }) =>
      PacketEntry(
        paquet: paquet,
        operation: operation,
        qty: qty,
        startTime: startTime,
        targetPaquetTimeSeconds:
            targetPaquetTimeSeconds ?? this.targetPaquetTimeSeconds,
        justSalaryPaquetTimeSeconds:
            justSalaryPaquetTimeSeconds ?? this.justSalaryPaquetTimeSeconds,
        targetTimeCoutPaquet: targetTimeCoutPaquet ?? this.targetTimeCoutPaquet,
        productionLogRecordId:
            productionLogRecordId ?? this.productionLogRecordId,
      );
}

// ─── APP STATUS ──────────────────────────────────────────────────────────────
enum ScanStatus { idle, processing, success, error }

// ─── SESSION PROVIDER ────────────────────────────────────────────────────────
class SessionProvider extends ChangeNotifier {
  // Device
  String deviceId = '';
  String machineId = '';
  String machineRecordId = '';
  bool machineRegistered = false;

  // Current session
  Employee? currentEmployee;
  EmployeeDay? currentEmployeeDay;
  Operation? sessionOperation;
  Article? sessionArticle;
  SewingSet? currentSewingSet;
  List<PacketEntry> packetEntries = [];
  DateTime? sessionStartTime;
  String? sewingSetProductionLogId;
  DateTime? sewingSetProductionLogStartTime;

  // Active packet timer
  DateTime? activePacketStartTime;
  int? _activeBatchStartIndex;
  int? _currentPacketIndex;
  DateTime? _activePauseStartTime;
  int _pausedSeconds = 0;
  bool _isStopPause = false;
  String? activePauseRecordId;
  String? activePauseProductionLogId;
  String? activePauseReason;

  // Operations list (loaded once at startup)
  List<Operation> operations = [];
  bool operationsLoaded = false;

  // UI state
  ScanStatus status = ScanStatus.idle;
  String statusMessage = 'Initializing...';
  bool isEndingPacket = false;
  bool isEndingSession = false;

  // ─── Device ─────────────────────────────────────────────────────────────
  void setDevice(String id, String machine) {
    deviceId = id;
    machineId = machine;
    machineRegistered = false;
    notifyListeners();
  }

  void setMachineRecord(Machine machine) {
    machineRecordId = machine.recordId;
    machineId = machine.name;
    machineRegistered = true;
    notifyListeners();
  }

  // ─── Operations ─────────────────────────────────────────────────────────
  void setOperations(List<Operation> ops) {
    operations = ops;
    operationsLoaded = true;
    notifyListeners();
  }

  void setSessionArticleAndOperation(Article article, Operation operation) {
    sessionArticle = article;
    sessionOperation = operation;
    notifyListeners();
  }

  void setCurrentSewingSet(SewingSet sewingSet) {
    currentSewingSet = sewingSet;
    notifyListeners();
  }

  // ─── Login ───────────────────────────────────────────────────────────────
  void loginEmployee(
    Employee emp, {
    EmployeeDay? employeeDay,
    DateTime? sessionStartTime,
  }) {
    currentEmployee = emp;
    currentEmployeeDay = employeeDay;
    sessionOperation = null;
    sessionArticle = null;
    currentSewingSet = null;
    packetEntries = [];
    this.sessionStartTime = sessionStartTime ?? DateTime.now();
    sewingSetProductionLogId = null;
    sewingSetProductionLogStartTime = this.sessionStartTime;
    activePacketStartTime = null;
    _activeBatchStartIndex = null;
    _currentPacketIndex = null;
    _activePauseStartTime = null;
    _pausedSeconds = 0;
    activePauseRecordId = null;
    activePauseProductionLogId = null;
    activePauseReason = null;
    setStatus(ScanStatus.success, 'Bienvenue ${emp.name}');
  }

  void logoutEmployee() {
    currentEmployee = null;
    currentEmployeeDay = null;
    sessionOperation = null;
    sessionArticle = null;
    currentSewingSet = null;
    packetEntries = [];
    sewingSetProductionLogId = null;
    sewingSetProductionLogStartTime = null;
    activePacketStartTime = null;
    _activeBatchStartIndex = null;
    _currentPacketIndex = null;
    sessionStartTime = null;
    _activePauseStartTime = null;
    _pausedSeconds = 0;
    activePauseRecordId = null;
    activePauseProductionLogId = null;
    activePauseReason = null;
    setStatus(ScanStatus.idle, 'Session ended');
  }

  // ─── Packet scan ─────────────────────────────────────────────────────────
  /// Adds or increments a packet entry. Returns the index of the entry
  /// so the caller can later attach the productionLogRecordId.
  int addPacketScan(Paquet paquet, Operation operation) {
    final now = DateTime.now();
    sessionOperation = operation;
    _activeBatchStartIndex ??= packetEntries.length;
    activePacketStartTime = now;
    _activePauseStartTime = null;
    _pausedSeconds = 0;
    activePauseRecordId = null;
    activePauseProductionLogId = null;
    activePauseReason = null;

    packetEntries.add(PacketEntry(
      paquet: paquet,
      operation: operation,
      qty: paquet.feuilles,
      startTime: now,
    ));
    _currentPacketIndex = packetEntries.length - 1;

    setStatus(ScanStatus.success,
        '+${paquet.feuilles} pcs · ${paquet.displayName} · ${operation.displayName}');
    return _currentPacketIndex!;
  }

  /// Attaches the Airtable record ID to the packet entry at [index].
  void setProductionLogId(int index, String recordId) {
    if (index < 0 || index >= packetEntries.length) return;
    packetEntries[index] =
        packetEntries[index].copyWith(productionLogRecordId: recordId);
    notifyListeners();
  }

  void setProductionLogMetrics(
    int index, {
    double? targetPaquetTimeSeconds,
    double? justSalaryPaquetTimeSeconds,
    double? targetTimeCoutPaquet,
  }) {
    if (index < 0 || index >= packetEntries.length) return;
    packetEntries[index] = packetEntries[index].copyWith(
      targetPaquetTimeSeconds: targetPaquetTimeSeconds,
      justSalaryPaquetTimeSeconds: justSalaryPaquetTimeSeconds,
      targetTimeCoutPaquet: targetTimeCoutPaquet,
    );
    notifyListeners();
  }

  bool get hasActivePacket =>
      activePacketStartTime != null && _currentPacketIndex != null;

  bool get isPaused => _activePauseStartTime != null;
  bool get isStop => isPaused && _isStopPause;

  DateTime? get activePauseStartTime => _activePauseStartTime;

  PacketEntry? get currentPacketEntry {
    final index = _currentPacketIndex;
    if (index == null || index < 0 || index >= packetEntries.length) {
      return null;
    }
    return packetEntries[index];
  }

  List<PacketEntry> get activeBatchEntries {
    final startIndex = _activeBatchStartIndex;
    if (startIndex == null ||
        startIndex < 0 ||
        startIndex >= packetEntries.length) {
      return const [];
    }
    return List<PacketEntry>.unmodifiable(packetEntries.sublist(startIndex));
  }

  int get activePacketElapsedSeconds => activePacketStartTime != null
      ? (DateTime.now().difference(activePacketStartTime!).inSeconds -
              _pausedSeconds -
              activePauseElapsedSeconds)
          .clamp(0, 1 << 31)
      : 0;

  int get activePauseElapsedSeconds => _activePauseStartTime != null
      ? DateTime.now().difference(_activePauseStartTime!).inSeconds
      : 0;

  String get elapsedLabel {
    final secs = activePacketElapsedSeconds;
    final m = secs ~/ 60;
    final s = secs % 60;
    return m > 0 ? '${m}m ${s.toString().padLeft(2, '0')}s' : '${s}s';
  }

  int get grandTotalQty => packetEntries.fold(0, (sum, e) => sum + e.qty);

  // ─── End packet ─────────────────────────────────────────────────────────
  void setEndingPacket(bool val) {
    isEndingPacket = val;
    notifyListeners();
  }

  void clearActivePacket() {
    activePacketStartTime = null;
    _activeBatchStartIndex = null;
    _currentPacketIndex = null;
    _activePauseStartTime = null;
    _pausedSeconds = 0;
    _isStopPause = false;
    activePauseRecordId = null;
    activePauseProductionLogId = null;
    activePauseReason = null;
    notifyListeners();
  }

  void setSewingSetProductionLog({
    required String recordId,
    required DateTime startedAt,
  }) {
    sewingSetProductionLogId = recordId;
    sewingSetProductionLogStartTime = startedAt;
    notifyListeners();
  }

  void clearSewingSetProductionLog() {
    sewingSetProductionLogId = null;
    sewingSetProductionLogStartTime = null;
    notifyListeners();
  }

  void startPause({
    String? pauseRecordId,
    required String reason,
    DateTime? startedAt,
    bool isStop = false,
    String? productionLogRecordId,
  }) {
    _activePauseStartTime = startedAt ?? DateTime.now();
    _isStopPause = isStop;
    activePauseRecordId = pauseRecordId;
    activePauseProductionLogId = productionLogRecordId;
    activePauseReason = reason;
    status = ScanStatus.processing;
    statusMessage = isStop ? 'Stop · $reason' : 'Pause · $reason';
    notifyListeners();
  }

  void setActivePauseIds({
    String? pauseRecordId,
    String? productionLogRecordId,
  }) {
    activePauseRecordId = pauseRecordId;
    activePauseProductionLogId = productionLogRecordId;
    notifyListeners();
  }

  void endPause({DateTime? endedAt}) {
    if (_activePauseStartTime != null) {
      _pausedSeconds += (endedAt ?? DateTime.now())
          .difference(_activePauseStartTime!)
          .inSeconds;
    }
    _activePauseStartTime = null;
    _isStopPause = false;
    activePauseRecordId = null;
    activePauseProductionLogId = null;
    activePauseReason = null;
    notifyListeners();
  }

  // ─── End session ────────────────────────────────────────────────────────
  void setEndingSession(bool val) {
    isEndingSession = val;
    notifyListeners();
  }

  // ─── Status helpers ─────────────────────────────────────────────────────
  void setStatus(ScanStatus s, String message) {
    status = s;
    statusMessage = message;
    notifyListeners();
  }

  void setProcessing(String message) =>
      setStatus(ScanStatus.processing, message);
  void setSuccess(String message) => setStatus(ScanStatus.success, message);
  void setError(String message) => setStatus(ScanStatus.error, message);
}
