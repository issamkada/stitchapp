import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/airtable_config.dart';
import '../models/article.dart';
import '../models/employee.dart';
import '../models/employee_day.dart';
import '../models/date_record.dart';
import '../models/machine.dart';
import '../models/sewing_set.dart';
import '../models/paquet.dart';
import '../models/operation.dart';
import '../models/production_log.dart';

class ProductionLogMetrics {
  final double? targetPaquetTimeSeconds;
  final double? justSalaryPaquetTimeSeconds;
  final double? targetTimeCoutPaquet;

  const ProductionLogMetrics({
    this.targetPaquetTimeSeconds,
    this.justSalaryPaquetTimeSeconds,
    this.targetTimeCoutPaquet,
  });
}

class AirtableFieldSchema {
  final String name;
  final String type;

  const AirtableFieldSchema({
    required this.name,
    required this.type,
  });
}

class AirtableTableSchema {
  final String id;
  final String name;
  final List<AirtableFieldSchema> fields;

  const AirtableTableSchema({
    required this.id,
    required this.name,
    required this.fields,
  });
}

class AirtableBaseSchema {
  final List<AirtableTableSchema> tables;

  const AirtableBaseSchema({
    required this.tables,
  });
}

class AirtableService {
  Future<AirtableBaseSchema> fetchBaseSchema() async {
    final url =
        'https://api.airtable.com/v0/meta/bases/${AirtableConfig.baseId}/tables';
    final response =
        await http.get(Uri.parse(url), headers: AirtableConfig.headers);

    if (response.statusCode != 200) {
      throw Exception(
          'Schema fetch failed ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final rawTables = data['tables'] as List<dynamic>? ?? const [];
    final tables = rawTables.map((rawTable) {
      final table = rawTable as Map<String, dynamic>;
      final rawFields = table['fields'] as List<dynamic>? ?? const [];
      return AirtableTableSchema(
        id: table['id'] as String? ?? '',
        name: table['name'] as String? ?? '',
        fields: rawFields
            .map((rawField) {
              final field = rawField as Map<String, dynamic>;
              return AirtableFieldSchema(
                name: field['name'] as String? ?? '',
                type: field['type'] as String? ?? '',
              );
            })
            .where((field) => field.name.trim().isNotEmpty)
            .toList(growable: false),
      );
    }).toList(growable: false);

    return AirtableBaseSchema(tables: tables);
  }

  Future<List<String>> _fetchSingleSelectChoices({
    required String tableName,
    required String fieldName,
  }) async {
    final url =
        'https://api.airtable.com/v0/meta/bases/${AirtableConfig.baseId}/tables';
    final response =
        await http.get(Uri.parse(url), headers: AirtableConfig.headers);

    if (response.statusCode != 200) {
      throw Exception(
          'Select choices fetch failed ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final tables = data['tables'] as List<dynamic>? ?? const [];

    for (final table in tables) {
      final tableMap = table as Map<String, dynamic>;
      if (tableMap['name'] != tableName) continue;

      final fields = tableMap['fields'] as List<dynamic>? ?? const [];
      for (final field in fields) {
        final fieldMap = field as Map<String, dynamic>;
        if (fieldMap['name'] != fieldName) continue;

        final options =
            fieldMap['options'] as Map<String, dynamic>? ?? const {};
        final choices = options['choices'] as List<dynamic>? ?? const [];
        final reasons = choices
            .map(
                (choice) => (choice as Map<String, dynamic>)['name'] as String?)
            .whereType<String>()
            .map((name) => name.trim())
            .where((name) => name.isNotEmpty)
            .toList(growable: false);
        if (reasons.isNotEmpty) return reasons;
      }
    }

    return const [];
  }

  // ─── MACHINES ───────────────────────────────────────────────────────────────
  Future<Machine?> findMachineByDeviceId(String deviceId) async {
    final cleanId = deviceId.trim();
    final formula =
        Uri.encodeComponent("{${AirtableConfig.fldMachDeviceId}}='$cleanId'");
    final url = '${AirtableConfig.tableUrl(AirtableConfig.machinesTable)}'
        '?filterByFormula=$formula&maxRecords=1';

    final response =
        await http.get(Uri.parse(url), headers: AirtableConfig.headers);
    if (response.statusCode != 200) {
      throw Exception(
          'Machines lookup failed ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final records = data['records'] as List<dynamic>? ?? [];

    if (records.isEmpty) {
      final nameEnc = Uri.encodeComponent(AirtableConfig.fldMachName);
      final devEnc = Uri.encodeComponent(AirtableConfig.fldMachDeviceId);
      final allUrl = '${AirtableConfig.tableUrl(AirtableConfig.machinesTable)}'
          '?fields%5B%5D=$nameEnc&fields%5B%5D=$devEnc&maxRecords=5';
      final allResp =
          await http.get(Uri.parse(allUrl), headers: AirtableConfig.headers);
      if (allResp.statusCode == 200) {
        final allData = jsonDecode(allResp.body) as Map<String, dynamic>;
        final allRecords = allData['records'] as List<dynamic>? ?? [];
        final ids = allRecords.map((r) {
          final f = r['fields'] as Map<String, dynamic>? ?? {};
          return '${f[AirtableConfig.fldMachName]}: '
              '"${f[AirtableConfig.fldMachDeviceId] ?? 'empty'}"';
        }).join(' | ');
        throw Exception(
            'Device not found. Your UUID: "$cleanId" | Machines: $ids');
      }
      return null;
    }
    return Machine.fromAirtable(records.first as Map<String, dynamic>);
  }

  // ─── EMPLOYEES ──────────────────────────────────────────────────────────────
  Future<Employee?> findEmployeeByBarcode(String barcode) async {
    final raw = barcode.trim();
    if (raw.isEmpty) return null;

    final exactMatch = await _findEmployeeByBarcode(
      raw,
      allowConfigResetRetry: true,
      fieldOverride: AirtableConfig.fldEmpBarcode,
      allowFieldFallbacks: true,
    );
    if (exactMatch != null) return exactMatch;

    final normalized = _normalizeBarcodeValue(raw);
    if (normalized.isEmpty || normalized == raw) {
      return null;
    }

    return _findEmployeeByBarcode(
      normalized,
      allowConfigResetRetry: false,
      fieldOverride: AirtableConfig.fldEmpBarcode,
      allowFieldFallbacks: true,
    );
  }

  Future<Employee?> _findEmployeeByBarcode(
    String barcode, {
    required bool allowConfigResetRetry,
    required String fieldOverride,
    required bool allowFieldFallbacks,
  }) async {
    final formula = Uri.encodeComponent("{$fieldOverride}='$barcode'");
    final url = '${AirtableConfig.tableUrl(AirtableConfig.employeesTable)}'
        '?filterByFormula=$formula&maxRecords=1';

    debugPrint('=== EMPLOYEE LOOKUP ===');
    debugPrint('Barcode: "$barcode"');
    debugPrint('URL: $url');

    final response =
        await http.get(Uri.parse(url), headers: AirtableConfig.headers);
    debugPrint('STATUS: ${response.statusCode}');
    debugPrint('RESPONSE: ${response.body}');

    if (response.statusCode != 200) {
      if (allowConfigResetRetry &&
          response.statusCode == 403 &&
          response.body.contains('INVALID_PERMISSIONS_OR_MODEL_NOT_FOUND')) {
        debugPrint(
            'Resetting Airtable config to defaults after 403 employee lookup');
        await AirtableConfig.resetToDefaults();
        return _findEmployeeByBarcode(
          barcode,
          allowConfigResetRetry: false,
          fieldOverride: AirtableConfig.fldEmpBarcode,
          allowFieldFallbacks: true,
        );
      }

      if (allowFieldFallbacks &&
          (response.statusCode == 422 ||
              response.body.contains('Unknown field name'))) {
        return _findEmployeeByBarcodeWithFallbacks(barcode);
      }

      if (allowFieldFallbacks &&
          response.statusCode == 403 &&
          response.body.contains('INVALID_PERMISSIONS_OR_MODEL_NOT_FOUND')) {
        return _findEmployeeByBarcodeWithFallbacks(barcode);
      }
      throw Exception(
          'Airtable error ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final records = data['records'] as List<dynamic>? ?? [];

    if (records.isEmpty && allowFieldFallbacks) {
      final fallback = await _findEmployeeByBarcodeWithFallbacks(
        barcode,
        skipField: fieldOverride,
      );
      if (fallback != null) return fallback;

      final normalizedMatch = await _findEmployeeByNormalizedBarcode(
        barcode,
        fieldOverride: fieldOverride,
      );
      if (normalizedMatch != null) return normalizedMatch;
    }

    if (records.isEmpty) {
      final sampleUrl =
          '${AirtableConfig.tableUrl(AirtableConfig.employeesTable)}'
          '?maxRecords=1';
      final sampleResp =
          await http.get(Uri.parse(sampleUrl), headers: AirtableConfig.headers);
      debugPrint('=== SAMPLE EMPLOYEE (to check field name) ===');
      debugPrint(sampleResp.body);
      debugPrint(
        'Employé introuvable pour barcode "$barcode" using field '
        '"$fieldOverride"',
      );
      return null;
    }

    return Employee.fromAirtable(records.first as Map<String, dynamic>);
  }

  Future<Employee?> _findEmployeeByBarcodeWithFallbacks(
    String barcode, {
    String? skipField,
  }) async {
    final candidateFields = <String>[
      AirtableConfig.fldEmpBarcode,
      'Barecod',
      'Barecode',
      'Barcode',
    ].where((field) => field.trim().isNotEmpty).toSet();

    for (final field in candidateFields) {
      if (field == skipField) continue;
      try {
        final employee = await _findEmployeeByBarcode(
          barcode,
          allowConfigResetRetry: false,
          fieldOverride: field,
          allowFieldFallbacks: false,
        );
        if (employee != null) {
          if (field != AirtableConfig.fldEmpBarcode) {
            await AirtableConfig.set(AirtableConfig.keyFldEmpBarcode, field);
          }
          return employee;
        }
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  Future<Employee?> _findEmployeeByNormalizedBarcode(
    String barcode, {
    required String fieldOverride,
  }) async {
    final normalizedTarget = _normalizeBarcodeValue(barcode);
    if (normalizedTarget.isEmpty) return null;

    String? offset;
    do {
      var url = '${AirtableConfig.tableUrl(AirtableConfig.employeesTable)}'
          '?pageSize=100';
      if (offset != null) {
        url += '&offset=${Uri.encodeComponent(offset)}';
      }

      final response =
          await http.get(Uri.parse(url), headers: AirtableConfig.headers);
      if (response.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final records = data['records'] as List<dynamic>? ?? [];
      for (final record in records) {
        final rec = record as Map<String, dynamic>;
        final fields = rec['fields'] as Map<String, dynamic>? ?? const {};
        final candidates = <String>[
          fields[fieldOverride]?.toString() ?? '',
          fields[AirtableConfig.fldEmpBarcode]?.toString() ?? '',
          fields['Barecod']?.toString() ?? '',
          fields['Barecode']?.toString() ?? '',
          fields['Barcode']?.toString() ?? '',
        ];
        final matched = candidates.any(
          (value) => _normalizeBarcodeValue(value) == normalizedTarget,
        );
        if (matched) {
          return Employee.fromAirtable(rec);
        }
      }

      offset = data['offset'] as String?;
    } while (offset != null && offset.isNotEmpty);

    return null;
  }

  String _normalizeBarcodeValue(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';
    return trimmed
        .replaceAll(RegExp(r'[\r\n\t ]+'), '')
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')
        .trim();
  }

  // ─── DATES TABLE ────────────────────────────────────────────────────────────
  Future<DateRecord?> findTodayDateRecord() async {
    final today = DateTime.now();
    final dateStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

    final formula = Uri.encodeComponent(
        "IS_SAME({${AirtableConfig.fldDateDate}}, '$dateStr', 'day')");
    final url = '${AirtableConfig.tableUrl(AirtableConfig.datesTable)}'
        '?filterByFormula=$formula&maxRecords=1';

    final response =
        await http.get(Uri.parse(url), headers: AirtableConfig.headers);
    if (response.statusCode != 200) {
      throw Exception(
          'Dates lookup failed: ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final records = data['records'] as List<dynamic>? ?? [];
    if (records.isEmpty) return null;
    return DateRecord.fromAirtable(records.first as Map<String, dynamic>);
  }

  // ─── EMPLOYEE DAY ───────────────────────────────────────────────────────────
  Future<EmployeeDay?> findEmployeeDayRecord(
      String employeeRecordId, String dateRecordId) async {
    final formula = Uri.encodeComponent(
        "AND(FIND('$employeeRecordId', ARRAYJOIN({${AirtableConfig.fldEdEmployee}})), "
        "FIND('$dateRecordId', ARRAYJOIN({${AirtableConfig.fldEdDate}})))");
    final url = '${AirtableConfig.tableUrl(AirtableConfig.employeeDayTable)}'
        '?filterByFormula=$formula&maxRecords=1';

    final response =
        await http.get(Uri.parse(url), headers: AirtableConfig.headers);
    if (response.statusCode != 200) {
      throw Exception(
          'EmployeeDay lookup failed: ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final records = data['records'] as List<dynamic>? ?? [];
    if (records.isEmpty) return null;
    return EmployeeDay.fromAirtable(records.first as Map<String, dynamic>);
  }

  Future<EmployeeDay> createEmployeeDayRecord(
      String employeeRecordId, String dateRecordId) async {
    final url = AirtableConfig.tableUrl(AirtableConfig.employeeDayTable);
    final body = jsonEncode({
      'fields': {
        AirtableConfig.fldEdEmployee: [employeeRecordId],
        AirtableConfig.fldEdDate: [dateRecordId],
      }
    });

    final response = await http.post(Uri.parse(url),
        headers: AirtableConfig.headers, body: body);

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          'EmployeeDay create failed: ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return EmployeeDay.fromAirtable(data);
  }

  Future<EmployeeDay?> findOrCreateEmployeeDay(String employeeRecordId) async {
    final dateRecord = await findTodayDateRecord();
    if (dateRecord == null) {
      throw Exception(
          'Aucun enregistrement trouvé pour aujourd\'hui dans la table '
          '${AirtableConfig.datesTable}. '
          'Vérifiez que la date d\'aujourd\'hui existe dans cette table.');
    }

    final existing =
        await findEmployeeDayRecord(employeeRecordId, dateRecord.recordId);
    if (existing != null) return existing;

    return createEmployeeDayRecord(employeeRecordId, dateRecord.recordId);
  }

  // ─── PAQUETS ────────────────────────────────────────────────────────────────
  Future<Paquet?> findPaquetByBarcode(String barcode) async {
    final formula =
        Uri.encodeComponent("{${AirtableConfig.fldPaqBarcode}}='$barcode'");
    final url = '${AirtableConfig.tableUrl(AirtableConfig.paquetsTable)}'
        '?filterByFormula=$formula&maxRecords=1';

    final response =
        await http.get(Uri.parse(url), headers: AirtableConfig.headers);
    if (response.statusCode != 200) {
      throw Exception(
          'Airtable error ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final records = data['records'] as List<dynamic>? ?? [];
    if (records.isEmpty) return null;
    return Paquet.fromAirtable(records.first as Map<String, dynamic>);
  }

  /// Fetches ALL paquets for pre-caching (paginated — Airtable max 100/page).
  Future<List<Paquet>> fetchAllPaquets() async {
    final List<Paquet> all = [];
    String? offset;

    do {
      var url = '${AirtableConfig.tableUrl(AirtableConfig.paquetsTable)}'
          '?pageSize=100';
      if (offset != null) url += '&offset=${Uri.encodeComponent(offset)}';

      final response =
          await http.get(Uri.parse(url), headers: AirtableConfig.headers);
      if (response.statusCode != 200) {
        throw Exception(
            'fetchAllPaquets failed ${response.statusCode}: ${response.body}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final records = data['records'] as List<dynamic>? ?? [];
      all.addAll(
          records.map((r) => Paquet.fromAirtable(r as Map<String, dynamic>)));

      offset = data['offset'] as String?;
    } while (offset != null);

    debugPrint('fetchAllPaquets: loaded ${all.length} total');
    return all;
  }

  // ─── OPERATIONS ─────────────────────────────────────────────────────────────
  Future<List<Operation>> fetchOperations() async {
    final fields = [
      AirtableConfig.fldOpName,
      AirtableConfig.fldOpOperation,
      AirtableConfig.fldOpStdTime,
      AirtableConfig.fldOpPrimTime,
      AirtableConfig.fldOpPrice,
      AirtableConfig.fldOpArticlePrice,
    ].map((f) => 'fields%5B%5D=${Uri.encodeComponent(f)}').join('&');

    final url =
        '${AirtableConfig.tableUrl(AirtableConfig.operationsTable)}?$fields';

    final response =
        await http.get(Uri.parse(url), headers: AirtableConfig.headers);
    if (response.statusCode != 200) {
      throw Exception(
          'Airtable error ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final records = data['records'] as List<dynamic>? ?? [];
    return records
        .map((r) => Operation.fromAirtable(r as Map<String, dynamic>))
        .toList();
  }

  Future<List<Operation>> fetchOperationsForArticle(
      String articleRecordId) async {
    if (articleRecordId.isEmpty) return fetchOperations();

    final articleUrl =
        '${AirtableConfig.tableUrl(AirtableConfig.articlesTable)}/$articleRecordId';
    final articleResponse =
        await http.get(Uri.parse(articleUrl), headers: AirtableConfig.headers);

    if (articleResponse.statusCode != 200) return fetchOperations();

    final articleData =
        jsonDecode(articleResponse.body) as Map<String, dynamic>;
    final fields = articleData['fields'] as Map<String, dynamic>? ?? {};
    final operationIds =
        (fields[AirtableConfig.fldArtOperations] as List<dynamic>?)
                ?.cast<String>() ??
            [];

    if (operationIds.isEmpty) return fetchOperations();

    final idConditions =
        operationIds.map((id) => "RECORD_ID()='$id'").join(',');
    final formula = Uri.encodeComponent('OR($idConditions)');
    final opsUrl = '${AirtableConfig.tableUrl(AirtableConfig.operationsTable)}'
        '?filterByFormula=$formula';

    final opsResponse =
        await http.get(Uri.parse(opsUrl), headers: AirtableConfig.headers);
    if (opsResponse.statusCode != 200) return fetchOperations();

    final opsData = jsonDecode(opsResponse.body) as Map<String, dynamic>;
    final records = opsData['records'] as List<dynamic>? ?? [];
    return records
        .map((r) => Operation.fromAirtable(r as Map<String, dynamic>))
        .toList();
  }

  // ─── ARTICLES ───────────────────────────────────────────────────────────────
  Future<List<Article>> fetchArticles() async {
    final fields = [
      AirtableConfig.fldArtName,
      AirtableConfig.fldArtOperations,
    ].map((f) => 'fields%5B%5D=${Uri.encodeComponent(f)}').join('&');

    final url =
        '${AirtableConfig.tableUrl(AirtableConfig.articlesTable)}?$fields';

    final response =
        await http.get(Uri.parse(url), headers: AirtableConfig.headers);
    if (response.statusCode != 200) {
      throw Exception('Articles fetch failed: ${response.statusCode}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final records = data['records'] as List<dynamic>? ?? [];
    return records
        .map((r) => Article.fromAirtable(r as Map<String, dynamic>))
        .toList();
  }

  // ─── PRODUCTION LOG — CREATE ─────────────────────────────────────────────────
  Future<String> createProductionLog(ProductionLog log) async {
    final tableUrl = AirtableConfig.tableUrl(AirtableConfig.productionLogTable);
    final fullCreateFields = Map<String, dynamic>.from(
      log.toAirtableSupplementalFields(),
    )..remove(AirtableConfig.fldProdName);
    fullCreateFields.addAll(log.toAirtableCoreCreateFields());

    var createBody = jsonEncode({'fields': fullCreateFields});
    debugPrint('=== PROD LOG CREATE ===\n$createBody');

    var createResp = await http.post(
      Uri.parse(tableUrl),
      headers: AirtableConfig.headers,
      body: createBody,
    );
    debugPrint('create → ${createResp.statusCode} ${createResp.body}');

    if (createResp.statusCode == 422) {
      createBody = jsonEncode({'fields': log.toAirtableCoreCreateFields()});
      debugPrint('retry create with core fields → $createBody');
      createResp = await http.post(
        Uri.parse(tableUrl),
        headers: AirtableConfig.headers,
        body: createBody,
      );
      debugPrint(
          'retry create with core fields → ${createResp.statusCode} ${createResp.body}');
    }

    if (createResp.statusCode == 422) {
      createBody = jsonEncode({'fields': log.toAirtableCreateFieldsWithName()});
      debugPrint('retry create with Name → $createBody');
      createResp = await http.post(
        Uri.parse(tableUrl),
        headers: AirtableConfig.headers,
        body: createBody,
      );
      debugPrint(
          'retry create with Name → ${createResp.statusCode} ${createResp.body}');
    }

    if (createResp.statusCode != 200 && createResp.statusCode != 201) {
      throw Exception(
        'ProductionLog create failed ${createResp.statusCode}\n'
        'BODY: $createBody\nRESPONSE: ${createResp.body}',
      );
    }

    final recordId =
        (jsonDecode(createResp.body) as Map<String, dynamic>)['id'] as String;
    final recordUrl = '$tableUrl/$recordId';
    for (final entry in log.toAirtableSupplementalFields().entries) {
      await _patchField(recordUrl, entry.key, entry.value);
    }

    return recordId;
  }

  Future<bool> _patchField(String url, String name, dynamic value) async {
    final body = jsonEncode({
      'fields': {name: value}
    });
    debugPrint('PATCH "$name" → $body');
    final resp = await http.patch(Uri.parse(url),
        headers: AirtableConfig.headers, body: body);
    debugPrint('  ${resp.statusCode} ${resp.body}');
    if (resp.statusCode == 200 || resp.statusCode == 201) return true;
    if (resp.statusCode == 422) {
      debugPrint('  ⚠ "$name" rejected (422) — skipping this field');
      return false;
    }
    debugPrint('  ✗ "$name" error ${resp.statusCode}');
    return false;
  }

  // ─── PRODUCTION LOG — PATCH END TIME ────────────────────────────────────────
  Future<void> updateProductionLogEndTime({
    required String recordId,
    required DateTime endTime,
    required int durationSeconds,
  }) async {
    final url =
        '${AirtableConfig.tableUrl(AirtableConfig.productionLogTable)}/$recordId';
    await _patchField(
        url, AirtableConfig.fldProdEndTime, endTime.toUtc().toIso8601String());
  }

  Future<ProductionLogMetrics> fetchProductionLogMetrics(
    String recordId, {
    int attempts = 4,
  }) async {
    final url =
        '${AirtableConfig.tableUrl(AirtableConfig.productionLogTable)}/$recordId';

    for (var attempt = 0; attempt < attempts; attempt++) {
      final response =
          await http.get(Uri.parse(url), headers: AirtableConfig.headers);
      if (response.statusCode != 200) {
        throw Exception(
            'ProductionLog metrics fetch failed ${response.statusCode}: ${response.body}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final fields =
          data['fields'] as Map<String, dynamic>? ?? const <String, dynamic>{};
      final target =
          _parseDurationField(fields[AirtableConfig.fldProdTargetTime]);
      final justSalary =
          _parseDurationField(fields[AirtableConfig.fldProdJustSalary]);
      final targetCost =
          _parseNumericField(fields[AirtableConfig.fldProdTargetCout]);

      if (target != null ||
          justSalary != null ||
          targetCost != null ||
          attempt == attempts - 1) {
        return ProductionLogMetrics(
          targetPaquetTimeSeconds: target,
          justSalaryPaquetTimeSeconds: justSalary,
          targetTimeCoutPaquet: targetCost,
        );
      }

      await Future.delayed(const Duration(milliseconds: 350));
    }

    return const ProductionLogMetrics();
  }

  double? _parseDurationField(dynamic value) {
    if (value == null) return null;
    if (value is List && value.isNotEmpty) {
      return _parseDurationField(value.first);
    }
    if (value is num) return value.toDouble();

    final text = value.toString().trim();
    if (text.isEmpty) return null;

    final direct = double.tryParse(text);
    if (direct != null) return direct;

    final parts = text.split(':');
    if (parts.length == 3) {
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;
      final s = int.tryParse(parts[2]) ?? 0;
      return (h * 3600 + m * 60 + s).toDouble();
    }
    if (parts.length == 2) {
      final m = int.tryParse(parts[0]) ?? 0;
      final s = int.tryParse(parts[1]) ?? 0;
      return (m * 60 + s).toDouble();
    }

    final unitMatch = RegExp(
      r'^(?:(\d+(?:[.,]\d+)?)\s*h)?\s*(?:(\d+(?:[.,]\d+)?)\s*m)?\s*(?:(\d+(?:[.,]\d+)?)\s*s)?$',
      caseSensitive: false,
    ).firstMatch(text.replaceAll('\u00A0', ' '));
    if (unitMatch != null) {
      final h = double.tryParse(unitMatch.group(1)?.replaceAll(',', '.') ?? '');
      final m = double.tryParse(unitMatch.group(2)?.replaceAll(',', '.') ?? '');
      final s = double.tryParse(unitMatch.group(3)?.replaceAll(',', '.') ?? '');
      final total = (h ?? 0) * 3600 + (m ?? 0) * 60 + (s ?? 0);
      if (total > 0) return total;
    }

    return null;
  }

  double? _parseNumericField(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is List && value.isNotEmpty) {
      return _parseNumericField(value.first);
    }

    final text = value.toString().replaceAll('\u00A0', ' ').trim();
    if (text.isEmpty) return null;

    final cleaned = text.replaceAll(RegExp(r'[^0-9,.\-]'), '');
    if (cleaned.isEmpty) return null;

    var normalized = cleaned;
    if (normalized.contains(',') && normalized.contains('.')) {
      if (normalized.lastIndexOf(',') > normalized.lastIndexOf('.')) {
        normalized = normalized.replaceAll('.', '').replaceAll(',', '.');
      } else {
        normalized = normalized.replaceAll(',', '');
      }
    } else if (normalized.contains(',')) {
      normalized = normalized.replaceAll(',', '.');
    }

    return double.tryParse(normalized);
  }

  Future<List<String>> fetchStopReasons() async {
    return _fetchSingleSelectChoices(
      tableName: AirtableConfig.stopsTable,
      fieldName: AirtableConfig.fldStopsReason,
    );
  }

  Future<void> updateProductionLogStopReason({
    required String recordId,
    required String reason,
  }) async {
    final url =
        '${AirtableConfig.tableUrl(AirtableConfig.productionLogTable)}/$recordId';
    await _patchField(url, AirtableConfig.fldProdStopReason, reason);
  }

  Future<List<String>> fetchPauseReasons() async {
    return _fetchSingleSelectChoices(
      tableName: AirtableConfig.pausesTable,
      fieldName: AirtableConfig.fldPausesReason,
    );
  }

  // ─── PAUSES ────────────────────────────────────────────────────────────────
  Future<String> createPause({
    required List<String> productionLogRecordIds,
    required DateTime startPause,
    required String reason,
  }) async {
    final url = AirtableConfig.tableUrl(AirtableConfig.pausesTable);
    final fields = <String, dynamic>{
      AirtableConfig.fldPausesProdLog: productionLogRecordIds,
      AirtableConfig.fldPausesStart: startPause.toUtc().toIso8601String(),
      AirtableConfig.fldPausesReason: reason,
    };

    final response = await http.post(
      Uri.parse(url),
      headers: AirtableConfig.headers,
      body: jsonEncode({'fields': fields}),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          'Pause create failed ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return data['id'] as String;
  }

  Future<void> updatePauseEndTime({
    required String recordId,
    required DateTime endPause,
  }) async {
    final url =
        '${AirtableConfig.tableUrl(AirtableConfig.pausesTable)}/$recordId';
    final response = await http.patch(
      Uri.parse(url),
      headers: AirtableConfig.headers,
      body: jsonEncode({
        'fields': {
          AirtableConfig.fldPausesEnd: endPause.toUtc().toIso8601String(),
        }
      }),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          'Pause update failed ${response.statusCode}: ${response.body}');
    }
  }

  Future<String> createStop({
    required List<String> productionLogRecordIds,
    required DateTime startStop,
    required String reason,
  }) async {
    final url = AirtableConfig.tableUrl(AirtableConfig.stopsTable);
    final fields = <String, dynamic>{
      AirtableConfig.fldStopsProdLog: productionLogRecordIds,
      AirtableConfig.fldStopsStart: startStop.toUtc().toIso8601String(),
      AirtableConfig.fldStopsReason: reason,
    };

    final response = await http.post(
      Uri.parse(url),
      headers: AirtableConfig.headers,
      body: jsonEncode({'fields': fields}),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          'Stop create failed ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return data['id'] as String;
  }

  Future<void> updateStopEndTime({
    required String recordId,
    required DateTime endStop,
  }) async {
    final url =
        '${AirtableConfig.tableUrl(AirtableConfig.stopsTable)}/$recordId';
    final response = await http.patch(
      Uri.parse(url),
      headers: AirtableConfig.headers,
      body: jsonEncode({
        'fields': {
          AirtableConfig.fldStopsEnd: endStop.toUtc().toIso8601String(),
        }
      }),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          'Stop update failed ${response.statusCode}: ${response.body}');
    }
  }

  // ─── SEWING SET ─────────────────────────────────────────────────────────────
  Future<SewingSet> createSewingSet({
    required String machineRecordId,
    required String articleRecordId,
    required String operationRecordId,
    required String employeeDayRecordId,
    required String employeeRecordId,
    required String dateRecordId,
    required DateTime startTime,
  }) async {
    final fields = <String, dynamic>{
      AirtableConfig.fldSsStartSet: startTime.toUtc().toIso8601String(),
    };

    if (articleRecordId.isNotEmpty) {
      fields[AirtableConfig.fldSsArticle] = [articleRecordId];
    }
    if (operationRecordId.isNotEmpty) {
      fields[AirtableConfig.fldSsOperation] = [operationRecordId];
    }
    if (employeeDayRecordId.isNotEmpty) {
      fields[AirtableConfig.fldSsEmployeeDay] = [employeeDayRecordId];
    }
    if (machineRecordId.isNotEmpty) {
      fields[AirtableConfig.fldSsMachine] = [machineRecordId];
    }
    if (dateRecordId.isNotEmpty) {
      fields[AirtableConfig.fldSsDate] = [dateRecordId];
    }

    final url = AirtableConfig.tableUrl(AirtableConfig.sewingSetTable);
    final body = jsonEncode({'fields': fields});

    final response = await http.post(Uri.parse(url),
        headers: AirtableConfig.headers, body: body);

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          'SewingSet create failed: ${response.statusCode}: ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return SewingSet.fromAirtable(data);
  }

  Future<void> updateSewingSetEndTime({
    required String sewingSetRecordId,
    required DateTime endTime,
  }) async {
    final url =
        '${AirtableConfig.tableUrl(AirtableConfig.sewingSetTable)}/$sewingSetRecordId';
    final body = jsonEncode({
      'fields': {
        AirtableConfig.fldSsEndSet: endTime.toUtc().toIso8601String(),
      }
    });

    final response = await http.patch(Uri.parse(url),
        headers: AirtableConfig.headers, body: body);

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
          'SewingSet update failed: ${response.statusCode}: ${response.body}');
    }
  }

  // ─── HISTORY ────────────────────────────────────────────────────────────────

  /// Fetches all Employee Day records for a given employee, across all dates.
  /// Returns them as raw maps so history_screen can parse with dynamic fields.
  Future<List<Map<String, dynamic>>> fetchEmployeeDayHistory(
      String employeeRecordId) async {
    final formula = Uri.encodeComponent(
        "FIND('$employeeRecordId', ARRAYJOIN({${AirtableConfig.fldEdEmployee}}))");

    final filteredRecords = await _fetchEmployeeDayRecords(formula: formula);
    final records = filteredRecords.isNotEmpty
        ? filteredRecords
        : await _fetchEmployeeDayRecords().then((all) => all.where((rec) {
              final fields = rec['fields'] as Map<String, dynamic>? ?? {};
              final rawEmployee = fields[AirtableConfig.fldEdEmployee];
              if (rawEmployee is List) {
                return rawEmployee.map((e) => e.toString()).contains(
                      employeeRecordId,
                    );
              }
              return rawEmployee?.toString() == employeeRecordId;
            }).toList(growable: false));

    return _mapEmployeeDayHistory(records);
  }

  Future<List<Map<String, dynamic>>> _fetchEmployeeDayRecords({
    String? formula,
  }) async {
    final all = <Map<String, dynamic>>[];
    String? offset;

    do {
      var url = '${AirtableConfig.tableUrl(AirtableConfig.employeeDayTable)}'
          '?pageSize=100';
      if (formula != null && formula.isNotEmpty) {
        url += '&filterByFormula=$formula';
      }
      if (offset != null) {
        url += '&offset=${Uri.encodeComponent(offset)}';
      }

      final response =
          await http.get(Uri.parse(url), headers: AirtableConfig.headers);
      if (response.statusCode != 200) {
        throw Exception(
            'fetchEmployeeDayHistory failed ${response.statusCode}: ${response.body}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final records = data['records'] as List<dynamic>? ?? [];
      all.addAll(records.cast<Map<String, dynamic>>());
      offset = data['offset'] as String?;
    } while (offset != null);

    return all;
  }

  Future<List<Map<String, dynamic>>> _mapEmployeeDayHistory(
      List<Map<String, dynamic>> records) async {
    final all = <Map<String, dynamic>>[];
    final dateRecordIds = <String>{};

    for (final rec in records) {
      final fields = rec['fields'] as Map<String, dynamic>? ?? {};
      final displayName = fields[AirtableConfig.fldEdName] as String? ?? '';

      String? dateRecordId;
      String dateStr =
          _extractDateStringFromFields(fields, displayName: displayName);

      final rawDate = fields[AirtableConfig.fldEdDate];
      if (rawDate is List && rawDate.isNotEmpty) {
        final first = rawDate.first.toString();
        if (first.startsWith('rec')) {
          dateRecordId = first;
          dateRecordIds.add(first);
        } else if (dateStr.isEmpty) {
          dateStr = _normalizeDateString(first);
        }
      } else if (rawDate is String && dateStr.isEmpty) {
        dateStr = _normalizeDateString(rawDate);
      }

      all.add({
        'recordId': rec['id'] as String? ?? '',
        'dateRecordId': dateRecordId ?? '',
        'dateStr': dateStr,
        'displayName': displayName,
      });
    }

    if (dateRecordIds.isNotEmpty) {
      final dateValues = await _fetchDateValuesByRecordId(dateRecordIds);
      for (final row in all) {
        if ((row['dateStr'] as String).isNotEmpty) continue;
        final dateRecordId = row['dateRecordId'] as String? ?? '';
        row['dateStr'] = dateValues[dateRecordId] ?? '';
      }
    }

    return all;
  }

  String _extractDateStringFromFields(
    Map<String, dynamic> fields, {
    String displayName = '',
  }) {
    final directKeys = <String>[
      AirtableConfig.fldDateDate,
      'Date',
      'Date (from ${AirtableConfig.fldEdDate})',
      'Date (from Date)',
    ];

    for (final key in directKeys) {
      final normalized = _normalizeDateValue(fields[key]);
      if (normalized.isNotEmpty) return normalized;
    }

    for (final entry in fields.entries) {
      final key = entry.key.toLowerCase();
      if (!key.contains('date')) continue;
      final normalized = _normalizeDateValue(entry.value);
      if (normalized.isNotEmpty) return normalized;
    }

    return _normalizeDateString(displayName);
  }

  String _normalizeDateValue(dynamic value) {
    if (value == null) return '';
    if (value is List && value.isNotEmpty) {
      for (final item in value) {
        final normalized = _normalizeDateString(item.toString());
        if (normalized.isNotEmpty) return normalized;
      }
      return '';
    }
    return _normalizeDateString(value.toString());
  }

  String _normalizeDateString(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return '';

    final iso = DateTime.tryParse(text);
    if (iso != null) {
      return '${iso.year.toString().padLeft(4, '0')}-'
          '${iso.month.toString().padLeft(2, '0')}-'
          '${iso.day.toString().padLeft(2, '0')}';
    }

    final dmy = RegExp(r'(\d{1,2})[/-](\d{1,2})[/-](\d{4})').firstMatch(text);
    if (dmy != null) {
      final day = int.tryParse(dmy.group(1)!) ?? 0;
      final month = int.tryParse(dmy.group(2)!) ?? 0;
      final year = int.tryParse(dmy.group(3)!) ?? 0;
      if (year > 0 && month > 0 && day > 0) {
        return '${year.toString().padLeft(4, '0')}-'
            '${month.toString().padLeft(2, '0')}-'
            '${day.toString().padLeft(2, '0')}';
      }
    }

    final ymd = RegExp(r'(\d{4})[/-](\d{1,2})[/-](\d{1,2})').firstMatch(text);
    if (ymd != null) {
      final year = int.tryParse(ymd.group(1)!) ?? 0;
      final month = int.tryParse(ymd.group(2)!) ?? 0;
      final day = int.tryParse(ymd.group(3)!) ?? 0;
      if (year > 0 && month > 0 && day > 0) {
        return '${year.toString().padLeft(4, '0')}-'
            '${month.toString().padLeft(2, '0')}-'
            '${day.toString().padLeft(2, '0')}';
      }
    }

    return '';
  }

  /// Fetches all Sewing Sets linked to a given Employee Day record.
  Future<List<Map<String, dynamic>>> fetchSewingSetsForEmployeeDay(
      String employeeDayRecordId) async {
    final all = <Map<String, dynamic>>[];
    String? offset;

    do {
      var url =
          '${AirtableConfig.tableUrl(AirtableConfig.sewingSetTable)}?pageSize=100';
      if (offset != null) url += '&offset=${Uri.encodeComponent(offset)}';

      final response =
          await http.get(Uri.parse(url), headers: AirtableConfig.headers);
      if (response.statusCode != 200) {
        throw Exception(
            'fetchSewingSetsForEmployeeDay failed ${response.statusCode}: ${response.body}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final records = data['records'] as List<dynamic>? ?? [];

      all.addAll(records.where((r) {
        final rec = r as Map<String, dynamic>;
        final fields = rec['fields'] as Map<String, dynamic>? ?? {};
        return _extractLinkedIds(fields[AirtableConfig.fldSsEmployeeDay])
            .contains(employeeDayRecordId);
      }).map((r) {
        final rec = r as Map<String, dynamic>;
        final fields = rec['fields'] as Map<String, dynamic>? ?? {};

        String firstStr(dynamic v) {
          if (v is List && v.isNotEmpty) return v.first.toString();
          if (v is String) return v;
          return '';
        }

        return {
          'recordId': rec['id'] as String? ?? '',
          'name': fields[AirtableConfig.fldSsName] as String? ?? '',
          'articleName': firstStr(
              fields['Article Name (from ${AirtableConfig.fldSsArticle})'] ??
                  fields['Article Name'] ??
                  fields[AirtableConfig.fldSsArticle]),
          'operationName': firstStr(fields[
                  'Operation Name (from ${AirtableConfig.fldSsOperation})'] ??
              fields['Operation Name'] ??
              fields[AirtableConfig.fldSsOperation]),
          'startSet': fields[AirtableConfig.fldSsStartSet] as String?,
          'endSet': fields[AirtableConfig.fldSsEndSet] as String?,
        };
      }));

      offset = data['offset'] as String?;
    } while (offset != null);

    return all;
  }

  /// Fetches all Production Log records linked to a given Sewing Set.
  Future<List<Map<String, dynamic>>> fetchPaquetLogsForSewingSet(
      String sewingSetRecordId) async {
    final all = <Map<String, dynamic>>[];
    String? offset;

    do {
      var url =
          '${AirtableConfig.tableUrl(AirtableConfig.productionLogTable)}?pageSize=100';
      if (offset != null) url += '&offset=${Uri.encodeComponent(offset)}';

      final response =
          await http.get(Uri.parse(url), headers: AirtableConfig.headers);
      if (response.statusCode != 200) {
        throw Exception(
            'fetchPaquetLogsForSewingSet failed ${response.statusCode}: ${response.body}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final records = data['records'] as List<dynamic>? ?? [];

      all.addAll(records.where((r) {
        final rec = r as Map<String, dynamic>;
        final fields = rec['fields'] as Map<String, dynamic>? ?? {};
        return _extractLinkedIds(fields[AirtableConfig.fldProdSewingSet])
            .contains(sewingSetRecordId);
      }).map((r) {
        final rec = r as Map<String, dynamic>;
        final fields = rec['fields'] as Map<String, dynamic>? ?? {};

        double? firstNum(dynamic v) {
          if (v == null) return null;
          if (v is num) return v.toDouble();
          if (v is List && v.isNotEmpty) {
            final first = v.first;
            if (first is num) return first.toDouble();
            return _parseNumericField(first.toString());
          }
          return _parseNumericField(v.toString());
        }

        final qty = (firstNum(fields['Qty Paquet'] ??
                    fields['Feuilles (from Paquets)'] ??
                    fields['Feuilles'] ??
                    0))
                ?.toInt() ??
            0;

        return {
          'recordId': rec['id'] as String? ?? '',
          'paquetName': _resolvePaquetName(fields),
          'operationName': _resolveOperationName(fields),
          'qty': qty,
          'startTime': fields[AirtableConfig.fldProdStartTime] as String?,
          'endTime': fields[AirtableConfig.fldProdEndTime] as String?,
          'targetTime':
              _parseDurationField(fields[AirtableConfig.fldProdTargetTime]),
          'justSalaryTime':
              _parseDurationField(fields[AirtableConfig.fldProdJustSalary]),
          'coutPaquet': firstNum(fields[AirtableConfig.fldProdTargetCout]),
        };
      }));

      offset = data['offset'] as String?;
    } while (offset != null);

    return all;
  }

  Future<Map<String, String>> _fetchDateValuesByRecordId(
      Set<String> dateRecordIds) async {
    final result = <String, String>{};
    for (final recordId in dateRecordIds) {
      final url =
          '${AirtableConfig.tableUrl(AirtableConfig.datesTable)}/$recordId';
      final response =
          await http.get(Uri.parse(url), headers: AirtableConfig.headers);
      if (response.statusCode != 200) {
        debugPrint(
            'Date lookup failed for $recordId: ${response.statusCode} ${response.body}');
        continue;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final fields = data['fields'] as Map<String, dynamic>? ?? const {};
      final rawValue = fields[AirtableConfig.fldDateDate];
      if (rawValue is String && rawValue.trim().isNotEmpty) {
        result[recordId] = rawValue.trim();
      } else if (rawValue is List && rawValue.isNotEmpty) {
        result[recordId] = rawValue.first.toString().trim();
      }
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> fetchProductionLogsForEmployeeDay(
      String employeeDayRecordId) async {
    final employeeDayRecord = await _fetchRecordById(
      AirtableConfig.employeeDayTable,
      employeeDayRecordId,
    );
    final employeeDayFields =
        employeeDayRecord['fields'] as Map<String, dynamic>? ?? const {};

    final linkedProductionLogIds = _extractLinkedRecordIds(
      employeeDayFields,
      explicitKeys: const ['Production Logs', 'Production Log'],
      requiredWords: const ['production', 'log'],
    );
    if (linkedProductionLogIds.isNotEmpty) {
      final logs = await _fetchProductionLogsByIds(linkedProductionLogIds);
      if (logs.isNotEmpty) return logs;
    }

    final logsByEmployeeDay =
        await _fetchProductionLogsLinkedToEmployeeDay(employeeDayRecordId);
    if (logsByEmployeeDay.isNotEmpty) return logsByEmployeeDay;

    final sewingSetIds = _extractLinkedRecordIds(
      employeeDayFields,
      explicitKeys: const ['Sewing Sets', 'Sewing Set'],
      requiredWords: const ['sewing', 'set'],
    );
    if (sewingSetIds.isNotEmpty) {
      final allLogs = <Map<String, dynamic>>[];
      for (final sewingSetId in sewingSetIds) {
        final logs = await fetchPaquetLogsForSewingSet(sewingSetId);
        allLogs.addAll(logs);
      }
      if (allLogs.isNotEmpty) return allLogs;
    }

    final sewingSets = await fetchSewingSetsForEmployeeDay(employeeDayRecordId);
    final allLogs = <Map<String, dynamic>>[];

    for (final sewingSet in sewingSets) {
      final sewingSetId = sewingSet['recordId'] as String? ?? '';
      if (sewingSetId.isEmpty) continue;

      final logs = await fetchPaquetLogsForSewingSet(sewingSetId);
      for (final log in logs) {
        allLogs.add({
          ...log,
          'sewingSetRecordId': sewingSetId,
          'sewingSetName': sewingSet['name'] as String? ?? '',
          'articleName': sewingSet['articleName'] as String? ?? '',
        });
      }
    }

    return allLogs;
  }

  Future<Map<String, dynamic>> _fetchRecordById(
    String tableName,
    String recordId,
  ) async {
    final url = '${AirtableConfig.tableUrl(tableName)}/$recordId';
    final response =
        await http.get(Uri.parse(url), headers: AirtableConfig.headers);
    if (response.statusCode != 200) {
      throw Exception(
          'Record fetch failed ${response.statusCode}: ${response.body}');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  List<String> _extractLinkedRecordIds(
    Map<String, dynamic> fields, {
    List<String> explicitKeys = const [],
    List<String> requiredWords = const [],
  }) {
    for (final key in explicitKeys) {
      final ids = _extractLinkedIds(fields[key]);
      if (ids.isNotEmpty) return ids;
    }

    for (final entry in fields.entries) {
      final key = entry.key.toLowerCase();
      if (requiredWords.isNotEmpty &&
          requiredWords.any((word) => !key.contains(word))) {
        continue;
      }
      final ids = _extractLinkedIds(entry.value);
      if (ids.isNotEmpty) return ids;
    }

    return const [];
  }

  List<String> _extractLinkedIds(dynamic value) {
    if (value is! List || value.isEmpty) return const [];
    final ids = value
        .map((item) => item.toString().trim())
        .where((item) => item.startsWith('rec'))
        .toList(growable: false);
    return ids;
  }

  Future<List<Map<String, dynamic>>> _fetchProductionLogsByIds(
      List<String> recordIds) async {
    final all = <Map<String, dynamic>>[];
    for (var i = 0; i < recordIds.length; i += 10) {
      final batch = recordIds.skip(i).take(10).toList(growable: false);
      final conditions = batch.map((id) => "RECORD_ID()='$id'").join(',');
      final formula = Uri.encodeComponent('OR($conditions)');
      all.addAll(await _fetchProductionLogsByFormula(formula));
    }
    return all;
  }

  Future<List<Map<String, dynamic>>> _fetchProductionLogsLinkedToEmployeeDay(
      String employeeDayRecordId) async {
    final all = <Map<String, dynamic>>[];
    String? offset;

    do {
      var url =
          '${AirtableConfig.tableUrl(AirtableConfig.productionLogTable)}?pageSize=100';
      if (offset != null) url += '&offset=${Uri.encodeComponent(offset)}';

      final response =
          await http.get(Uri.parse(url), headers: AirtableConfig.headers);
      if (response.statusCode != 200) {
        throw Exception(
            'fetchProductionLogsLinkedToEmployeeDay failed ${response.statusCode}: ${response.body}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final records = data['records'] as List<dynamic>? ?? [];
      all.addAll(records.where((record) {
        final rec = record as Map<String, dynamic>;
        final fields = rec['fields'] as Map<String, dynamic>? ?? {};
        return _extractLinkedIds(fields[AirtableConfig.fldProdEmployeeDay])
            .contains(employeeDayRecordId);
      }).map(
          (record) => _mapProductionLogRecord(record as Map<String, dynamic>)));
      offset = data['offset'] as String?;
    } while (offset != null);

    return all;
  }

  Future<List<Map<String, dynamic>>> _fetchProductionLogsByFormula(
      String formula) async {
    final all = <Map<String, dynamic>>[];
    String? offset;

    do {
      var url = '${AirtableConfig.tableUrl(AirtableConfig.productionLogTable)}'
          '?filterByFormula=$formula&pageSize=100';
      if (offset != null) url += '&offset=${Uri.encodeComponent(offset)}';

      final response =
          await http.get(Uri.parse(url), headers: AirtableConfig.headers);
      if (response.statusCode != 200) {
        throw Exception(
            'fetchProductionLogsByFormula failed ${response.statusCode}: ${response.body}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final records = data['records'] as List<dynamic>? ?? [];
      all.addAll(records.map(
          (record) => _mapProductionLogRecord(record as Map<String, dynamic>)));
      offset = data['offset'] as String?;
    } while (offset != null);

    return all;
  }

  Map<String, dynamic> _mapProductionLogRecord(Map<String, dynamic> rec) {
    final fields = rec['fields'] as Map<String, dynamic>? ?? {};

    String firstStr(dynamic v) {
      if (v is List && v.isNotEmpty) return v.first.toString();
      if (v is String) return v;
      return '';
    }

    double? firstNum(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      if (v is List && v.isNotEmpty) {
        final first = v.first;
        if (first is num) return first.toDouble();
        return _parseNumericField(first.toString());
      }
      return _parseNumericField(v.toString());
    }

    final qty = (firstNum(fields[AirtableConfig.fldProdQty] ??
                fields['Qty Paquet'] ??
                fields['Feuilles (from Paquets)'] ??
                fields['Feuilles'] ??
                0))
            ?.toInt() ??
        0;

    return {
      'recordId': rec['id'] as String? ?? '',
      'paquetName': _resolvePaquetName(fields),
      'operationName': _resolveOperationName(fields),
      'sewingSetName': _resolveSewingSetName(fields),
      'articleName': firstStr(fields['Article Name (from Article)'] ??
          fields['Article Name'] ??
          fields['Article (from Paquet)'] ??
          ''),
      'qty': qty,
      'startTime': fields[AirtableConfig.fldProdStartTime] as String?,
      'endTime': fields[AirtableConfig.fldProdEndTime] as String?,
      'type': firstStr(fields[AirtableConfig.fldProdType]),
      'stopReason': firstStr(fields[AirtableConfig.fldProdStopReason]),
      'targetTime':
          _parseDurationField(fields[AirtableConfig.fldProdTargetTime]),
      'justSalaryTime':
          _parseDurationField(fields[AirtableConfig.fldProdJustSalary]),
      'coutPaquet': firstNum(fields[AirtableConfig.fldProdTargetCout]),
    };
  }

  String _resolvePaquetName(Map<String, dynamic> fields) {
    final direct = _firstReadable(
      fields['Paquet Name (from ${AirtableConfig.fldProdPaquet})'] ??
          fields['Paquet Name'],
    );
    if (direct.isNotEmpty) return direct;

    final fromName = _derivePaquetNameFromLogName(fields['Name'] as String?);
    if (fromName.isNotEmpty) return fromName;

    return _firstReadable(fields[AirtableConfig.fldProdPaquet]);
  }

  String _resolveOperationName(Map<String, dynamic> fields) {
    final direct = _firstReadable(
      fields['Operation Name (from ${AirtableConfig.fldProdOperation})'] ??
          fields['Operation Name (from Operation)'] ??
          fields['Operation Name'],
    );
    if (direct.isNotEmpty) return direct;

    final sewingSetDisplay = _firstReadable(fields['Sewing Sets']).isNotEmpty
        ? _firstReadable(fields['Sewing Sets'])
        : _firstReadable(fields['Sewing Set Name']);
    final fromSewingSet =
        _deriveOperationNameFromSewingSetDisplay(sewingSetDisplay);
    if (fromSewingSet.isNotEmpty) return fromSewingSet;

    return _firstReadable(fields[AirtableConfig.fldProdOperation]);
  }

  String _resolveSewingSetName(Map<String, dynamic> fields) {
    final direct = _firstReadable(
      fields['Sewing Sets'] ??
          fields['Sewing Set Name (from ${AirtableConfig.fldProdSewingSet})'] ??
          fields['Sewing Set Name'],
    );
    if (direct.isNotEmpty) return direct;
    return _firstReadable(fields[AirtableConfig.fldProdSewingSet]);
  }

  String _firstReadable(dynamic value) {
    if (value is List && value.isNotEmpty) {
      for (final item in value) {
        final text = item.toString().trim();
        if (text.isEmpty || text.startsWith('rec')) continue;
        return text;
      }
      return '';
    }
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty || text.startsWith('rec')) return '';
    return text;
  }

  String _derivePaquetNameFromLogName(String? logName) {
    final text = logName?.trim() ?? '';
    if (text.isEmpty) return '';
    final match = RegExp(r'-(\d+(?:\.\d+)+)-\d+$').firstMatch(text);
    return match?.group(1)?.trim() ?? '';
  }

  String _deriveOperationNameFromSewingSetDisplay(String display) {
    final text = display.trim();
    if (text.isEmpty) return '';
    final match = RegExp(r'(\d+\s*-\s*.+)$').firstMatch(text);
    return match?.group(1)?.trim() ?? '';
  }
}
