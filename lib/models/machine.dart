import '../config/airtable_config.dart';

class Machine {
  final String recordId;
  final String name;
  final String deviceId;

  const Machine({
    required this.recordId,
    required this.name,
    required this.deviceId,
  });

  factory Machine.fromAirtable(Map<String, dynamic> record) {
    final fields = record['fields'] as Map<String, dynamic>? ?? {};
    return Machine(
      recordId: record['id'] as String? ?? '',
      name: fields[AirtableConfig.fldMachName] as String? ?? '',
      deviceId: fields[AirtableConfig.fldMachDeviceId] as String? ?? '',
    );
  }

  @override
  String toString() => 'Machine($name, $deviceId)';
}