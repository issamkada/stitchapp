import 'package:flutter/foundation.dart';
import '../models/article.dart';
import '../models/employee.dart';
import '../models/employee_day.dart';
import '../models/sewing_set.dart';
import '../models/machine.dart';
import '../models/paquet.dart';
import '../models/operation.dart';
import '../models/production_log.dart';

// ─── SCANNED PACKET ENTRY (legacy) ────────────────────────────────────────
class PacketEntry {
  final Paquet paquet;
  final Operation operation;
  final int qty;
  final DateTime startTime;
  final double? targetPaquetTimeSeconds;
  final double? justSalaryPaquetTimeSeconds;
  final double? targetTimeCoutPaquet;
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

// ─── APP STATUS ──────────────────────────────────────────────────────────
enum ScanStatus { idle, processing, success, error }

// ─── SESSION PROVIDER ────────────────────────────────────────────────────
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

  // Active packet timer
  DateTime? activePacketStartTime;
  int? _activeBatchStartIndex;
  int? _currentPacketIndex;
  DateTime? _activePauseStartTime;
  int _pausedSeconds = 0;
  bool _isStopPause = false;
  String? activePauseRecordId;
  String? activePauseReason;

  // ─── EVENT-BASED TIMELINE ────────────────────────────────────────────────
  /// All events in chronological order (the continuous timeline)
  /// KEY: Each event has ONLY startTime
  /// When next event starts, its startTime becomes previous event's calculated endTime
  List<ProductionLogEvent> _timelineEvents = [];

  /// Current active event (the one that started most recently)
  ProductionLogEvent? _activeEvent;

  // Operations list (loaded once at startup)
  List<Operation> operations = [];
  bool operationsLoaded = false;

  // UI state
  ScanStatus status = ScanStatus.idle;
  String statusMessage = 'Initializing...';
  bool isEndingPacket = false;
  bool isEndingSession = false;

  // ─── ACCESSORS ──────────────────────────────────────────────────────────
  List<ProductionLogEvent> get timelineEvents =>
      List.unmodifiable(_timelineEvents);
  ProductionLogEvent? get activeEvent => _activeEvent;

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

  void setCurrentEmployeeDay(EmployeeDay employeeDay) {
    currentEmployeeDay = employeeDay;
    notifyListeners();
  }

  void setCurrentSewingSet(SewingSet sewingSet) {
    currentSewingSet = sewingSet;
    notifyListeners();
  }

  // ─── Login ───────────────────────────────────────────────────────────────
  void loginEmployee(Employee emp, {EmployeeDay? employeeDay}) {
    currentEmployee = emp;
    currentEmployeeDay = employeeDay;
    sessionOperation = null;
    sessionArticle = null;
    currentSewingSet = null;
    packetEntries = [];
    sessionStartTime = DateTime.now();
    activePacketStartTime = null;
    _activeBatchStartIndex = null;
    _currentPacketIndex = null;
    _activePauseStartTime = null;
    _pausedSeconds = 0;
    activePauseRecordId = null;
    activePauseReason = null;

    // Clear timeline
    _timelineEvents = [];
    _activeEvent = null;

    // Create initial SewingSet event (starts the shift)
    _startSewingSetEvent();

    setStatus(ScanStatus.success, 'Bienvenue ${emp.name}');
  }

  void logoutEmployee() {
    currentEmployee = null;
    currentEmployeeDay = null;
    sessionOperation = null;
    sessionArticle = null;
    currentSewingSet = null;
    packetEntries = [];
    activePacketStartTime = null;
    _activeBatchStartIndex = null;
    _currentPacketIndex = null;
    sessionStartTime = null;
    _activePauseStartTime = null;
    _pausedSeconds = 0;
    activePauseRecordId = null;
    activePauseReason = null;
    _timelineEvents = [];
    _activeEvent = null;
    setStatus(ScanStatus.idle, 'Session ended');
  }

  // ─── EVENT-BASED TIMELINE ───────────────────────────────────────────────

  /// Starts a Sewing Set event when badge is scanned
  /// This tracks idle/setup time until first paquet scan
  void _startSewingSetEvent() {
    if (currentEmployee == null || currentEmployeeDay == null) return;

    final event = ProductionLogEvent(
      employeeRecordId: currentEmployee!.recordId,
      employeeName: currentEmployee!.name,
      machineRecordId: machineRecordId,
      employeeDayRecordId: currentEmployeeDay!.recordId,
      eventType: ProductionLogEventType.sewingSetStart,
      startTime: DateTime.now(),
    );
    _activeEvent = event;
    _timelineEvents.add(event);
    notifyListeners();
  }

  /// Create new event and mark previous as ended
  /// 
  /// KEY: endTime is NOT stored in Airtable
  /// Instead: previousEvent.calculatedEndTime = newEvent.startTime
  /// This ensures: endTime(event N) == startTime(event N+1) with zero gap
  void _closeActiveEventAndStartNew(ProductionLogEvent newEvent) {
    if (_activeEvent != null) {
      // Set calculated end time to new event's start time
      _activeEvent!.setCalculatedEndTime(newEvent.startTime);
    }
    _activeEvent = newEvent;
    _timelineEvents.add(newEvent);
  }

  /// Adds a paquet scan: creates separate Production event with no gap
  /// Each paquet gets its own Production event
  int addPacketScan(
    Paquet paquet,
    Operation operation, {
    double? targetPaquetTimeSeconds,
    double? justSalaryPaquetTimeSeconds,
    double? targetTimeCoutPaquet,
  }) {
    if (currentEmployee == null || currentEmployeeDay == null) return -1;

    final now = DateTime.now();
    sessionOperation = operation;
    _activeBatchStartIndex ??= packetEntries.length;
    activePacketStartTime = now;
    _activePauseStartTime = null;
    _pausedSeconds = 0;
    activePauseRecordId = null;
    activePauseReason = null;

    // Create new production event
    // The previous event's calculatedEndTime will be set to now
    final prodEvent = ProductionLogEvent(
      employeeRecordId: currentEmployee!.recordId,
      employeeName: currentEmployee!.name,
      machineRecordId: machineRecordId,
      employeeDayRecordId: currentEmployeeDay!.recordId,
      eventType: ProductionLogEventType.production,
      startTime: now,
      paquetRecordId: paquet.recordId,
      paquetName: paquet.displayName,
      operationRecordId: operation.recordId,
      operationName: operation.displayName,
      qtyPaquet: paquet.feuilles,
      sewingSetRecordId: currentSewingSet?.recordId,
      targetPaquetTimeSeconds: targetPaquetTimeSeconds,
      justSalaryPaquetTimeSeconds: justSalaryPaquetTimeSeconds,
      targetTimeCoutPaquet: targetTimeCoutPaquet,
    );
    
    // Close previous event and start new one
    _closeActiveEventAndStartNew(prodEvent);

    // Legacy: also add to packetEntries
    packetEntries.add(PacketEntry(
      paquet: paquet,
      operation: operation,
      qty: paquet.feuilles,
      startTime: now,
      targetPaquetTimeSeconds: targetPaquetTimeSeconds,
      justSalaryPaquetTimeSeconds: justSalaryPaquetTimeSeconds,
      targetTimeCoutPaquet: targetTimeCoutPaquet,
    ));
    _currentPacketIndex = packetEntries.length - 1;

    setStatus(ScanStatus.success,
        '+${paquet.feuilles} pcs · ${paquet.displayName} · ${operation.displayName}');
    notifyListeners();
    return _currentPacketIndex!;
  }

  /// Attaches the Airtable record ID to the packet entry at [index]
  void setProductionLogId(int index, String recordId) {
    if (index < 0 || index >= packetEntries.length) return;
    packetEntries[index] =
        packetEntries[index].copyWith(productionLogRecordId: recordId);
    // Also set on the corresponding event
    if (index < _timelineEvents.length) {
      _timelineEvents[index].airtableRecordId = recordId;
    }
    notifyListeners();
  }

  void setActiveEventRecordId(String recordId) {
    if (_activeEvent == null) return;
    _activeEvent!.airtableRecordId = recordId;
    notifyListeners();
  }

  void setActivePauseRecordId(String? recordId) {
    activePauseRecordId = recordId;
    if (_activeEvent != null && recordId != null && recordId.isNotEmpty) {
      _activeEvent!.airtableRecordId = recordId;
    }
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
    activePauseReason = null;
    notifyListeners();
  }

  void startIdleEvent({DateTime? startedAt}) {
    if (currentEmployee == null || currentEmployeeDay == null) return;

    final now = startedAt ?? DateTime.now();
    final idleEvent = ProductionLogEvent(
      employeeRecordId: currentEmployee!.recordId,
      employeeName: currentEmployee!.name,
      machineRecordId: machineRecordId,
      employeeDayRecordId: currentEmployeeDay!.recordId,
      eventType: ProductionLogEventType.sewingSetStart,
      startTime: now,
      sewingSetRecordId: currentSewingSet?.recordId,
    );

    _closeActiveEventAndStartNew(idleEvent);
    activePacketStartTime = null;
    _activeBatchStartIndex = null;
    _currentPacketIndex = null;
    _activePauseStartTime = null;
    _pausedSeconds = 0;
    _isStopPause = false;
    activePauseRecordId = null;
    activePauseReason = null;
    notifyListeners();
  }

  /// Start pause - creates Pause event with no gap
  void startPause({
    required String pauseRecordId,
    required String reason,
    DateTime? startedAt,
    bool isStop = false,
  }) {
    if (currentEmployee == null || currentEmployeeDay == null) return;

    final now = startedAt ?? DateTime.now();

    // Create pause/stop event
    final pauseEvent = ProductionLogEvent(
      employeeRecordId: currentEmployee!.recordId,
      employeeName: currentEmployee!.name,
      machineRecordId: machineRecordId,
      employeeDayRecordId: currentEmployeeDay!.recordId,
      eventType: isStop ? ProductionLogEventType.stop : ProductionLogEventType.pause,
      startTime: now,
      reason: reason,
      airtableRecordId: pauseRecordId,
    );
    
    // Close previous event and start pause
    _closeActiveEventAndStartNew(pauseEvent);

    _activePauseStartTime = now;
    _isStopPause = isStop;
    activePauseRecordId = pauseRecordId;
    activePauseReason = reason;
    status = ScanStatus.processing;
    statusMessage = isStop ? 'Stop · $reason' : 'Pause · $reason';
    notifyListeners();
  }

  /// End pause - creates new SewingSetStart event with no gap
  void endPause({DateTime? endedAt}) {
    if (currentEmployee == null || currentEmployeeDay == null) return;

    final now = endedAt ?? DateTime.now();

    // Create new sewing set event (idle time)
    final sewEvent = ProductionLogEvent(
      employeeRecordId: currentEmployee!.recordId,
      employeeName: currentEmployee!.name,
      machineRecordId: machineRecordId,
      employeeDayRecordId: currentEmployeeDay!.recordId,
      eventType: ProductionLogEventType.sewingSetStart,
      startTime: now,
    );
    
    // Close pause and start sewing set
    _closeActiveEventAndStartNew(sewEvent);

    if (_activePauseStartTime != null) {
      _pausedSeconds += now.difference(_activePauseStartTime!).inSeconds;
    }

    _activePauseStartTime = null;
    _isStopPause = false;
    activePauseRecordId = null;
    activePauseReason = null;
    notifyListeners();
  }

  // ─── End session ────────────────────────────────────────────────────────
  void setEndingSession(bool val) {
    isEndingSession = val;
    notifyListeners();
  }

  /// End shift - creates final SewingSetEnd marker event
  void endShift() {
    if (currentEmployee == null || currentEmployeeDay == null) return;

    final now = DateTime.now();

    // Create sewing set end event (shift close marker)
    final endEvent = ProductionLogEvent(
      employeeRecordId: currentEmployee!.recordId,
      employeeName: currentEmployee!.name,
      machineRecordId: machineRecordId,
      employeeDayRecordId: currentEmployeeDay!.recordId,
      eventType: ProductionLogEventType.sewingSetEnd,
      startTime: now,
    );
    
    // Close active event and add marker
    _closeActiveEventAndStartNew(endEvent);
    _activeEvent = null;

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
