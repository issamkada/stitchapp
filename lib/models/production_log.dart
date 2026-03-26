import '../config/airtable_config.dart';

/// Type of production log event
enum ProductionLogEventType {
  /// Initial badge scan / shift start - tracks idle/setup time
  sewingSetStart,

  /// Paquet production started
  production,

  /// Pause during production
  pause,

  /// Stop / break (meal, prayer, etc)
  stop,

  /// Shift end - marker event
  sewingSetEnd,
}

extension ProductionLogEventTypeDisplay on ProductionLogEventType {
  String get label {
    switch (this) {
      case ProductionLogEventType.sewingSetStart:
        return 'Sewing Set (Start)';
      case ProductionLogEventType.production:
        return 'Production';
      case ProductionLogEventType.pause:
        return 'Pause';
      case ProductionLogEventType.stop:
        return 'Stop';
      case ProductionLogEventType.sewingSetEnd:
        return 'Sewing Set (End)';
    }
  }

  String get shortLabel {
    switch (this) {
      case ProductionLogEventType.sewingSetStart:
        return 'SS Start';
      case ProductionLogEventType.production:
        return 'Prod';
      case ProductionLogEventType.pause:
        return 'Pause';
      case ProductionLogEventType.stop:
        return 'Stop';
      case ProductionLogEventType.sewingSetEnd:
        return 'SS End';
    }
  }
}

/// Production log event that tracks all activity types
/// 
/// STRUCTURE:
/// - Each event has ONLY startTime (required)
/// - endTime is calculated when next event starts
/// - When creating next event, calculate duration = nextEvent.startTime - thisEvent.startTime
/// - This ensures zero gaps: endTime of event N = startTime of event N+1
class ProductionLogEvent {
  final String employeeRecordId;
  final String employeeName;
  final String machineRecordId;
  final String employeeDayRecordId;
  final ProductionLogEventType eventType;

  // Production-specific
  final String? paquetRecordId;
  final String? paquetName;
  final String? operationRecordId;
  final String? operationName;
  final int? qtyPaquet;
  final String? sewingSetRecordId;

  // Metrics (for production events)
  final double? targetPaquetTimeSeconds;
  final double? justSalaryPaquetTimeSeconds;
  final double? targetTimeCoutPaquet;

  // Timing: ONLY startTime is stored in Airtable
  final DateTime startTime;

  // Reason (for pause/stop)
  final String? reason;

  // Airtable record ID (set after creation)
  String? airtableRecordId;

  // Calculated endTime (NOT sent to Airtable, used for duration calculation)
  // This is set when the next event starts
  DateTime? _calculatedEndTime;

  ProductionLogEvent({
    required this.employeeRecordId,
    required this.employeeName,
    required this.machineRecordId,
    required this.employeeDayRecordId,
    required this.eventType,
    required this.startTime,
    this.paquetRecordId,
    this.paquetName,
    this.operationRecordId,
    this.operationName,
    this.qtyPaquet,
    this.sewingSetRecordId,
    this.targetPaquetTimeSeconds,
    this.justSalaryPaquetTimeSeconds,
    this.targetTimeCoutPaquet,
    this.reason,
    this.airtableRecordId,
  });

  /// Set the calculated end time (when next event starts)
  /// Used internally by SessionProvider
  void setCalculatedEndTime(DateTime endTime) {
    _calculatedEndTime = endTime;
  }

  /// Get calculated end time (when next event starts)
  DateTime? get calculatedEndTime => _calculatedEndTime;

  /// Duration in seconds. Uses calculated end time (next event's start).
  /// Returns 0 if this is the active event (no end calculated yet).
  int get durationSeconds {
    if (_calculatedEndTime == null) return 0;
    return _calculatedEndTime!.difference(startTime).inSeconds;
  }

  /// Duration label for display (e.g., "2m 30s")
  String get durationLabel {
    final secs = durationSeconds;
    if (secs == 0) return '--:--';
    final m = secs ~/ 60;
    final s = secs % 60;
    return m > 0 ? '${m}m ${s.toString().padLeft(2, '0')}s' : '${s}s';
  }

  /// Creates Airtable fields for this event
  /// Includes startTime and optional endTime for closed events.
  Map<String, dynamic> toAirtableFields() {
    final fields = <String, dynamic>{
      AirtableConfig.fldProdStartTime: startTime.toUtc().toIso8601String(),
    };

    if (_calculatedEndTime != null) {
      fields[AirtableConfig.fldProdEndTime] =
          _calculatedEndTime!.toUtc().toIso8601String();
    }

    // Link to employee day
    if (employeeDayRecordId.isNotEmpty) {
      fields[AirtableConfig.fldProdEmployeeDay] = [employeeDayRecordId];
    }

    // Machine
    if (machineRecordId.isNotEmpty) {
      fields[AirtableConfig.fldProdMachine] = [machineRecordId];
    }

    // Production-specific fields
    if (eventType == ProductionLogEventType.production) {
      if (paquetRecordId != null && paquetRecordId!.isNotEmpty) {
        fields[AirtableConfig.fldProdPaquet] = [paquetRecordId!];
      }
      if (operationRecordId != null && operationRecordId!.isNotEmpty) {
        fields[AirtableConfig.fldProdOperation] = [operationRecordId!];
      }
      if (sewingSetRecordId != null && sewingSetRecordId!.isNotEmpty) {
        fields[AirtableConfig.fldProdSewingSet] = [sewingSetRecordId!];
      }
      if (qtyPaquet != null && qtyPaquet! > 0) {
        fields[AirtableConfig.fldProdQty] = qtyPaquet;
      }
      if (targetPaquetTimeSeconds != null && targetPaquetTimeSeconds! > 0) {
        fields[AirtableConfig.fldProdTargetTime] =
            _airtableNumber(targetPaquetTimeSeconds!);
      }
      if (justSalaryPaquetTimeSeconds != null &&
          justSalaryPaquetTimeSeconds! > 0) {
        fields[AirtableConfig.fldProdJustSalary] =
            _airtableNumber(justSalaryPaquetTimeSeconds!);
      }
      if (targetTimeCoutPaquet != null && targetTimeCoutPaquet! > 0) {
        fields[AirtableConfig.fldProdTargetCout] =
            _airtableNumber(targetTimeCoutPaquet!);
      }
    }

    // Reason (for pause/stop)
    if (reason != null && reason!.isNotEmpty) {
      fields[AirtableConfig.fldProdStopReason] = reason;
    }

    return fields;
  }

  num _airtableNumber(double value) {
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() < 0.0001) {
      return rounded.toInt();
    }
    return double.parse(value.toStringAsFixed(2));
  }

  String get eventName {
    final day = '${startTime.year.toString().padLeft(4, '0')}-'
        '${startTime.month.toString().padLeft(2, '0')}-'
        '${startTime.day.toString().padLeft(2, '0')}';
    final time = '${startTime.hour.toString().padLeft(2, '0')}:'
        '${startTime.minute.toString().padLeft(2, '0')}';

    switch (eventType) {
      case ProductionLogEventType.sewingSetStart:
        return '$day $time · Sewing Set (Start)';
      case ProductionLogEventType.sewingSetEnd:
        return '$day $time · Sewing Set (End)';
      case ProductionLogEventType.production:
        final paquet = paquetName?.isNotEmpty == true ? paquetName! : 'Paquet';
        final operation =
            operationName?.isNotEmpty == true ? operationName! : 'Operation';
        final qty = qtyPaquet ?? 0;
        return '$day $time · $paquet · $operation · $qty pcs';
      case ProductionLogEventType.pause:
        final r = reason?.isNotEmpty == true ? reason! : 'Pause';
        return '$day $time · Pause · $r';
      case ProductionLogEventType.stop:
        final r = reason?.isNotEmpty == true ? reason! : 'Stop';
        return '$day $time · Stop · $r';
    }
  }

  @override
  String toString() =>
      'ProductionLogEvent(${eventType.label}, start=$startTime, duration=${durationLabel})';
}

class ProductionLog extends ProductionLogEvent {
  ProductionLog({
    required super.employeeRecordId,
    required super.employeeName,
    required super.machineRecordId,
    required super.employeeDayRecordId,
    required super.startTime,
    super.paquetRecordId,
    super.paquetName,
    super.operationRecordId,
    super.operationName,
    super.qtyPaquet,
    super.sewingSetRecordId,
    super.targetPaquetTimeSeconds,
    super.justSalaryPaquetTimeSeconds,
    super.targetTimeCoutPaquet,
    super.reason,
    super.airtableRecordId,
    ProductionLogEventType eventType = ProductionLogEventType.production,
  }) : super(eventType: eventType);

  Map<String, dynamic> toAirtableCreateFields() => toAirtableFields();
}
