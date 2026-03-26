import 'package:flutter/material.dart';
import '../config/airtable_config.dart';
import '../services/airtable_service.dart';
import '../services/cache_service.dart';

// ─── COLOURS (match home_screen HMI palette) ──────────────────────────────────
const _kSurface = Color(0xFF1A1E24);
const _kCard = Color(0xFF21262E);
const _kBorder = Color(0xFF2C323C);
const _kGreen = Color(0xFF27C93F);
const _kRed = Color(0xFFFF453A);
const _kBlue = Color(0xFF3A86FF);
const _kGold = Color(0xFFFFD60A);
const _kText = Color(0xFFF0F2F5);
const _kDim = Color(0xFF8A919E);
const _kBg = Color(0xFF13161B);

/// Full-screen admin page to configure all Airtable connection details,
/// table names, and column names. Values are persisted via [AirtableConfig].
class AdminConfigPage extends StatefulWidget {
  const AdminConfigPage({super.key});

  @override
  State<AdminConfigPage> createState() => _AdminConfigPageState();
}

class _AdminConfigPageState extends State<AdminConfigPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  bool _saving = false;
  bool _saved = false;
  bool _obscureToken = true;
  bool _clearingCache = false;
  String? _cacheStatus;
  bool _syncingSchema = false;
  String? _schemaStatus;
  AirtableBaseSchema? _schema;
  final AirtableService _airtable = AirtableService();
  final Map<String, TextEditingController> _schemaTableControllers = {};
  final Map<String, List<TextEditingController>> _schemaFieldControllers = {};

  // ── controllers ────────────────────────────────────────────────────────────
  // Connection
  late final TextEditingController _cToken;
  late final TextEditingController _cBaseId;

  // Tables
  late final TextEditingController _cTblEmployees;
  late final TextEditingController _cTblOperations;
  late final TextEditingController _cTblPaquets;
  late final TextEditingController _cTblArticles;
  late final TextEditingController _cTblMachines;
  late final TextEditingController _cTblProdLog;
  late final TextEditingController _cTblEmployeeDay;
  late final TextEditingController _cTblDates;
  late final TextEditingController _cTblSewingSet;
  late final TextEditingController _cTblPauses;
  late final TextEditingController _cTblStops;

  // Employee fields
  late final TextEditingController _cFEmpName;
  late final TextEditingController _cFEmpDept;
  late final TextEditingController _cFEmpPassword;
  late final TextEditingController _cFEmpSalaryDay;
  late final TextEditingController _cFEmpBarcode;

  // Machine fields
  late final TextEditingController _cFMachName;
  late final TextEditingController _cFMachDeviceId;

  // Paquet fields
  late final TextEditingController _cFPaqPaquet;
  late final TextEditingController _cFPaqBarcode;
  late final TextEditingController _cFPaqN;
  late final TextEditingController _cFPaqTaille;
  late final TextEditingController _cFPaqFeuilles;
  late final TextEditingController _cFPaqArticle;

  // Operation fields
  late final TextEditingController _cFOpName;
  late final TextEditingController _cFOpOperation;
  late final TextEditingController _cFOpStdTime;
  late final TextEditingController _cFOpPrimTime;
  late final TextEditingController _cFOpPrice;
  late final TextEditingController _cFOpArticlePrice;

  // Article fields
  late final TextEditingController _cFArtName;
  late final TextEditingController _cFArtOperations;

  // Production Log fields
  late final TextEditingController _cFProdStartTime;
  late final TextEditingController _cFProdEndTime;
  late final TextEditingController _cFProdName;
  late final TextEditingController _cFProdPaquet;
  late final TextEditingController _cFProdSewingSet;
  late final TextEditingController _cFProdEmployeeDay;
  late final TextEditingController _cFProdOperation;
  late final TextEditingController _cFProdMachine;
  late final TextEditingController _cFProdQty;
  late final TextEditingController _cFProdTargetTime;
  late final TextEditingController _cFProdJustSalary;
  late final TextEditingController _cFProdTargetCout;
  late final TextEditingController _cFProdStopReason;

  // Employee Day fields
  late final TextEditingController _cFEdEmployee;
  late final TextEditingController _cFEdDate;
  late final TextEditingController _cFEdName;

  // Date fields
  late final TextEditingController _cFDateDate;

  // Sewing Set fields
  late final TextEditingController _cFSsName;
  late final TextEditingController _cFSsStartSet;
  late final TextEditingController _cFSsEndSet;
  late final TextEditingController _cFSsArticle;
  late final TextEditingController _cFSsOperation;
  late final TextEditingController _cFSsEmployeeDay;
  late final TextEditingController _cFSsMachine;
  late final TextEditingController _cFSsDate;

  // Pause fields
  late final TextEditingController _cFPausesProdLog;
  late final TextEditingController _cFPausesStart;
  late final TextEditingController _cFPausesEnd;
  late final TextEditingController _cFPausesReason;

  // Stop fields
  late final TextEditingController _cFStopsProdLog;
  late final TextEditingController _cFStopsStart;
  late final TextEditingController _cFStopsEnd;
  late final TextEditingController _cFStopsReason;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _loadCacheStatus();

    // Populate controllers with current config values
    _cToken = TextEditingController(text: AirtableConfig.token);
    _cBaseId = TextEditingController(text: AirtableConfig.baseId);

    _cTblEmployees = TextEditingController(text: AirtableConfig.employeesTable);
    _cTblOperations =
        TextEditingController(text: AirtableConfig.operationsTable);
    _cTblPaquets = TextEditingController(text: AirtableConfig.paquetsTable);
    _cTblArticles = TextEditingController(text: AirtableConfig.articlesTable);
    _cTblMachines = TextEditingController(text: AirtableConfig.machinesTable);
    _cTblProdLog =
        TextEditingController(text: AirtableConfig.productionLogTable);
    _cTblEmployeeDay =
        TextEditingController(text: AirtableConfig.employeeDayTable);
    _cTblDates = TextEditingController(text: AirtableConfig.datesTable);
    _cTblSewingSet = TextEditingController(text: AirtableConfig.sewingSetTable);
    _cTblPauses = TextEditingController(text: AirtableConfig.pausesTable);
    _cTblStops = TextEditingController(text: AirtableConfig.stopsTable);

    _cFEmpName = TextEditingController(text: AirtableConfig.fldEmpName);
    _cFEmpDept = TextEditingController(text: AirtableConfig.fldEmpDept);
    _cFEmpPassword = TextEditingController(text: AirtableConfig.fldEmpPassword);
    _cFEmpSalaryDay =
        TextEditingController(text: AirtableConfig.fldEmpSalaryDay);
    _cFEmpBarcode = TextEditingController(text: AirtableConfig.fldEmpBarcode);

    _cFMachName = TextEditingController(text: AirtableConfig.fldMachName);
    _cFMachDeviceId =
        TextEditingController(text: AirtableConfig.fldMachDeviceId);

    _cFPaqPaquet = TextEditingController(text: AirtableConfig.fldPaqPaquet);
    _cFPaqBarcode = TextEditingController(text: AirtableConfig.fldPaqBarcode);
    _cFPaqN = TextEditingController(text: AirtableConfig.fldPaqN);
    _cFPaqTaille = TextEditingController(text: AirtableConfig.fldPaqTaille);
    _cFPaqFeuilles = TextEditingController(text: AirtableConfig.fldPaqFeuilles);
    _cFPaqArticle = TextEditingController(text: AirtableConfig.fldPaqArticle);

    _cFOpName = TextEditingController(text: AirtableConfig.fldOpName);
    _cFOpOperation = TextEditingController(text: AirtableConfig.fldOpOperation);
    _cFOpStdTime = TextEditingController(text: AirtableConfig.fldOpStdTime);
    _cFOpPrimTime = TextEditingController(text: AirtableConfig.fldOpPrimTime);
    _cFOpPrice = TextEditingController(text: AirtableConfig.fldOpPrice);
    _cFOpArticlePrice =
        TextEditingController(text: AirtableConfig.fldOpArticlePrice);

    _cFArtName = TextEditingController(text: AirtableConfig.fldArtName);
    _cFArtOperations =
        TextEditingController(text: AirtableConfig.fldArtOperations);

    _cFProdStartTime =
        TextEditingController(text: AirtableConfig.fldProdStartTime);
    _cFProdEndTime = TextEditingController(text: AirtableConfig.fldProdEndTime);
    _cFProdName = TextEditingController(text: AirtableConfig.fldProdName);
    _cFProdPaquet = TextEditingController(text: AirtableConfig.fldProdPaquet);
    _cFProdSewingSet =
        TextEditingController(text: AirtableConfig.fldProdSewingSet);
    _cFProdEmployeeDay =
        TextEditingController(text: AirtableConfig.fldProdEmployeeDay);
    _cFProdOperation =
        TextEditingController(text: AirtableConfig.fldProdOperation);
    _cFProdMachine = TextEditingController(text: AirtableConfig.fldProdMachine);
    _cFProdQty = TextEditingController(text: AirtableConfig.fldProdQty);
    _cFProdTargetTime =
        TextEditingController(text: AirtableConfig.fldProdTargetTime);
    _cFProdJustSalary =
        TextEditingController(text: AirtableConfig.fldProdJustSalary);
    _cFProdTargetCout =
        TextEditingController(text: AirtableConfig.fldProdTargetCout);
    _cFProdStopReason =
        TextEditingController(text: AirtableConfig.fldProdStopReason);

    _cFEdEmployee = TextEditingController(text: AirtableConfig.fldEdEmployee);
    _cFEdDate = TextEditingController(text: AirtableConfig.fldEdDate);
    _cFEdName = TextEditingController(text: AirtableConfig.fldEdName);

    _cFDateDate = TextEditingController(text: AirtableConfig.fldDateDate);

    _cFSsName = TextEditingController(text: AirtableConfig.fldSsName);
    _cFSsStartSet = TextEditingController(text: AirtableConfig.fldSsStartSet);
    _cFSsEndSet = TextEditingController(text: AirtableConfig.fldSsEndSet);
    _cFSsArticle = TextEditingController(text: AirtableConfig.fldSsArticle);
    _cFSsOperation = TextEditingController(text: AirtableConfig.fldSsOperation);
    _cFSsEmployeeDay =
        TextEditingController(text: AirtableConfig.fldSsEmployeeDay);
    _cFSsMachine = TextEditingController(text: AirtableConfig.fldSsMachine);
    _cFSsDate = TextEditingController(text: AirtableConfig.fldSsDate);

    _cFPausesProdLog =
        TextEditingController(text: AirtableConfig.fldPausesProdLog);
    _cFPausesStart = TextEditingController(text: AirtableConfig.fldPausesStart);
    _cFPausesEnd = TextEditingController(text: AirtableConfig.fldPausesEnd);
    _cFPausesReason =
        TextEditingController(text: AirtableConfig.fldPausesReason);
    _cFStopsProdLog =
        TextEditingController(text: AirtableConfig.fldStopsProdLog);
    _cFStopsStart = TextEditingController(text: AirtableConfig.fldStopsStart);
    _cFStopsEnd = TextEditingController(text: AirtableConfig.fldStopsEnd);
    _cFStopsReason = TextEditingController(text: AirtableConfig.fldStopsReason);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncSchema(silent: true);
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    for (final c in _allControllers) {
      c.dispose();
    }
    for (final c in _schemaTableControllers.values) {
      c.dispose();
    }
    for (final controllers in _schemaFieldControllers.values) {
      for (final c in controllers) {
        c.dispose();
      }
    }
    super.dispose();
  }

  List<TextEditingController> get _allControllers => [
        _cToken,
        _cBaseId,
        _cTblEmployees,
        _cTblOperations,
        _cTblPaquets,
        _cTblArticles,
        _cTblMachines,
        _cTblProdLog,
        _cTblEmployeeDay,
        _cTblDates,
        _cTblSewingSet,
        _cTblPauses,
        _cTblStops,
        _cFEmpName,
        _cFEmpDept,
        _cFEmpPassword,
        _cFEmpSalaryDay,
        _cFEmpBarcode,
        _cFMachName,
        _cFMachDeviceId,
        _cFPaqPaquet,
        _cFPaqBarcode,
        _cFPaqN,
        _cFPaqTaille,
        _cFPaqFeuilles,
        _cFPaqArticle,
        _cFOpName,
        _cFOpOperation,
        _cFOpStdTime,
        _cFOpPrimTime,
        _cFOpPrice,
        _cFOpArticlePrice,
        _cFArtName,
        _cFArtOperations,
        _cFProdStartTime,
        _cFProdEndTime,
        _cFProdName,
        _cFProdPaquet,
        _cFProdSewingSet,
        _cFProdEmployeeDay,
        _cFProdOperation,
        _cFProdMachine,
        _cFProdQty,
        _cFProdTargetTime,
        _cFProdJustSalary,
        _cFProdTargetCout,
        _cFProdStopReason,
        _cFEdEmployee,
        _cFEdDate,
        _cFEdName,
        _cFDateDate,
        _cFSsName,
        _cFSsStartSet,
        _cFSsEndSet,
        _cFSsArticle,
        _cFSsOperation,
        _cFSsEmployeeDay,
        _cFSsMachine,
        _cFSsDate,
        _cFPausesProdLog,
        _cFPausesStart,
        _cFPausesEnd,
        _cFPausesReason,
        _cFStopsProdLog,
        _cFStopsStart,
        _cFStopsEnd,
        _cFStopsReason,
      ];

  // ─── CACHE ────────────────────────────────────────────────────────────────
  Future<void> _loadCacheStatus() async {
    final last = await CacheService.instance.lastRefreshed();
    final cache = CacheService.instance;
    if (!mounted) return;
    setState(() {
      if (last == null) {
        _cacheStatus = 'Pas encore chargé';
      } else {
        final diff = DateTime.now().difference(last);
        final h = diff.inHours;
        final m = diff.inMinutes % 60;
        final timeAgo = h > 0 ? 'il y a ${h}h ${m}m' : 'il y a ${m}m';
        _cacheStatus = '${cache.operations.length} opérations · '
            '${cache.articles.length} articles · '
            '${cache.hasPaquets ? "paquets chargés" : "paquets vides"} · '
            '$timeAgo';
      }
    });
  }

  Future<void> _clearCache() async {
    setState(() => _clearingCache = true);
    await CacheService.instance.clearAll();
    await _loadCacheStatus();
    setState(() => _clearingCache = false);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: _kRed,
        content: Text('Cache effacé — sera rechargé au prochain démarrage',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        duration: Duration(seconds: 3),
      ),
    );
  }

  Future<void> _syncSchema({bool silent = false}) async {
    setState(() {
      _syncingSchema = true;
      if (!silent) _schemaStatus = null;
    });

    try {
      final schema = await _airtable.fetchBaseSchema();
      _reconcileControllersWithSchema(schema);
      _rebuildSchemaEditors(schema);
      await _persistConfigFromControllers(clearCache: false);
      if (!mounted) return;
      setState(() {
        _schema = schema;
        _syncingSchema = false;
        _schemaStatus =
            '${schema.tables.length} tables chargées depuis Airtable et appliquées';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _syncingSchema = false;
        _schemaStatus = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  void _reconcileControllersWithSchema(AirtableBaseSchema schema) {
    final tablesByNorm = {
      for (final table in schema.tables) _norm(table.name): table,
    };

    void syncTable(TextEditingController controller) {
      final match = tablesByNorm[_norm(controller.text)];
      if (match != null) controller.text = match.name;
    }

    for (final controller in [
      _cTblEmployees,
      _cTblOperations,
      _cTblPaquets,
      _cTblArticles,
      _cTblMachines,
      _cTblProdLog,
      _cTblEmployeeDay,
      _cTblDates,
      _cTblSewingSet,
      _cTblPauses,
      _cTblStops,
    ]) {
      syncTable(controller);
    }

    void syncFields(
      TextEditingController tableController,
      List<TextEditingController> fieldControllers,
    ) {
      final table = tablesByNorm[_norm(tableController.text)];
      if (table == null) return;
      final fieldsByNorm = {
        for (final field in table.fields) _norm(field.name): field,
      };
      for (final controller in fieldControllers) {
        final match = fieldsByNorm[_norm(controller.text)];
        if (match != null) controller.text = match.name;
      }
    }

    syncFields(_cTblEmployees, [
      _cFEmpName,
      _cFEmpDept,
      _cFEmpPassword,
      _cFEmpSalaryDay,
      _cFEmpBarcode,
    ]);
    syncFields(_cTblMachines, [_cFMachName, _cFMachDeviceId]);
    syncFields(_cTblPaquets, [
      _cFPaqPaquet,
      _cFPaqBarcode,
      _cFPaqN,
      _cFPaqTaille,
      _cFPaqFeuilles,
      _cFPaqArticle,
    ]);
    syncFields(_cTblOperations, [
      _cFOpName,
      _cFOpOperation,
      _cFOpStdTime,
      _cFOpPrimTime,
      _cFOpPrice,
      _cFOpArticlePrice,
    ]);
    syncFields(_cTblArticles, [_cFArtName, _cFArtOperations]);
    syncFields(_cTblProdLog, [
      _cFProdStartTime,
      _cFProdEndTime,
      _cFProdName,
      _cFProdPaquet,
      _cFProdSewingSet,
      _cFProdEmployeeDay,
      _cFProdOperation,
      _cFProdMachine,
      _cFProdQty,
      _cFProdTargetTime,
      _cFProdJustSalary,
      _cFProdTargetCout,
      _cFProdStopReason,
    ]);
    syncFields(_cTblEmployeeDay, [_cFEdEmployee, _cFEdDate, _cFEdName]);
    syncFields(_cTblDates, [_cFDateDate]);
    syncFields(_cTblSewingSet, [
      _cFSsName,
      _cFSsStartSet,
      _cFSsEndSet,
      _cFSsArticle,
      _cFSsOperation,
      _cFSsEmployeeDay,
      _cFSsMachine,
      _cFSsDate,
    ]);
    syncFields(_cTblPauses, [
      _cFPausesProdLog,
      _cFPausesStart,
      _cFPausesEnd,
      _cFPausesReason,
    ]);
    syncFields(_cTblStops, [
      _cFStopsProdLog,
      _cFStopsStart,
      _cFStopsEnd,
      _cFStopsReason,
    ]);
  }

  String _norm(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

  void _rebuildSchemaEditors(AirtableBaseSchema schema) {
    for (final c in _schemaTableControllers.values) {
      c.dispose();
    }
    for (final controllers in _schemaFieldControllers.values) {
      for (final c in controllers) {
        c.dispose();
      }
    }
    _schemaTableControllers.clear();
    _schemaFieldControllers.clear();

    for (final table in schema.tables) {
      _schemaTableControllers[table.id] =
          TextEditingController(text: table.name);
      _schemaFieldControllers[table.id] = table.fields
          .map((field) => TextEditingController(text: field.name))
          .toList(growable: false);
    }
  }

  Widget _tableField({
    required String label,
    required TextEditingController controller,
    String? hint,
  }) {
    return _Field(
      label: label,
      hint: hint,
      controller: controller,
      suffix: _schema == null
          ? null
          : IconButton(
              tooltip: 'Choisir une table',
              icon: const Icon(
                Icons.arrow_drop_down_rounded,
                color: _kBlue,
                size: 20,
              ),
              onPressed: () => _pickControllerValue(
                controller: controller,
                title: label,
                options: _schema!.tables
                    .map((table) => table.name)
                    .toList(growable: false),
              ),
            ),
    );
  }

  Widget _columnField({
    required String label,
    required TextEditingController controller,
    required TextEditingController tableController,
    String? hint,
  }) {
    return _Field(
      label: label,
      hint: hint,
      controller: controller,
      suffix: _schema == null
          ? null
          : IconButton(
              tooltip: 'Choisir une colonne',
              icon: const Icon(
                Icons.arrow_drop_down_rounded,
                color: _kBlue,
                size: 20,
              ),
              onPressed: () => _pickControllerValue(
                controller: controller,
                title: '$label · ${tableController.text.trim()}',
                options: _fieldNamesForTable(tableController.text),
              ),
            ),
    );
  }

  List<String> _fieldNamesForTable(String tableName) {
    final table = _findSchemaTable(tableName);
    if (table == null) return const [];
    return table.fields.map((field) => field.name).toList(growable: false);
  }

  Future<void> _pickControllerValue({
    required TextEditingController controller,
    required String title,
    required List<String> options,
  }) async {
    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: _kRed,
          content: Text(
            'Aucune donnée détectée dans le schéma Airtable pour cette sélection.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      );
      return;
    }

    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _kSurface,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.75,
          ),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _kText,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: options.length,
                  separatorBuilder: (_, __) =>
                      const Divider(color: _kBorder, height: 1),
                  itemBuilder: (context, index) {
                    final option = options[index];
                    final selected = option == controller.text.trim();
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        option,
                        style: TextStyle(
                          color: selected ? _kBlue : _kText,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          fontFamily: 'monospace',
                        ),
                      ),
                      trailing: selected
                          ? const Icon(Icons.check_rounded, color: _kBlue)
                          : null,
                      onTap: () => Navigator.pop(context, option),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (picked == null || !mounted) return;
    setState(() {
      controller.text = picked;
    });
  }

  // ─── SAVE ─────────────────────────────────────────────────────────────────
  Future<void> _save() async {
    setState(() {
      _saving = true;
      _saved = false;
    });

    await _persistConfigFromControllers(clearCache: true);

    setState(() {
      _saving = false;
      _saved = true;
    });

    // Flash the success indicator for 2 s then reset
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _saved = false);
    });
  }

  Future<void> _persistConfigFromControllers({required bool clearCache}) async {
    await AirtableConfig.saveAll({
      AirtableConfig.keyToken: _cToken.text.trim(),
      AirtableConfig.keyBaseId: _cBaseId.text.trim(),
      AirtableConfig.keyTblEmployees: _cTblEmployees.text.trim(),
      AirtableConfig.keyTblOperations: _cTblOperations.text.trim(),
      AirtableConfig.keyTblPaquets: _cTblPaquets.text.trim(),
      AirtableConfig.keyTblArticles: _cTblArticles.text.trim(),
      AirtableConfig.keyTblMachines: _cTblMachines.text.trim(),
      AirtableConfig.keyTblProdLog: _cTblProdLog.text.trim(),
      AirtableConfig.keyTblEmployeeDay: _cTblEmployeeDay.text.trim(),
      AirtableConfig.keyTblDates: _cTblDates.text.trim(),
      AirtableConfig.keyTblSewingSet: _cTblSewingSet.text.trim(),
      AirtableConfig.keyTblPauses: _cTblPauses.text.trim(),
      AirtableConfig.keyTblStops: _cTblStops.text.trim(),
      AirtableConfig.keyFldEmpName: _cFEmpName.text.trim(),
      AirtableConfig.keyFldEmpDept: _cFEmpDept.text.trim(),
      AirtableConfig.keyFldEmpPassword: _cFEmpPassword.text.trim(),
      AirtableConfig.keyFldEmpSalaryDay: _cFEmpSalaryDay.text.trim(),
      AirtableConfig.keyFldEmpBarcode: _cFEmpBarcode.text.trim(),
      AirtableConfig.keyFldMachName: _cFMachName.text.trim(),
      AirtableConfig.keyFldMachDeviceId: _cFMachDeviceId.text.trim(),
      AirtableConfig.keyFldPaqPaquet: _cFPaqPaquet.text.trim(),
      AirtableConfig.keyFldPaqBarcode: _cFPaqBarcode.text.trim(),
      AirtableConfig.keyFldPaqN: _cFPaqN.text.trim(),
      AirtableConfig.keyFldPaqTaille: _cFPaqTaille.text.trim(),
      AirtableConfig.keyFldPaqFeuilles: _cFPaqFeuilles.text.trim(),
      AirtableConfig.keyFldPaqArticle: _cFPaqArticle.text.trim(),
      AirtableConfig.keyFldOpName: _cFOpName.text.trim(),
      AirtableConfig.keyFldOpOperation: _cFOpOperation.text.trim(),
      AirtableConfig.keyFldOpStdTime: _cFOpStdTime.text.trim(),
      AirtableConfig.keyFldOpPrimTime: _cFOpPrimTime.text.trim(),
      AirtableConfig.keyFldOpPrice: _cFOpPrice.text.trim(),
      AirtableConfig.keyFldOpArticlePrice: _cFOpArticlePrice.text.trim(),
      AirtableConfig.keyFldArtName: _cFArtName.text.trim(),
      AirtableConfig.keyFldArtOperations: _cFArtOperations.text.trim(),
      AirtableConfig.keyFldProdStartTime: _cFProdStartTime.text.trim(),
      AirtableConfig.keyFldProdEndTime: _cFProdEndTime.text.trim(),
      AirtableConfig.keyFldProdName: _cFProdName.text.trim(),
      AirtableConfig.keyFldProdPaquet: _cFProdPaquet.text.trim(),
      AirtableConfig.keyFldProdSewingSet: _cFProdSewingSet.text.trim(),
      AirtableConfig.keyFldProdEmployeeDay: _cFProdEmployeeDay.text.trim(),
      AirtableConfig.keyFldProdOperation: _cFProdOperation.text.trim(),
      AirtableConfig.keyFldProdMachine: _cFProdMachine.text.trim(),
      AirtableConfig.keyFldProdQty: _cFProdQty.text.trim(),
      AirtableConfig.keyFldProdTargetTime: _cFProdTargetTime.text.trim(),
      AirtableConfig.keyFldProdJustSalary: _cFProdJustSalary.text.trim(),
      AirtableConfig.keyFldProdTargetCout: _cFProdTargetCout.text.trim(),
      AirtableConfig.keyFldProdStopReason: _cFProdStopReason.text.trim(),
      AirtableConfig.keyFldEdEmployee: _cFEdEmployee.text.trim(),
      AirtableConfig.keyFldEdDate: _cFEdDate.text.trim(),
      AirtableConfig.keyFldEdName: _cFEdName.text.trim(),
      AirtableConfig.keyFldDateDate: _cFDateDate.text.trim(),
      AirtableConfig.keyFldSsName: _cFSsName.text.trim(),
      AirtableConfig.keyFldSsStartSet: _cFSsStartSet.text.trim(),
      AirtableConfig.keyFldSsEndSet: _cFSsEndSet.text.trim(),
      AirtableConfig.keyFldSsArticle: _cFSsArticle.text.trim(),
      AirtableConfig.keyFldSsOperation: _cFSsOperation.text.trim(),
      AirtableConfig.keyFldSsEmployeeDay: _cFSsEmployeeDay.text.trim(),
      AirtableConfig.keyFldSsMachine: _cFSsMachine.text.trim(),
      AirtableConfig.keyFldSsDate: _cFSsDate.text.trim(),
      AirtableConfig.keyFldPausesProdLog: _cFPausesProdLog.text.trim(),
      AirtableConfig.keyFldPausesStart: _cFPausesStart.text.trim(),
      AirtableConfig.keyFldPausesEnd: _cFPausesEnd.text.trim(),
      AirtableConfig.keyFldPausesReason: _cFPausesReason.text.trim(),
      AirtableConfig.keyFldStopsProdLog: _cFStopsProdLog.text.trim(),
      AirtableConfig.keyFldStopsStart: _cFStopsStart.text.trim(),
      AirtableConfig.keyFldStopsEnd: _cFStopsEnd.text.trim(),
      AirtableConfig.keyFldStopsReason: _cFStopsReason.text.trim(),
    });

    if (clearCache) {
      // Config changed → old cache was fetched with old field/table names,
      // so it must be cleared. It will be re-fetched automatically on next use.
      await CacheService.instance.clearAll();
      await _loadCacheStatus();
    }
  }

  // ─── RESET ────────────────────────────────────────────────────────────────
  Future<void> _resetDefaults() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: _kCard,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: _kRed, width: 1)),
        title: const Text('Reset to defaults?',
            style: TextStyle(color: _kText, fontWeight: FontWeight.w700)),
        content: const Text(
          'All configuration values will be restored to their '
          'original factory defaults. This cannot be undone.',
          style: TextStyle(color: _kDim),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel', style: TextStyle(color: _kDim))),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reset',
                  style: TextStyle(color: _kRed, fontWeight: FontWeight.w700))),
        ],
      ),
    );
    if (confirm != true) return;

    await AirtableConfig.resetToDefaults();
    await CacheService.instance.clearAll();
    await _loadCacheStatus();

    // Re-populate controllers from fresh cache
    setState(() {
      _cToken.text = AirtableConfig.token;
      _cBaseId.text = AirtableConfig.baseId;
      _cTblEmployees.text = AirtableConfig.employeesTable;
      _cTblOperations.text = AirtableConfig.operationsTable;
      _cTblPaquets.text = AirtableConfig.paquetsTable;
      _cTblArticles.text = AirtableConfig.articlesTable;
      _cTblMachines.text = AirtableConfig.machinesTable;
      _cTblProdLog.text = AirtableConfig.productionLogTable;
      _cTblEmployeeDay.text = AirtableConfig.employeeDayTable;
      _cTblDates.text = AirtableConfig.datesTable;
      _cTblSewingSet.text = AirtableConfig.sewingSetTable;
      _cTblPauses.text = AirtableConfig.pausesTable;
      _cTblStops.text = AirtableConfig.stopsTable;
      _cFEmpName.text = AirtableConfig.fldEmpName;
      _cFEmpDept.text = AirtableConfig.fldEmpDept;
      _cFEmpPassword.text = AirtableConfig.fldEmpPassword;
      _cFEmpSalaryDay.text = AirtableConfig.fldEmpSalaryDay;
      _cFEmpBarcode.text = AirtableConfig.fldEmpBarcode;
      _cFMachName.text = AirtableConfig.fldMachName;
      _cFMachDeviceId.text = AirtableConfig.fldMachDeviceId;
      _cFPaqPaquet.text = AirtableConfig.fldPaqPaquet;
      _cFPaqBarcode.text = AirtableConfig.fldPaqBarcode;
      _cFPaqN.text = AirtableConfig.fldPaqN;
      _cFPaqTaille.text = AirtableConfig.fldPaqTaille;
      _cFPaqFeuilles.text = AirtableConfig.fldPaqFeuilles;
      _cFPaqArticle.text = AirtableConfig.fldPaqArticle;
      _cFOpName.text = AirtableConfig.fldOpName;
      _cFOpOperation.text = AirtableConfig.fldOpOperation;
      _cFOpStdTime.text = AirtableConfig.fldOpStdTime;
      _cFOpPrimTime.text = AirtableConfig.fldOpPrimTime;
      _cFOpPrice.text = AirtableConfig.fldOpPrice;
      _cFOpArticlePrice.text = AirtableConfig.fldOpArticlePrice;
      _cFArtName.text = AirtableConfig.fldArtName;
      _cFArtOperations.text = AirtableConfig.fldArtOperations;
      _cFProdStartTime.text = AirtableConfig.fldProdStartTime;
      _cFProdEndTime.text = AirtableConfig.fldProdEndTime;
      _cFProdName.text = AirtableConfig.fldProdName;
      _cFProdPaquet.text = AirtableConfig.fldProdPaquet;
      _cFProdSewingSet.text = AirtableConfig.fldProdSewingSet;
      _cFProdEmployeeDay.text = AirtableConfig.fldProdEmployeeDay;
      _cFProdOperation.text = AirtableConfig.fldProdOperation;
      _cFProdMachine.text = AirtableConfig.fldProdMachine;
      _cFProdQty.text = AirtableConfig.fldProdQty;
      _cFProdTargetTime.text = AirtableConfig.fldProdTargetTime;
      _cFProdJustSalary.text = AirtableConfig.fldProdJustSalary;
      _cFProdTargetCout.text = AirtableConfig.fldProdTargetCout;
      _cFProdStopReason.text = AirtableConfig.fldProdStopReason;
      _cFEdEmployee.text = AirtableConfig.fldEdEmployee;
      _cFEdDate.text = AirtableConfig.fldEdDate;
      _cFEdName.text = AirtableConfig.fldEdName;
      _cFDateDate.text = AirtableConfig.fldDateDate;
      _cFSsName.text = AirtableConfig.fldSsName;
      _cFSsStartSet.text = AirtableConfig.fldSsStartSet;
      _cFSsEndSet.text = AirtableConfig.fldSsEndSet;
      _cFSsArticle.text = AirtableConfig.fldSsArticle;
      _cFSsOperation.text = AirtableConfig.fldSsOperation;
      _cFSsEmployeeDay.text = AirtableConfig.fldSsEmployeeDay;
      _cFSsMachine.text = AirtableConfig.fldSsMachine;
      _cFSsDate.text = AirtableConfig.fldSsDate;
      _cFPausesProdLog.text = AirtableConfig.fldPausesProdLog;
      _cFPausesStart.text = AirtableConfig.fldPausesStart;
      _cFPausesEnd.text = AirtableConfig.fldPausesEnd;
      _cFPausesReason.text = AirtableConfig.fldPausesReason;
      _cFStopsProdLog.text = AirtableConfig.fldStopsProdLog;
      _cFStopsStart.text = AirtableConfig.fldStopsStart;
      _cFStopsEnd.text = AirtableConfig.fldStopsEnd;
      _cFStopsReason.text = AirtableConfig.fldStopsReason;
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: _kGold,
        content: Text('Reset to factory defaults',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700)),
        duration: Duration(seconds: 2),
      ),
    );
  }

  // ─── BUILD ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kSurface,
        foregroundColor: _kText,
        elevation: 0,
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _kBlue.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _kBlue.withOpacity(0.4)),
            ),
            child: const Icon(Icons.settings_ethernet_rounded,
                color: _kBlue, size: 18),
          ),
          const SizedBox(width: 10),
          const Text('Airtable Configuration',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5)),
        ]),
        actions: [
          // Reset button
          IconButton(
            tooltip: 'Reset to defaults',
            onPressed: _saving ? null : _resetDefaults,
            icon: const Icon(Icons.restore_rounded, color: _kGold),
          ),
          // Save button
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _saving
                  ? const SizedBox(
                      key: ValueKey('spin'),
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: _kBlue),
                    )
                  : _saved
                      ? const Icon(Icons.check_circle_rounded,
                          key: ValueKey('ok'), color: _kGreen, size: 28)
                      : TextButton.icon(
                          key: const ValueKey('save'),
                          onPressed: _save,
                          icon: const Icon(Icons.save_rounded,
                              color: _kGreen, size: 18),
                          label: const Text('SAVE',
                              style: TextStyle(
                                  color: _kGreen,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1)),
                        ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: _kBlue,
          indicatorWeight: 2.5,
          labelColor: _kBlue,
          unselectedLabelColor: _kDim,
          labelStyle: const TextStyle(
              fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5),
          tabs: const [
            Tab(icon: Icon(Icons.link_rounded, size: 16), text: 'Connection'),
            Tab(
                icon: Icon(Icons.table_chart_rounded, size: 16),
                text: 'Tables'),
            Tab(
                icon: Icon(Icons.view_column_rounded, size: 16),
                text: 'Fields A–M'),
            Tab(
                icon: Icon(Icons.view_column_outlined, size: 16),
                text: 'Fields N–Z'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildConnectionTab(),
          _buildTablesTab(),
          _buildFieldsTabAM(),
          _buildFieldsTabNZ(),
        ],
      ),
    );
  }

  // ─── TAB 1: Connection ────────────────────────────────────────────────────
  Widget _buildConnectionTab() {
    return _ScrollPad(children: [
      _sectionHeader('API Credentials', Icons.vpn_key_rounded, _kBlue),
      _InfoBanner(
        icon: Icons.info_outline_rounded,
        color: _kBlue,
        text: 'Find your Personal Access Token in Airtable → Account → '
            'Developer Hub → Personal access tokens.',
      ),
      const SizedBox(height: 12),
      _Field(
        label: 'Personal Access Token',
        hint: 'patXXXXXX.XXXXXXXX…',
        controller: _cToken,
        obscure: _obscureToken,
        suffix: IconButton(
          icon: Icon(
              _obscureToken
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
              color: _kDim,
              size: 18),
          onPressed: () => setState(() => _obscureToken = !_obscureToken),
        ),
      ),
      const SizedBox(height: 12),
      _sectionHeader('Base', Icons.dns_rounded, _kBlue),
      _InfoBanner(
        icon: Icons.info_outline_rounded,
        color: _kBlue,
        text: 'The Base ID is in the URL when you open your base in Airtable: '
            'airtable.com/appXXXXXXXXXXXXXX/…',
      ),
      const SizedBox(height: 12),
      _Field(
        label: 'Base ID',
        hint: 'appXXXXXXXXXXXXXX',
        controller: _cBaseId,
      ),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: _kBlue.withOpacity(0.14),
            foregroundColor: _kBlue,
            elevation: 0,
            side: BorderSide(color: _kBlue.withOpacity(0.35)),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
          onPressed: _syncingSchema ? null : _syncSchema,
          icon: _syncingSchema
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child:
                      CircularProgressIndicator(strokeWidth: 2, color: _kBlue),
                )
              : const Icon(Icons.sync_rounded, size: 18),
          label: Text(
            _syncingSchema ? 'SYNCHRONISATION…' : 'CHARGER LE SCHÉMA AIRTABLE',
            style: const TextStyle(
                fontWeight: FontWeight.w800, letterSpacing: 0.8),
          ),
        ),
      ),
      if (_schemaStatus != null) ...[
        const SizedBox(height: 10),
        Text(
          _schemaStatus!,
          style: TextStyle(
            color: _schemaStatus!.contains('chargées') ? _kGreen : _kRed,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
      const SizedBox(height: 20),
      _sectionHeader('Cache Local', Icons.storage_rounded, _kGreen),
      // Cache status card
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _kCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.circle, color: _kGreen, size: 8),
              const SizedBox(width: 8),
              const Text('État du cache',
                  style: TextStyle(
                      color: _kText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700)),
              const Spacer(),
              GestureDetector(
                onTap: _loadCacheStatus,
                child:
                    const Icon(Icons.refresh_rounded, color: _kDim, size: 16),
              ),
            ]),
            const SizedBox(height: 6),
            Text(
              _cacheStatus ?? 'Chargement…',
              style: const TextStyle(color: _kDim, fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 14),
            _InfoBanner(
              icon: Icons.info_outline_rounded,
              color: _kGold,
              text: 'Le cache se rafraîchit automatiquement toutes les '
                  '${kCacheTTL.inHours}h. Effacez-le si vous avez '
                  'modifié des données dans Airtable et voulez les '
                  'voir immédiatement.',
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kRed.withOpacity(0.15),
                  foregroundColor: _kRed,
                  elevation: 0,
                  side: BorderSide(color: _kRed.withOpacity(0.4)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: _clearingCache ? null : _clearCache,
                icon: _clearingCache
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: _kRed))
                    : const Icon(Icons.delete_sweep_rounded, size: 18),
                label: Text(
                  _clearingCache ? 'Effacement…' : 'EFFACER LE CACHE',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, letterSpacing: 0.8),
                ),
              ),
            ),
          ],
        ),
      ),
    ]);
  }

  // ─── TAB 2: Tables ────────────────────────────────────────────────────────
  Widget _buildTablesTab() {
    return _ScrollPad(children: [
      _sectionHeader('Table Names', Icons.table_chart_rounded, _kGold),
      _InfoBanner(
        icon: Icons.warning_amber_rounded,
        color: _kGold,
        text: 'Enter the exact table names as they appear in your Airtable '
            'base. Names are case-sensitive.',
      ),
      const SizedBox(height: 12),
      _tableField(
          label: 'Employees', hint: 'Employees', controller: _cTblEmployees),
      _tableField(
          label: 'Operations', hint: 'Operations', controller: _cTblOperations),
      _tableField(label: 'Paquets', hint: 'Paquets', controller: _cTblPaquets),
      _tableField(
          label: 'Articles', hint: 'Articles', controller: _cTblArticles),
      _tableField(
          label: 'Machines', hint: 'Machines', controller: _cTblMachines),
      _tableField(
          label: 'Production Log',
          hint: 'Production Log',
          controller: _cTblProdLog),
      _tableField(
          label: 'Employee Day',
          hint: 'Employee Day',
          controller: _cTblEmployeeDay),
      _tableField(label: 'Dates', hint: 'Dates', controller: _cTblDates),
      _tableField(
          label: 'Sewing Set', hint: 'Sewing Set', controller: _cTblSewingSet),
      _tableField(label: 'Pauses', hint: 'Pauses', controller: _cTblPauses),
      _tableField(label: 'Stops', hint: 'Stops', controller: _cTblStops),
      if (_schema != null) ...[
        _sectionHeader(
            'Toutes Les Tables Airtable', Icons.table_rows_rounded, _kBlue),
        _InfoBanner(
          icon: Icons.info_outline_rounded,
          color: _kBlue,
          text: 'Toutes les tables trouvées dans Airtable apparaissent ici '
              'dans le meme format editable.',
        ),
        const SizedBox(height: 12),
        ..._buildAllSchemaTableEditors(),
      ],
    ]);
  }

  // ─── TAB 3: Fields A–M ────────────────────────────────────────────────────
  Widget _buildFieldsTabAM() {
    return _ScrollPad(children: [
      _sectionHeader('Employees', Icons.badge_rounded, _kGreen),
      _columnField(
          label: 'Name',
          controller: _cFEmpName,
          tableController: _cTblEmployees),
      _columnField(
          label: 'Department',
          controller: _cFEmpDept,
          tableController: _cTblEmployees),
      _columnField(
          label: 'Password',
          controller: _cFEmpPassword,
          tableController: _cTblEmployees),
      _columnField(
          label: 'Salary Day',
          controller: _cFEmpSalaryDay,
          tableController: _cTblEmployees),
      _columnField(
          label: 'Barcode',
          controller: _cFEmpBarcode,
          tableController: _cTblEmployees),
      _sectionHeader('Articles', Icons.inventory_2_rounded, _kGreen),
      _columnField(
          label: 'Name',
          controller: _cFArtName,
          tableController: _cTblArticles),
      _columnField(
          label: 'Operations (linked field)',
          controller: _cFArtOperations,
          tableController: _cTblArticles),
      _sectionHeader('Dates', Icons.calendar_today_rounded, _kGreen),
      _columnField(
          label: 'Date', controller: _cFDateDate, tableController: _cTblDates),
      _sectionHeader('Employee Day', Icons.event_available_rounded, _kGreen),
      _columnField(
          label: 'Employee (linked)',
          controller: _cFEdEmployee,
          tableController: _cTblEmployeeDay),
      _columnField(
          label: 'Date (linked)',
          controller: _cFEdDate,
          tableController: _cTblEmployeeDay),
      _columnField(
          label: 'Name (display)',
          controller: _cFEdName,
          tableController: _cTblEmployeeDay),
      _sectionHeader(
          'Machines', Icons.precision_manufacturing_rounded, _kGreen),
      _columnField(
          label: 'Name',
          controller: _cFMachName,
          tableController: _cTblMachines),
      _columnField(
          label: 'Device ID',
          controller: _cFMachDeviceId,
          tableController: _cTblMachines),
      if (_schema != null) ...[
        _sectionHeader(
            'Tous Les Champs Airtable', Icons.view_column_rounded, _kBlue),
        ..._buildAllSchemaFieldEditors(firstHalf: true),
      ],
    ]);
  }

  // ─── TAB 4: Fields N–Z ────────────────────────────────────────────────────
  Widget _buildFieldsTabNZ() {
    return _ScrollPad(children: [
      _sectionHeader('Operations', Icons.cut_rounded, _kBlue),
      _columnField(
          label: 'Name',
          controller: _cFOpName,
          tableController: _cTblOperations),
      _columnField(
          label: 'Operation',
          controller: _cFOpOperation,
          tableController: _cTblOperations),
      _columnField(
          label: 'Standard Time',
          controller: _cFOpStdTime,
          tableController: _cTblOperations),
      _columnField(
          label: 'Primary Time',
          controller: _cFOpPrimTime,
          tableController: _cTblOperations),
      _columnField(
          label: 'Price Operation',
          controller: _cFOpPrice,
          tableController: _cTblOperations),
      _columnField(
          label: 'Article Price (lookup)',
          controller: _cFOpArticlePrice,
          tableController: _cTblOperations),
      _sectionHeader('Paquets', Icons.inbox_rounded, _kBlue),
      _columnField(
          label: 'Paquet',
          controller: _cFPaqPaquet,
          tableController: _cTblPaquets),
      _columnField(
          label: 'Barcode (Barecode_pa)',
          controller: _cFPaqBarcode,
          tableController: _cTblPaquets),
      _columnField(
          label: 'Paquet N',
          controller: _cFPaqN,
          tableController: _cTblPaquets),
      _columnField(
          label: 'Taille',
          controller: _cFPaqTaille,
          tableController: _cTblPaquets),
      _columnField(
          label: 'Feuilles (qty)',
          controller: _cFPaqFeuilles,
          tableController: _cTblPaquets),
      _columnField(
          label: 'Article (linked)',
          controller: _cFPaqArticle,
          tableController: _cTblPaquets),
      _sectionHeader('Pauses', Icons.pause_circle_rounded, _kBlue),
      _columnField(
          label: 'Production Log (linked)',
          controller: _cFPausesProdLog,
          tableController: _cTblPauses),
      _columnField(
          label: 'Start Pause',
          controller: _cFPausesStart,
          tableController: _cTblPauses),
      _columnField(
          label: 'End Pause',
          controller: _cFPausesEnd,
          tableController: _cTblPauses),
      _columnField(
          label: 'Reason',
          controller: _cFPausesReason,
          tableController: _cTblPauses),
      _sectionHeader('Stops', Icons.stop_circle_rounded, _kBlue),
      _columnField(
          label: 'Production Log (linked)',
          controller: _cFStopsProdLog,
          tableController: _cTblStops),
      _columnField(
          label: 'Start Stop',
          controller: _cFStopsStart,
          tableController: _cTblStops),
      _columnField(
          label: 'End Stop',
          controller: _cFStopsEnd,
          tableController: _cTblStops),
      _columnField(
          label: 'Reason',
          controller: _cFStopsReason,
          tableController: _cTblStops),
      _sectionHeader('Production Log', Icons.receipt_long_rounded, _kBlue),
      _columnField(
          label: 'Start Time',
          controller: _cFProdStartTime,
          tableController: _cTblProdLog),
      _columnField(
          label: 'End Time',
          controller: _cFProdEndTime,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Name',
          controller: _cFProdName,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Paquet (linked)',
          controller: _cFProdPaquet,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Sewing Set (linked)',
          controller: _cFProdSewingSet,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Employee Day (linked)',
          controller: _cFProdEmployeeDay,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Operation (linked)',
          controller: _cFProdOperation,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Machine (linked)',
          controller: _cFProdMachine,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Qty Paquet',
          controller: _cFProdQty,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Target Paquet Time',
          controller: _cFProdTargetTime,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Just Salary Paquet Time',
          controller: _cFProdJustSalary,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Target Time Cout Paquet',
          controller: _cFProdTargetCout,
          tableController: _cTblProdLog),
      _columnField(
          label: 'Stop Reason',
          controller: _cFProdStopReason,
          tableController: _cTblProdLog),
      _sectionHeader('Sewing Set', Icons.layers_rounded, _kBlue),
      _columnField(
          label: 'Name',
          controller: _cFSsName,
          tableController: _cTblSewingSet),
      _columnField(
          label: 'Start Set',
          controller: _cFSsStartSet,
          tableController: _cTblSewingSet),
      _columnField(
          label: 'End Set',
          controller: _cFSsEndSet,
          tableController: _cTblSewingSet),
      _columnField(
          label: 'Article (linked)',
          controller: _cFSsArticle,
          tableController: _cTblSewingSet),
      _columnField(
          label: 'Operation (linked)',
          controller: _cFSsOperation,
          tableController: _cTblSewingSet),
      _columnField(
          label: 'Employee Day (linked)',
          controller: _cFSsEmployeeDay,
          tableController: _cTblSewingSet),
      _columnField(
          label: 'Machine (linked)',
          controller: _cFSsMachine,
          tableController: _cTblSewingSet),
      _columnField(
          label: 'Date (linked)',
          controller: _cFSsDate,
          tableController: _cTblSewingSet),
      if (_schema != null) ...[
        _sectionHeader(
            'Tous Les Champs Airtable', Icons.view_column_rounded, _kBlue),
        ..._buildAllSchemaFieldEditors(firstHalf: false),
      ],
    ]);
  }

  // ─── HELPERS ──────────────────────────────────────────────────────────────
  Widget _sectionHeader(String title, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 8),
        Text(title.toUpperCase(),
            style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2)),
        const SizedBox(width: 10),
        Expanded(child: Divider(color: color.withOpacity(0.25), thickness: 1)),
      ]),
    );
  }

  AirtableTableSchema? _findSchemaTable(String tableName) {
    final schema = _schema;
    if (schema == null) return null;
    final normalized = _norm(tableName);
    for (final table in schema.tables) {
      if (_norm(table.name) == normalized) return table;
    }
    return null;
  }

  List<Widget> _buildAllSchemaTableEditors() {
    final schema = _schema;
    if (schema == null) return const [];
    return schema.tables.map((table) {
      final controller = _schemaTableControllers[table.id];
      if (controller == null) return const SizedBox.shrink();
      return _Field(
        label: 'Table',
        hint: table.name,
        controller: controller,
        suffix: IconButton(
          tooltip: 'Choisir une table',
          icon: const Icon(
            Icons.arrow_drop_down_rounded,
            color: _kBlue,
            size: 20,
          ),
          onPressed: () => _pickControllerValue(
            controller: controller,
            title: 'Table Airtable',
            options: schema.tables.map((candidate) => candidate.name).toList(),
          ),
        ),
      );
    }).toList(growable: false);
  }

  List<Widget> _buildAllSchemaFieldEditors({required bool firstHalf}) {
    final schema = _schema;
    if (schema == null) return const [];
    final midpoint = (schema.tables.length / 2).ceil();
    final tables =
        firstHalf ? schema.tables.take(midpoint) : schema.tables.skip(midpoint);

    return tables.expand((table) {
      final tableController = _schemaTableControllers[table.id];
      final fieldControllers = _schemaFieldControllers[table.id] ?? const [];
      final widgets = <Widget>[
        _sectionHeader(
          tableController?.text.trim().isNotEmpty == true
              ? tableController!.text.trim()
              : table.name,
          Icons.table_chart_rounded,
          _kGreen,
        ),
      ];
      for (var i = 0; i < fieldControllers.length; i++) {
        widgets.add(
          _Field(
            label: 'Champ ${i + 1}',
            hint: table.fields[i].name,
            controller: fieldControllers[i],
            suffix: IconButton(
              tooltip: 'Choisir une colonne',
              icon: const Icon(
                Icons.arrow_drop_down_rounded,
                color: _kBlue,
                size: 20,
              ),
              onPressed: () => _pickControllerValue(
                controller: fieldControllers[i],
                title: 'Champ · ${tableController?.text.trim() ?? table.name}',
                options:
                    table.fields.map((candidate) => candidate.name).toList(),
              ),
            ),
          ),
        );
      }
      return widgets;
    }).toList(growable: false);
  }
}

// ─── SCROLL WRAPPER ────────────────────────────────────────────────────────────
class _ScrollPad extends StatelessWidget {
  final List<Widget> children;
  const _ScrollPad({required this.children});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}

// ─── FIELD WIDGET ──────────────────────────────────────────────────────────────
class _Field extends StatelessWidget {
  final String label;
  final String? hint;
  final TextEditingController controller;
  final bool obscure;
  final Widget? suffix;

  const _Field({
    required this.label,
    this.hint,
    required this.controller,
    this.obscure = false,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: const TextStyle(
                color: _kDim,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4)),
        const SizedBox(height: 4),
        TextFormField(
          controller: controller,
          obscureText: obscure,
          style: const TextStyle(
              color: _kText, fontSize: 13, fontFamily: 'monospace'),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: _kDim.withOpacity(0.45), fontSize: 13),
            filled: true,
            fillColor: _kCard,
            suffixIcon: suffix,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBorder)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: _kBlue, width: 1.5)),
          ),
        ),
      ]),
    );
  }
}

// ─── INFO BANNER ───────────────────────────────────────────────────────────────
class _InfoBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _InfoBanner(
      {required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 15),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  color: color.withOpacity(0.9), fontSize: 12, height: 1.4)),
        ),
      ]),
    );
  }
}
