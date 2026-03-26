import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/article.dart';
import '../models/operation.dart';
import '../models/paquet.dart';

/// How long cached data is considered fresh before a background refresh.
const Duration kCacheTTL = Duration(hours: 4);

// ── SharedPreferences keys ────────────────────────────────────────────────────
// These are INTERNAL storage keys — completely unrelated to Airtable field names.
// Changing table/field names in the admin page has zero effect on these.
const _kOpsKey = 'cache_v4_operations';
const _kOpsTs = 'cache_v4_operations_ts';
const _kArticlesKey = 'cache_v2_articles';
const _kArticlesTs = 'cache_v2_articles_ts';
const _kPaquetsKey = 'cache_v2_paquets';
const _kPaquetsTs = 'cache_v2_paquets_ts';

// ── Neutral serialisation helpers ─────────────────────────────────────────────
// Each model is serialised using FIXED internal keys (snake_case English).
// These never change regardless of what the Airtable columns are called.

Map<String, dynamic> _opToJson(Operation o) => {
      'rid': o.recordId,
      'name': o.name,
      'operation': o.operation,
      'std_time': o.standardTime,
      'prim_time': o.primaryTime,
      'price': o.priceOperation,
    };

Operation _opFromJson(Map<String, dynamic> j) => Operation(
      recordId: j['rid'] as String? ?? '',
      name: j['name'] as String? ?? '',
      operation: j['operation'] as String? ?? '',
      standardTime: (j['std_time'] as num?)?.toDouble() ?? 0,
      primaryTime: (j['prim_time'] as num?)?.toDouble() ?? 0,
      priceOperation: (j['price'] as num?)?.toDouble() ?? 0,
    );

Map<String, dynamic> _articleToJson(Article a) => {
      'rid': a.recordId,
      'name': a.name,
    };

Article _articleFromJson(Map<String, dynamic> j) => Article(
      recordId: j['rid'] as String? ?? '',
      name: j['name'] as String? ?? '',
    );

Map<String, dynamic> _paquetToJson(Paquet p) => {
      'rid': p.recordId,
      'paquet': p.paquet,
      'barcode': p.barcodeId,
      'paquet_n': p.paquetN,
      'taille': p.taille,
      'feuilles': p.feuilles,
      'article_id': p.articleRecordId,
    };

Paquet _paquetFromJson(Map<String, dynamic> j) => Paquet(
      recordId: j['rid'] as String? ?? '',
      paquet: j['paquet'] as String? ?? '',
      barcodeId: j['barcode'] as String? ?? '',
      paquetN: j['paquet_n'] as String? ?? '',
      taille: j['taille'] as String? ?? '',
      feuilles: (j['feuilles'] as num?)?.toInt() ?? 0,
      articleRecordId: j['article_id'] as String? ?? '',
    );

// ─────────────────────────────────────────────────────────────────────────────

class CacheService {
  CacheService._();
  static final CacheService instance = CacheService._();

  // ── In-memory layer ────────────────────────────────────────────────────────
  List<Operation>? _operations;
  List<Article>? _articles;
  final Map<String, Paquet> _paquetsByBarcode = {};

  bool get hasOperations => _operations != null && _operations!.isNotEmpty;
  bool get hasArticles => _articles != null && _articles!.isNotEmpty;
  bool get hasPaquets => _paquetsByBarcode.isNotEmpty;
  int get paquetCount => _paquetsByBarcode.length;

  List<Operation> get operations => List.unmodifiable(_operations ?? []);
  List<Article> get articles => List.unmodifiable(_articles ?? []);

  String _normalizeBarcode(String value) =>
      value.replaceAll(RegExp(r'\s+'), '').trim();

  /// Instant O(1) barcode lookup. Returns null if not cached.
  Paquet? getPaquetByBarcode(String barcode) =>
      _paquetsByBarcode[_normalizeBarcode(barcode)];

  // ── LOAD FROM DISK ─────────────────────────────────────────────────────────

  /// Reads previously saved data from SharedPreferences into memory.
  /// Call once in main() after AirtableConfig.load().
  Future<void> loadFromDisk() async {
    final prefs = await SharedPreferences.getInstance();

    final opsJson = prefs.getString(_kOpsKey);
    if (opsJson != null) {
      try {
        final list = jsonDecode(opsJson) as List<dynamic>;
        _operations =
            list.map((e) => _opFromJson(e as Map<String, dynamic>)).toList();
        debugPrint('Cache: ${_operations!.length} operations loaded');
      } catch (e) {
        debugPrint('Cache: operations parse error — $e');
        _operations = null;
      }
    }

    final artJson = prefs.getString(_kArticlesKey);
    if (artJson != null) {
      try {
        final list = jsonDecode(artJson) as List<dynamic>;
        _articles = list
            .map((e) => _articleFromJson(e as Map<String, dynamic>))
            .toList();
        debugPrint('Cache: ${_articles!.length} articles loaded');
      } catch (e) {
        debugPrint('Cache: articles parse error — $e');
        _articles = null;
      }
    }

    final paqJson = prefs.getString(_kPaquetsKey);
    if (paqJson != null) {
      try {
        final list = jsonDecode(paqJson) as List<dynamic>;
        _paquetsByBarcode.clear();
        for (final e in list) {
          final p = _paquetFromJson(e as Map<String, dynamic>);
          final normalized = _normalizeBarcode(p.barcodeId);
          if (normalized.isNotEmpty) _paquetsByBarcode[normalized] = p;
        }
        debugPrint('Cache: ${_paquetsByBarcode.length} paquets loaded');
      } catch (e) {
        debugPrint('Cache: paquets parse error — $e');
        _paquetsByBarcode.clear();
      }
    }
  }

  // ── SAVE TO DISK ───────────────────────────────────────────────────────────

  Future<void> saveOperations(List<Operation> ops) async {
    _operations = ops;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kOpsKey, jsonEncode(ops.map(_opToJson).toList()));
    await prefs.setString(_kOpsTs, DateTime.now().toIso8601String());
    debugPrint('Cache: ${ops.length} operations saved');
  }

  Future<void> saveArticles(List<Article> arts) async {
    _articles = arts;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _kArticlesKey, jsonEncode(arts.map(_articleToJson).toList()));
    await prefs.setString(_kArticlesTs, DateTime.now().toIso8601String());
    debugPrint('Cache: ${arts.length} articles saved');
  }

  Future<void> savePaquets(List<Paquet> paquets) async {
    _paquetsByBarcode.clear();
    for (final p in paquets) {
      final normalized = _normalizeBarcode(p.barcodeId);
      if (normalized.isNotEmpty) _paquetsByBarcode[normalized] = p;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _kPaquetsKey, jsonEncode(paquets.map(_paquetToJson).toList()));
    await prefs.setString(_kPaquetsTs, DateTime.now().toIso8601String());
    debugPrint('Cache: ${paquets.length} paquets saved');
  }

  /// Adds or updates a single paquet in memory only (no disk write).
  /// Used when a barcode scan returns a paquet not in the pre-cache.
  void upsertPaquet(Paquet p) {
    final normalized = _normalizeBarcode(p.barcodeId);
    if (normalized.isNotEmpty) _paquetsByBarcode[normalized] = p;
  }

  // ── STALENESS ─────────────────────────────────────────────────────────────

  Future<bool> isOperationsStale() => _isStale(_kOpsTs);
  Future<bool> isArticlesStale() => _isStale(_kArticlesTs);
  Future<bool> isPaquetsStale() => _isStale(_kPaquetsTs);

  Future<bool> _isStale(String tsKey) async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getString(tsKey);
    if (ts == null) return true;
    final saved = DateTime.tryParse(ts);
    if (saved == null) return true;
    return DateTime.now().difference(saved) > kCacheTTL;
  }

  // ── CLEAR ─────────────────────────────────────────────────────────────────

  Future<void> clearAll() async {
    _operations = null;
    _articles = null;
    _paquetsByBarcode.clear();
    final prefs = await SharedPreferences.getInstance();
    for (final key in [
      _kOpsKey,
      _kOpsTs,
      _kArticlesKey,
      _kArticlesTs,
      _kPaquetsKey,
      _kPaquetsTs,
    ]) {
      await prefs.remove(key);
    }
    debugPrint('Cache: cleared');
  }

  // ── LAST REFRESH TIME ─────────────────────────────────────────────────────

  Future<DateTime?> lastRefreshed() async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getString(_kOpsTs);
    return ts != null ? DateTime.tryParse(ts) : null;
  }
}
