import '../config/airtable_config.dart';

class EmployeeDay {
  final String recordId;
  final String employeeRecordId;
  final String dateRecordId;
  final String displayName;

  const EmployeeDay({
    required this.recordId,
    required this.employeeRecordId,
    required this.dateRecordId,
    required this.displayName,
  });

  factory EmployeeDay.fromAirtable(Map<String, dynamic> record) {
    final fields = record['fields'] as Map<String, dynamic>? ?? {};

    final empList = fields[AirtableConfig.fldEdEmployee] as List<dynamic>?;
    final dateList = fields[AirtableConfig.fldEdDate] as List<dynamic>?;

    return EmployeeDay(
      recordId: record['id'] as String? ?? '',
      employeeRecordId:
          (empList?.isNotEmpty == true) ? empList!.first as String : '',
      dateRecordId:
          (dateList?.isNotEmpty == true) ? dateList!.first as String : '',
      displayName: fields[AirtableConfig.fldEdName] as String? ?? '',
    );
  }
}