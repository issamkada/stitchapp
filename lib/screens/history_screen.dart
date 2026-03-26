import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../models/employee.dart';
import '../services/airtable_service.dart';

const _kBg = Color(0xFF13161B);
const _kSurface = Color(0xFF1A1E24);
const _kCard = Color(0xFF21262E);
const _kBorder = Color(0xFF2C323C);
const _kGreen = Color(0xFF27C93F);
const _kOrange = Color(0xFFFF9F0A);
const _kRed = Color(0xFFFF453A);
const _kBlue = Color(0xFF3A86FF);
const _kGold = Color(0xFFFFD60A);
const _kText = Color(0xFFF0F2F5);
const _kDim = Color(0xFF8A919E);

// Cache keys and TTL
const _kCachePrefix = 'history_cache_';
const _kCacheTsPrefix = 'history_ts_';
const Duration _kCacheTTL = Duration(hours: 2);

class _EmployeeDayRecord {
  final List<String> recordIds;
  final String dateRecordId;
  final String dateStr;
  final String displayName;

  const _EmployeeDayRecord({
    required this.recordIds,
    required this.dateRecordId,
    required this.dateStr,
    required this.displayName,
  });

  DateTime? get date => DateTime.tryParse(dateStr);
  int get year => date?.year ?? 0;
  int get month => date?.month ?? 0;
  int get day => date?.day ?? 0;

  Map<String, dynamic> toJson() => {
        'recordIds': recordIds,
        'dateRecordId': dateRecordId,
        'dateStr': dateStr,
        'displayName': displayName,
      };

  factory _EmployeeDayRecord.fromJson(Map<String, dynamic> json) =>
      _EmployeeDayRecord(
        recordIds: (json['recordIds'] as List<dynamic>).cast<String>(),
        dateRecordId: json['dateRecordId'] as String,
        dateStr: json['dateStr'] as String,
        displayName: json['displayName'] as String,
      );
}

class _DayProductionLogRecord {
  final String recordId;
  final String paquetName;
  final String operationName;
  final String sewingSetName;
  final String articleName;
  final int qty;
  final DateTime? startTime;
  final DateTime? endTime;
  final double? targetTimeSeconds;
  final double? justSalaryTimeSeconds;
  final double? coutPaquet;

  const _DayProductionLogRecord({
    required this.recordId,
    required this.paquetName,
    required this.operationName,
    required this.sewingSetName,
    required this.articleName,
    required this.qty,
    this.startTime,
    this.endTime,
    this.targetTimeSeconds,
    this.justSalaryTimeSeconds,
    this.coutPaquet,
  });

  Duration? get duration => (startTime != null && endTime != null)
      ? endTime!.difference(startTime!)
      : null;

  String get durationLabel {
    final d = duration;
    if (d == null) return '—';
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return m > 0 ? '${m}m ${s.toString().padLeft(2, '0')}s' : '${d.inSeconds}s';
  }

  String get timeRangeLabel {
    if (startTime == null && endTime == null) return 'Heure indisponible';
    final start = startTime != null ? _fmtTime(startTime!) : '--:--';
    final end = endTime != null ? _fmtTime(endTime!) : '--:--';
    return '$start → $end';
  }

  Color get perfColor {
    final d = duration;
    final target = targetTimeSeconds;
    final limit = justSalaryTimeSeconds;
    if (d == null || target == null || target <= 0) return _kDim;
    final actual = d.inSeconds.toDouble();
    if (actual <= target) return _kGreen;
    if (limit != null && limit > 0 && actual <= limit) return _kOrange;
    return _kRed;
  }

  Map<String, dynamic> toJson() => {
        'recordId': recordId,
        'paquetName': paquetName,
        'operationName': operationName,
        'sewingSetName': sewingSetName,
        'articleName': articleName,
        'qty': qty,
        'startTime': startTime?.toIso8601String(),
        'endTime': endTime?.toIso8601String(),
        'targetTimeSeconds': targetTimeSeconds,
        'justSalaryTimeSeconds': justSalaryTimeSeconds,
        'coutPaquet': coutPaquet,
      };

  factory _DayProductionLogRecord.fromJson(Map<String, dynamic> json) =>
      _DayProductionLogRecord(
        recordId: json['recordId'] as String,
        paquetName: json['paquetName'] as String,
        operationName: json['operationName'] as String,
        sewingSetName: json['sewingSetName'] as String,
        articleName: json['articleName'] as String,
        qty: json['qty'] as int,
        startTime: json['startTime'] != null
            ? DateTime.parse(json['startTime'] as String)
            : null,
        endTime: json['endTime'] != null
            ? DateTime.parse(json['endTime'] as String)
            : null,
        targetTimeSeconds: json['targetTimeSeconds'] as double?,
        justSalaryTimeSeconds: json['justSalaryTimeSeconds'] as double?,
        coutPaquet: json['coutPaquet'] as double?,
      );
}

class HistoryScreen extends StatefulWidget {
  final Employee employee;
  final AirtableService airtable;

  const HistoryScreen({
    super.key,
    required this.employee,
    required this.airtable,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  int? _selectedYear;
  int? _selectedMonth;
  _EmployeeDayRecord? _selectedDay;

  List<_EmployeeDayRecord> _allDays = [];
  List<_DayProductionLogRecord> _dayLogs = [];

  bool _loadingFromCache = true;
  bool _loadingDays = false;
  bool _loadingDayLogs = false;
  String? _error;

  List<int> get _years {
    final years =
        _allDays.map((d) => d.year).where((y) => y > 0).toSet().toList();
    years.sort((a, b) => b.compareTo(a));
    return years;
  }

  List<int> _monthsForYear(int year) {
    final months = _allDays
        .where((d) => d.year == year)
        .map((d) => d.month)
        .where((m) => m > 0)
        .toSet()
        .toList();
    months.sort((a, b) => b.compareTo(a));
    return months;
  }

  List<_EmployeeDayRecord> _daysForYearMonth(int year, int month) {
    final days =
        _allDays.where((d) => d.year == year && d.month == month).toList();
    days.sort(
        (a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
    return days;
  }

  @override
  void initState() {
    super.initState();
    _loadFromCacheThenRefresh();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CACHE MANAGEMENT
  // ══�����═══════════════════════════════════════════════════════════════════════

  Future<void> _loadFromCacheThenRefresh() async {
    // Try to load from cache first
    final cached = await _loadDaysFromCache();
    if (cached) {
      setState(() => _loadingFromCache = false);
      // Check if cache is stale and refresh in background
      final isStale = await _isCacheStale();
      if (isStale) {
        _loadAllDays(silent: true);
      }
    } else {
      setState(() => _loadingFromCache = false);
      _loadAllDays();
    }
  }

  Future<bool> _loadDaysFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = '$_kCachePrefix${widget.employee.recordId}_days';
      final cached = prefs.getString(cacheKey);

      if (cached == null) return false;

      final List<dynamic> data = jsonDecode(cached);
      final days = data
          .map((item) => _EmployeeDayRecord.fromJson(item as Map<String, dynamic>))
          .toList();

      setState(() {
        _allDays = days;
      });

      debugPrint('✓ Loaded ${days.length} days from cache');
      return true;
    } catch (e) {
      debugPrint('Cache load error: $e');
      return false;
    }
  }

  Future<void> _saveDaysToCache(List<_EmployeeDayRecord> days) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = '$_kCachePrefix${widget.employee.recordId}_days';
      final tsKey = '$_kCacheTsPrefix${widget.employee.recordId}_days';

      final data = days.map((day) => day.toJson()).toList();

      await prefs.setString(cacheKey, jsonEncode(data));
      await prefs.setString(tsKey, DateTime.now().toIso8601String());
      debugPrint('✓ Saved ${days.length} days to cache');
    } catch (e) {
      debugPrint('Cache save error: $e');
    }
  }

  Future<bool> _isCacheStale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final tsKey = '$_kCacheTsPrefix${widget.employee.recordId}_days';
      final ts = prefs.getString(tsKey);

      if (ts == null) return true;

      final cached = DateTime.tryParse(ts);
      if (cached == null) return true;

      return DateTime.now().difference(cached) > _kCacheTTL;
    } catch (e) {
      return true;
    }
  }

  Future<bool> _loadDayDetailsFromCache(_EmployeeDayRecord day) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey =
          '$_kCachePrefix${widget.employee.recordId}_day_${day.dateStr}';
      final cached = prefs.getString(cacheKey);

      if (cached == null) return false;

      final List<dynamic> data = jsonDecode(cached);
      final logs = data
          .map((item) =>
              _DayProductionLogRecord.fromJson(item as Map<String, dynamic>))
          .toList();

      setState(() {
        _dayLogs = logs;
      });

      debugPrint('✓ Loaded ${logs.length} logs from cache for ${day.dateStr}');
      return true;
    } catch (e) {
      debugPrint('Day cache load error: $e');
      return false;
    }
  }

  Future<void> _saveDayDetailsToCache(
      _EmployeeDayRecord day, List<_DayProductionLogRecord> logs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey =
          '$_kCachePrefix${widget.employee.recordId}_day_${day.dateStr}';

      final data = logs.map((log) => log.toJson()).toList();

      await prefs.setString(cacheKey, jsonEncode(data));
      debugPrint('✓ Saved ${logs.length} logs to cache for ${day.dateStr}');
    } catch (e) {
      debugPrint('Day cache save error: $e');
    }
  }

  // ══════════════════════════════════════════════════════════════════════���════
  // DATA LOADING
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _loadAllDays({bool silent = false}) async {
    setState(() {
      _loadingDays = !silent;
      _error = null;
    });
    try {
      final raw = await widget.airtable
          .fetchEmployeeDayHistory(widget.employee.recordId);
      final grouped = <String, List<Map<String, String>>>{};
      for (final row in raw) {
        final dateStr = (row['dateStr'] as String? ?? '').trim();
        if (dateStr.isEmpty) continue;
        grouped.putIfAbsent(dateStr, () => []).add({
          'recordId': row['recordId'] as String? ?? '',
          'dateRecordId': row['dateRecordId'] as String? ?? '',
          'displayName': row['displayName'] as String? ?? '',
        });
      }

      final days = grouped.entries.map((entry) {
        final rows = entry.value;
        final recordIds = rows
            .map((row) => row['recordId'] ?? '')
            .where((id) => id.isNotEmpty)
            .toSet()
            .toList();
        final displayName =
            rows.map((row) => row['displayName'] ?? '').firstWhere(
                  (value) => value.trim().isNotEmpty,
                  orElse: () => entry.key,
                );
        final dateRecordId =
            rows.map((row) => row['dateRecordId'] ?? '').firstWhere(
                  (value) => value.trim().isNotEmpty,
                  orElse: () => '',
                );

        return _EmployeeDayRecord(
          recordIds: recordIds,
          dateRecordId: dateRecordId,
          dateStr: entry.key,
          displayName: displayName,
        );
      }).toList();
      setState(() {
        _allDays = days;
        _loadingDays = false;
      });

      // Save to cache
      await _saveDaysToCache(days);
    } catch (e) {
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _loadingDays = false;
      });
    }
  }

  Future<void> _loadDayDetails(_EmployeeDayRecord day) async {
    // Try cache first
    final cached = await _loadDayDetailsFromCache(day);

    setState(() {
      _selectedDay = day;
      if (!cached) _dayLogs = [];
      _loadingDayLogs = true;
      _error = null;
    });
    try {
      final merged = <String, Map<String, dynamic>>{};
      for (final recordId in day.recordIds) {
        final raw =
            await widget.airtable.fetchProductionLogsForEmployeeDay(recordId);
        for (final row in raw) {
          final logId = row['recordId'] as String? ?? '';
          if (logId.isEmpty) continue;
          merged[logId] = row;
        }
      }

      final raw = merged.values.toList();
      final logs = raw
          .map((m) => _DayProductionLogRecord(
                recordId: m['recordId'] as String? ?? '',
                paquetName: m['paquetName'] as String? ?? '',
                operationName: m['operationName'] as String? ?? '',
                sewingSetName: m['sewingSetName'] as String? ?? '',
                articleName: m['articleName'] as String? ?? '',
                qty: m['qty'] as int? ?? 0,
                startTime: _parseDate(m['startTime'] as String?),
                endTime: _parseDate(m['endTime'] as String?),
                targetTimeSeconds: m['targetTime'] as double?,
                justSalaryTimeSeconds: m['justSalaryTime'] as double?,
                coutPaquet: m['coutPaquet'] as double?,
              ))
          .toList();

      logs.sort((a, b) {
        final aDate = a.startTime ?? a.endTime ?? DateTime(0);
        final bDate = b.startTime ?? b.endTime ?? DateTime(0);
        return aDate.compareTo(bDate);
      });

      setState(() {
        _dayLogs = logs;
        _loadingDayLogs = false;
      });

      // Save to cache
      await _saveDayDetailsToCache(day, logs);
    } catch (e) {
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _loadingDayLogs = false;
      });
    }
  }

  static DateTime? _parseDate(String? value) {
    if (value == null || value.isEmpty) return null;
    return DateTime.tryParse(value)?.toLocal();
  }

  void _goBack() {
    if (_selectedDay != null) {
      setState(() {
        _selectedDay = null;
        _dayLogs = [];
        _loadingDayLogs = false;
      });
      return;
    }
    if (_selectedMonth != null) {
      setState(() => _selectedMonth = null);
      return;
    }
    if (_selectedYear != null) {
      setState(() => _selectedYear = null);
      return;
    }
    Navigator.of(context).pop();
  }

  String get _breadcrumb {
    final parts = <String>[widget.employee.name];
    if (_selectedYear != null) parts.add('$_selectedYear');
    if (_selectedMonth != null) parts.add(_monthName(_selectedMonth!));
    if (_selectedDay != null) parts.add(_dayLabel(_selectedDay!));
    return parts.join('  ›  ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kSurface,
        foregroundColor: _kText,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, size: 18),
          onPressed: _goBack,
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'HISTORIQUE',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                letterSpacing: 2,
                color: _kGold,
              ),
            ),
            Text(
              _breadcrumb,
              style: const TextStyle(fontSize: 11, color: _kDim),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh_rounded, color: _kDim, size: 20),
            onPressed: _selectedDay != null
                ? () => _loadDayDetails(_selectedDay!)
                : _loadAllDays,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return _ErrorView(
        message: _error!,
        onRetry: _selectedDay != null
            ? () => _loadDayDetails(_selectedDay!)
            : _loadAllDays,
      );
    }

    if (_selectedDay != null) {
      return (_loadingDayLogs && _dayLogs.isEmpty)
          ? const _LoadingView('Chargement des détails de la journée…')
          : _buildDayDetails();
    }

    if (_selectedYear != null && _selectedMonth != null) {
      return _buildDayList();
    }

    if (_selectedYear != null) {
      return _buildMonthList();
    }

    return (_loadingDays && _allDays.isEmpty) || _loadingFromCache
        ? const _LoadingView('Chargement de l\'historique…')
        : _buildYearList();
  }

  Widget _buildYearList() {
    if (_years.isEmpty) {
      return _EmptyView(
        'Aucun historique trouvé',
        'Aucune journée de travail enregistrée pour ${widget.employee.name}.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _years.length,
      itemBuilder: (_, i) {
        final year = _years[i];
        final count = _allDays.where((d) => d.year == year).length;
        return _NavCard(
          icon: Icons.date_range_rounded,
          title: '$year',
          subtitle: '$count jour${count > 1 ? 's' : ''} de travail',
          color: _kBlue,
          onTap: () => setState(() => _selectedYear = year),
        );
      },
    );
  }

  Widget _buildMonthList() {
    final months = _monthsForYear(_selectedYear!);
    if (months.isEmpty) {
      return _EmptyView('Aucun mois', 'Aucune donnée pour $_selectedYear.');
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: months.length,
      itemBuilder: (_, i) {
        final month = months[i];
        final count = _daysForYearMonth(_selectedYear!, month).length;
        return _NavCard(
          icon: Icons.calendar_month_rounded,
          title: _monthName(month),
          subtitle: '$count jour${count > 1 ? 's' : ''} de travail',
          color: _kBlue,
          onTap: () => setState(() => _selectedMonth = month),
        );
      },
    );
  }

  Widget _buildDayList() {
    final days = _daysForYearMonth(_selectedYear!, _selectedMonth!);
    if (days.isEmpty) {
      return const _EmptyView('Aucun jour', 'Aucune donnée pour ce mois.');
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: days.length,
      itemBuilder: (_, i) {
        final day = days[i];
        return _NavCard(
          icon: Icons.today_rounded,
          title: _dayLabel(day),
          subtitle: day.displayName.isNotEmpty ? day.displayName : day.dateStr,
          color: _kGreen,
          onTap: () => _loadDayDetails(day),
        );
      },
    );
  }

  Widget _buildDayDetails() {
    if (_dayLogs.isEmpty && !_loadingDayLogs) {
      return _EmptyView(
        'Aucune production',
        'Aucun production log enregistré pour cette journée.',
      );
    }

    final totalQty = _dayLogs.fold<int>(0, (sum, log) => sum + log.qty);
    final totalEarnings =
        _dayLogs.fold<double>(0, (sum, log) => sum + (log.coutPaquet ?? 0));
    final completed = _dayLogs.where((log) => log.endTime != null).length;
    final sewingSets = _dayLogs
        .map((log) => log.sewingSetName)
        .where((name) => name.trim().isNotEmpty)
        .toSet()
        .length;

    return RefreshIndicator(
      color: _kBlue,
      backgroundColor: _kSurface,
      onRefresh: () => _loadDayDetails(_selectedDay!),
      child: Column(
        children: [
          if (_loadingDayLogs && _dayLogs.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: const SizedBox(
                height: 2,
                child: LinearProgressIndicator(
                  backgroundColor: _kBorder,
                  valueColor: AlwaysStoppedAnimation<Color>(_kBlue),
                ),
              ),
            ),
          Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _kCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kBorder),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceAround,
              spacing: 18,
              runSpacing: 12,
              children: [
                _StatChip(
                    Icons.inventory_2_rounded, '$totalQty', 'pièces', _kBlue),
                _StatChip(Icons.check_circle_rounded, '$completed', 'terminés',
                    _kGreen),
                _StatChip(
                    Icons.layers_rounded, '$sewingSets', 'sets', _kOrange),
                if (totalEarnings > 0)
                  _StatChip(
                    Icons.payments_rounded,
                    '${totalEarnings.toStringAsFixed(0)} DA',
                    'gains',
                    _kGold,
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              itemCount: _dayLogs.length,
              itemBuilder: (_, i) => _DayProductionLogCard(log: _dayLogs[i]),
            ),
          ),
        ],
      ),
    );
  }

  static String _monthName(int month) {
    const names = [
      '',
      'Janvier',
      'Février',
      'Mars',
      'Avril',
      'Mai',
      'Juin',
      'Juillet',
      'Août',
      'Septembre',
      'Octobre',
      'Novembre',
      'Décembre',
    ];
    return month >= 1 && month <= 12 ? names[month] : 'Mois $month';
  }

  static String _dayLabel(_EmployeeDayRecord day) {
    if (day.date == null) return day.dateStr;
    const weekdays = ['', 'Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
    return '${weekdays[day.date!.weekday]} ${day.day.toString().padLeft(2, '0')} '
        '${_monthName(day.month).substring(0, 3)}';
  }
}

class _NavCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _NavCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _kText,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(color: _kDim, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: color.withOpacity(0.6)),
          ],
        ),
      ),
    );
  }
}

class _DayProductionLogCard extends StatelessWidget {
  final _DayProductionLogRecord log;

  const _DayProductionLogCard({required this.log});

  @override
  Widget build(BuildContext context) {
    final color = log.perfColor;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      log.paquetName.isNotEmpty ? log.paquetName : 'Paquet',
                      style: const TextStyle(
                        color: _kText,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (log.operationName.isNotEmpty)
                      Text(
                        log.operationName,
                        style: const TextStyle(color: _kDim, fontSize: 11),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${log.qty} pcs',
                    style: const TextStyle(
                      color: _kBlue,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    log.durationLabel,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Chip(log.timeRangeLabel, _kDim),
              if (log.sewingSetName.isNotEmpty)
                _Chip(log.sewingSetName, _kOrange),
              if (log.articleName.isNotEmpty) _Chip(log.articleName, _kGold),
              if (log.targetTimeSeconds != null && log.targetTimeSeconds! > 0)
                _Chip('Cible ${_fmtSecs(log.targetTimeSeconds!.round())}',
                    _kGreen),
              if (log.justSalaryTimeSeconds != null &&
                  log.justSalaryTimeSeconds! > 0)
                _Chip('Seuil ${_fmtSecs(log.justSalaryTimeSeconds!.round())}',
                    _kOrange),
              if (log.coutPaquet != null && log.coutPaquet! > 0)
                _Chip('${log.coutPaquet!.toStringAsFixed(1)} DA', _kGold),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;

  const _StatChip(this.icon, this.value, this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 14,
            fontWeight: FontWeight.w900,
            fontFamily: 'monospace',
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: _kDim, fontSize: 10),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final Color color;

  const _Chip(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  final String message;

  const _LoadingView(this.message);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: _kBlue, strokeWidth: 2),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(color: _kDim, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  final String title;
  final String subtitle;

  const _EmptyView(this.title, this.subtitle);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.inbox_rounded, color: _kDim, size: 48),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                color: _kText,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _kDim, fontSize: 13, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: _kRed, size: 48),
            const SizedBox(height: 12),
            const Text(
              'Erreur de chargement',
              style: TextStyle(
                color: _kText,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _kDim, fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _kBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text(
                'Réessayer',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _fmtTime(DateTime dt) {
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

String _fmtSecs(int totalSeconds) {
  final m = totalSeconds ~/ 60;
  final s = totalSeconds % 60;
  return m > 0 ? '${m}m ${s.toString().padLeft(2, '0')}s' : '${s}s';
}
