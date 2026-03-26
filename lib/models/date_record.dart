import '../config/airtable_config.dart';

class DateRecord {
  final String recordId;
  final String date;

  const DateRecord({required this.recordId, required this.date});

  factory DateRecord.fromAirtable(Map<String, dynamic> record) {
    final fields = record['fields'] as Map<String, dynamic>? ?? {};
    return DateRecord(
      recordId: record['id'] as String? ?? '',
      date: fields[AirtableConfig.fldDateDate] as String? ?? '',
    );
  }
}