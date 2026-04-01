import 'package:flutter/material.dart';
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
}

class _DayProductionLogRecord {
  final String recordId;
  final String paquetName;
  final String operationName;
  final String sewingSetName;
  final String articleName;
  final String type;
  final String stopReason;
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
    required this.type,
    required this.stopReason,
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

  int get durationSeconds => duration?.inSeconds ?? 0;

  String get normalizedType {
    final raw = type.trim();
    return raw.isEmpty ? 'Production' : raw;
  }

  bool get isProduction => normalizedType.toLowerCase() == 'production';
  bool get isPause => normalizedType.toLowerCase() == 'pause';
  bool get isRepos => normalizedType.toLowerCase() == 'repos';
  bool get isStop => normalizedType.toLowerCase() == 'stop';

  String get durationLabel {
    final d = duration;
    if (d == null) return '—';
    return _fmtHms(d.inSeconds);
  }

  String get timeRangeLabel {
    if (startTime == null && endTime == null) return 'Heure indisponible';
    final start = startTime != null ? _fmtTime(startTime!) : '--:--';
    final end = endTime != null ? _fmtTime(endTime!) : '--:--';
    return '$start → $end';
  }

  Color get perfColor {
    if (isStop) return _kRed;
    if (isPause || isRepos) return _kOrange;
    final d = duration;
    final target = targetTimeSeconds;
    final limit = justSalaryTimeSeconds;
    if (d == null || target == null || target <= 0) return _kDim;
    final actual = d.inSeconds.toDouble();
    if (actual <= target) return _kGreen;
    if (limit != null && limit > 0 && actual <= limit) return _kOrange;
    return _kRed;
  }

  IconData get typeIcon {
    if (isStop) return Icons.stop_circle_rounded;
    if (isPause) return Icons.pause_circle_rounded;
    if (isRepos) return Icons.free_breakfast_rounded;
    return Icons.bolt_rounded;
  }

  String get titleLabel {
    if (isStop || isPause || isRepos) return normalizedType;
    return paquetName.isNotEmpty ? paquetName : 'Production';
  }

  String? get secondaryLabel {
    if (isStop && stopReason.trim().isNotEmpty) return stopReason.trim();
    if (isPause || isRepos) {
      return operationName.isNotEmpty ? operationName : null;
    }
    return operationName.isNotEmpty ? operationName : null;
  }
}

class _DaySummary {
  final int productionSeconds;
  final int pauseSeconds;
  final int stopSeconds;
  final int reposSeconds;
  final int pieces;
  final int completedLogs;
  final int sewingSetCount;
  final double gains;
  final DateTime? firstStart;
  final DateTime? lastEnd;

  const _DaySummary({
    required this.productionSeconds,
    required this.pauseSeconds,
    required this.stopSeconds,
    required this.reposSeconds,
    required this.pieces,
    required this.completedLogs,
    required this.sewingSetCount,
    required this.gains,
    required this.firstStart,
    required this.lastEnd,
  });

  factory _DaySummary.fromLogs(List<_DayProductionLogRecord> logs) {
    var productionSeconds = 0;
    var pauseSeconds = 0;
    var stopSeconds = 0;
    var reposSeconds = 0;
    var pieces = 0;
    var completedLogs = 0;
    var gains = 0.0;
    DateTime? firstStart;
    DateTime? lastEnd;
    final sewingSets = <String>{};

    for (final log in logs) {
      final seconds = log.durationSeconds;
      if (log.isStop) {
        stopSeconds += seconds;
      } else if (log.isRepos) {
        reposSeconds += seconds;
      } else if (log.isPause) {
        pauseSeconds += seconds;
      } else {
        productionSeconds += seconds;
      }

      pieces += log.qty;
      gains += log.coutPaquet ?? 0;
      if (log.endTime != null) completedLogs += 1;
      if (log.sewingSetName.trim().isNotEmpty) {
        sewingSets.add(log.sewingSetName.trim());
      }

      if (log.startTime != null &&
          (firstStart == null || log.startTime!.isBefore(firstStart))) {
        firstStart = log.startTime;
      }
      if (log.endTime != null &&
          (lastEnd == null || log.endTime!.isAfter(lastEnd))) {
        lastEnd = log.endTime;
      }
    }

    return _DaySummary(
      productionSeconds: productionSeconds,
      pauseSeconds: pauseSeconds,
      stopSeconds: stopSeconds,
      reposSeconds: reposSeconds,
      pieces: pieces,
      completedLogs: completedLogs,
      sewingSetCount: sewingSets.length,
      gains: gains,
      firstStart: firstStart,
      lastEnd: lastEnd,
    );
  }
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
    _loadAllDays();
  }

  Future<void> _loadAllDays() async {
    setState(() {
      _loadingDays = true;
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
    } catch (e) {
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _loadingDays = false;
      });
    }
  }

  Future<void> _loadDayDetails(_EmployeeDayRecord day) async {
    setState(() {
      _selectedDay = day;
      _dayLogs = [];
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
                type: m['type'] as String? ?? '',
                stopReason: m['stopReason'] as String? ?? '',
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
      return _loadingDayLogs
          ? const _LoadingView('Chargement des détails de la journée…')
          : _buildDayDetails();
    }

    if (_selectedYear != null && _selectedMonth != null) {
      return _buildDayList();
    }

    if (_selectedYear != null) {
      return _buildMonthList();
    }

    return _loadingDays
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
    if (_dayLogs.isEmpty) {
      return _EmptyView(
        'Aucune production',
        'Aucun production log enregistré pour cette journée.',
      );
    }

    final summary = _DaySummary.fromLogs(_dayLogs);

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_kCard, _kSurface],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _kBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.16),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.insights_rounded, color: _kGold, size: 20),
                    SizedBox(width: 10),
                    Text(
                      'Récapitulatif de la journée',
                      style: TextStyle(
                        color: _kText,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _selectedDay?.displayName.isNotEmpty == true
                      ? _selectedDay!.displayName
                      : _selectedDay?.dateStr ?? '',
                  style: const TextStyle(color: _kDim, fontSize: 12),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _SummaryTile(
                      icon: Icons.bolt_rounded,
                      title: 'Production',
                      value: _fmtHms(summary.productionSeconds),
                      subtitle: '${summary.pieces} pcs',
                      color: _kGreen,
                    ),
                    _SummaryTile(
                      icon: Icons.pause_circle_rounded,
                      title: 'Pauses',
                      value: _fmtHms(summary.pauseSeconds),
                      subtitle: 'Total pauses',
                      color: _kOrange,
                    ),
                    _SummaryTile(
                      icon: Icons.stop_circle_rounded,
                      title: 'Stops',
                      value: _fmtHms(summary.stopSeconds),
                      subtitle: 'Total arrêts',
                      color: _kRed,
                    ),
                    _SummaryTile(
                      icon: Icons.free_breakfast_rounded,
                      title: 'Repos',
                      value: _fmtHms(summary.reposSeconds),
                      subtitle: 'Total repos',
                      color: _kBlue,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _InfoPill(
                      icon: Icons.layers_rounded,
                      label: '${summary.sewingSetCount} sewing sets',
                      color: _kGold,
                    ),
                    _InfoPill(
                      icon: Icons.check_circle_rounded,
                      label: '${summary.completedLogs} activités terminées',
                      color: _kGreen,
                    ),
                    if (summary.gains > 0)
                      _InfoPill(
                        icon: Icons.payments_rounded,
                        label: '${summary.gains.toStringAsFixed(1)} DA',
                        color: _kGold,
                      ),
                    if (summary.firstStart != null || summary.lastEnd != null)
                      _InfoPill(
                        icon: Icons.schedule_rounded,
                        label:
                            '${summary.firstStart != null ? _fmtTime(summary.firstStart!) : '--:--'} → ${summary.lastEnd != null ? _fmtTime(summary.lastEnd!) : '--:--'}',
                        color: _kBlue,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 18, 16, 10),
            child: Row(
              children: [
                Icon(Icons.timeline_rounded, color: _kText, size: 18),
                SizedBox(width: 8),
                Text(
                  'Activités détaillées',
                  style: TextStyle(
                    color: _kText,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverList.builder(
          itemCount: _dayLogs.length,
          itemBuilder: (_, i) => Padding(
            padding: EdgeInsets.fromLTRB(16, i == 0 ? 0 : 0, 16, 10),
            child: _DayProductionLogCard(log: _dayLogs[i]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withOpacity(0.12), _kCard],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(log.typeIcon, color: color, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Text(
                          log.titleLabel,
                          style: const TextStyle(
                            color: _kText,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            log.normalizedType.toUpperCase(),
                            style: TextStyle(
                              color: color,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (log.secondaryLabel != null)
                      Text(
                        log.secondaryLabel!,
                        style: const TextStyle(color: _kDim, fontSize: 11),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (log.qty > 0)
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
                      fontSize: 13,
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
              if (log.isStop && log.stopReason.trim().isNotEmpty)
                _Chip(log.stopReason.trim(), _kRed),
              if (log.targetTimeSeconds != null && log.targetTimeSeconds! > 0)
                _Chip('Cible ${_fmtHms(log.targetTimeSeconds!.round())}',
                    _kGreen),
              if (log.justSalaryTimeSeconds != null &&
                  log.justSalaryTimeSeconds! > 0)
                _Chip('Seuil ${_fmtHms(log.justSalaryTimeSeconds!.round())}',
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

class _SummaryTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final Color color;

  const _SummaryTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 188,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              color: _kText,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(color: _kDim, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _InfoPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 15),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: _kText,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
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

String _fmtHms(int totalSeconds) {
  final safe = totalSeconds < 0 ? 0 : totalSeconds;
  final h = safe ~/ 3600;
  final m = (safe % 3600) ~/ 60;
  final s = safe % 60;
  return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}
