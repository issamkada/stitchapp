import '../config/airtable_config.dart';

class Article {
  final String recordId;
  final String name;

  const Article({
    required this.recordId,
    required this.name,
  });

  factory Article.fromAirtable(Map<String, dynamic> record) {
    final fields = record['fields'] as Map<String, dynamic>? ?? {};
    return Article(
      recordId: record['id'] as String? ?? '',
      name: fields[AirtableConfig.fldArtName] as String? ?? '',
    );
  }

  @override
  String toString() => 'Article($name)';
}