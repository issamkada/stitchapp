import '../config/airtable_config.dart';

class Paquet {
  final String recordId;
  final String paquet;
  final String barcodeId;
  final String paquetN;
  final String taille;
  final int feuilles;
  final String articleRecordId;

  const Paquet({
    required this.recordId,
    required this.paquet,
    required this.barcodeId,
    required this.paquetN,
    required this.taille,
    required this.feuilles,
    required this.articleRecordId,
  });

  factory Paquet.fromAirtable(Map<String, dynamic> record) {
    final fields = record['fields'] as Map<String, dynamic>? ?? {};

    final articleList =
        fields[AirtableConfig.fldPaqArticle] as List<dynamic>?;
    final articleId =
        (articleList != null && articleList.isNotEmpty)
            ? articleList.first as String
            : '';

    return Paquet(
      recordId: record['id'] as String? ?? '',
      paquet: fields[AirtableConfig.fldPaqPaquet] as String? ?? '',
      barcodeId: fields[AirtableConfig.fldPaqBarcode] as String? ?? '',
      paquetN: fields[AirtableConfig.fldPaqN]?.toString() ?? '',
      taille: fields[AirtableConfig.fldPaqTaille] as String? ?? '',
      feuilles:
          (fields[AirtableConfig.fldPaqFeuilles] as List<dynamic>?)?.fold<int>(
              0, (sum, v) => sum + ((v as num?)?.toInt() ?? 0)) ??
          (fields['Feuilles'] as num?)?.toInt() ??
          0,
      articleRecordId: articleId,
    );
  }

  String get displayName => paquet.isNotEmpty ? paquet : barcodeId;

  @override
  String toString() => 'Paquet($paquet, N°$paquetN, $taille, $feuilles pcs)';
}