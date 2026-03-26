import '../config/airtable_config.dart';

class Operation {
  final String recordId;
  final String name;
  final String operation;
  final double standardTime;
  final double primaryTime;
  final double priceOperation;

  const Operation({
    required this.recordId,
    required this.name,
    required this.operation,
    required this.standardTime,
    required this.primaryTime,
    required this.priceOperation,
  });

  factory Operation.fromAirtable(Map<String, dynamic> record) {
    final fields = record['fields'] as Map<String, dynamic>? ?? {};
    final articlePrice =
        _parseNumeric(fields[AirtableConfig.fldOpArticlePrice]);
    return Operation(
      recordId: record['id'] as String? ?? '',
      name: fields[AirtableConfig.fldOpName] as String? ?? '',
      operation: fields[AirtableConfig.fldOpOperation] as String? ?? '',
      standardTime:
          _parseDurationSeconds(fields[AirtableConfig.fldOpStdTime]) ?? 0.0,
      primaryTime:
          _parseDurationSeconds(fields[AirtableConfig.fldOpPrimTime]) ?? 0.0,
      priceOperation: _parseNumeric(fields[AirtableConfig.fldOpPrice]) ??
          articlePrice ??
          0.0,
    );
  }

  static double? _parseNumeric(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is List && value.isNotEmpty) {
      return _parseNumeric(value.first);
    }

    final text = value.toString().replaceAll('\u00A0', ' ').trim();
    if (text.isEmpty) return null;

    final direct = double.tryParse(text);
    if (direct != null) return direct;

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

  static double? _parseDurationSeconds(dynamic value) {
    if (value == null) return null;
    if (value is List && value.isNotEmpty) {
      return _parseDurationSeconds(value.first);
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

  String get displayName => name.isNotEmpty ? name : operation;
  bool get hasValidTiming => standardTime > 0 || primaryTime > 0;
  bool get hasValidPrice => priceOperation > 0;
  bool get isProductionReady => hasValidTiming && hasValidPrice;

  @override
  String toString() => 'Operation($name, $priceOperation)';
}
