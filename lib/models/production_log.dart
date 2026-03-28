import '../config/airtable_config.dart';

class ProductionLog {
  final String employeeRecordId;
  final String employeeName;
  final String machineRecordId;
  final String employeeDayRecordId;
  final String paquetRecordId;
  final String paquetName;
  final String operationRecordId;
  final String operationName;
  final int qtyPaquet;
  final DateTime startTime;
  final DateTime? endTime;
  final String sewingSetRecordId;
  final double? targetPaquetTimeSeconds;
  final double? justSalaryPaquetTimeSeconds;
  final double? targetTimeCoutPaquet;
  final String? type;

  String? airtableRecordId;

  ProductionLog({
    required this.employeeRecordId,
    required this.employeeName,
    required this.machineRecordId,
    required this.employeeDayRecordId,
    required this.paquetRecordId,
    required this.paquetName,
    required this.operationRecordId,
    required this.operationName,
    required this.qtyPaquet,
    required this.startTime,
    required this.sewingSetRecordId,
    this.targetPaquetTimeSeconds,
    this.justSalaryPaquetTimeSeconds,
    this.targetTimeCoutPaquet,
    this.type,
    this.endTime,
    this.airtableRecordId,
  });

  int get durationSeconds =>
      endTime != null ? endTime!.difference(startTime).inSeconds : 0;

  String get durationLabel {
    final secs = durationSeconds;
    final m = secs ~/ 60;
    final s = secs % 60;
    return m > 0 ? '${m}m ${s.toString().padLeft(2, '0')}s' : '${s}s';
  }

  Map<String, dynamic> toAirtableCreateFields() {
    return {
      ...toAirtableCoreCreateFields(),
      ...toAirtableSupplementalFields(),
    };
  }

  Map<String, dynamic> toAirtableCoreCreateFields() {
    final fields = <String, dynamic>{
      AirtableConfig.fldProdStartTime: startTime.toUtc().toIso8601String(),
    };
    if (paquetRecordId.isNotEmpty) {
      fields[AirtableConfig.fldProdPaquet] = [paquetRecordId];
    }
    if (sewingSetRecordId.isNotEmpty) {
      fields[AirtableConfig.fldProdSewingSet] = [sewingSetRecordId];
    }
    return fields;
  }

  Map<String, dynamic> toAirtableCreateFieldsWithName() {
    return {
      ...toAirtableCoreCreateFields(),
      AirtableConfig.fldProdName: defaultName,
    };
  }

  Map<String, dynamic> toAirtableSupplementalFields() {
    final fields = <String, dynamic>{};
    if (employeeDayRecordId.isNotEmpty) {
      fields[AirtableConfig.fldProdEmployeeDay] = [employeeDayRecordId];
    }
    if (operationRecordId.isNotEmpty) {
      fields[AirtableConfig.fldProdOperation] = [operationRecordId];
    }
    if (machineRecordId.isNotEmpty) {
      fields[AirtableConfig.fldProdMachine] = [machineRecordId];
    }
    if (qtyPaquet > 0) {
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
    if (defaultName.isNotEmpty) {
      fields[AirtableConfig.fldProdName] = defaultName;
    }
    if (type != null && type!.trim().isNotEmpty) {
      fields[AirtableConfig.fldProdType] = type!.trim();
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

  String get defaultName {
    final day = '${startTime.year.toString().padLeft(4, '0')}-'
        '${startTime.month.toString().padLeft(2, '0')}-'
        '${startTime.day.toString().padLeft(2, '0')}';
    final time = '${startTime.hour.toString().padLeft(2, '0')}:'
        '${startTime.minute.toString().padLeft(2, '0')}';
    final paquet = paquetName.isNotEmpty ? paquetName : 'Paquet';
    final operation = operationName.isNotEmpty ? operationName : 'Operation';
    return '$day $time · $paquet · $operation · $qtyPaquet pcs';
  }

  Map<String, dynamic> toAirtableEndFields() {
    return {
      AirtableConfig.fldProdEndTime: endTime!.toUtc().toIso8601String(),
    };
  }
}
