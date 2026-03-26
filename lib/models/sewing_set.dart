import '../config/airtable_config.dart';

class SewingSet {
  final String recordId;
  final String name;

  const SewingSet({
    required this.recordId,
    required this.name,
  });

  factory SewingSet.fromAirtable(Map<String, dynamic> record) {
    final fields = record['fields'] as Map<String, dynamic>? ?? {};
    return SewingSet(
      recordId: record['id'] as String? ?? '',
      name: fields[AirtableConfig.fldSsName] as String? ?? '',
    );
  }
}