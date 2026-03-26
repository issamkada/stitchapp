import '../config/airtable_config.dart';

class Employee {
  final String recordId;
  final String name;
  final String department;
  final String password;
  final double salaryDay;

  const Employee({
    required this.recordId,
    required this.name,
    required this.department,
    required this.password,
    required this.salaryDay,
  });

  factory Employee.fromAirtable(Map<String, dynamic> record) {
    final fields = record['fields'] as Map<String, dynamic>? ?? {};
    return Employee(
      recordId: record['id'] as String? ?? '',
      name: fields[AirtableConfig.fldEmpName] as String? ?? '',
      department: fields[AirtableConfig.fldEmpDept] as String? ?? '',
      password: fields[AirtableConfig.fldEmpPassword]?.toString().trim() ?? '',
      salaryDay:
          (fields[AirtableConfig.fldEmpSalaryDay] as num?)?.toDouble() ??
              (fields['Salary Day (from Employee)'] as num?)?.toDouble() ??
              0,
    );
  }

  @override
  String toString() => 'Employee($name, $department, $salaryDay)';
}