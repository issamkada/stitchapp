import 'package:shared_preferences/shared_preferences.dart';

/// All Airtable configuration values are stored in SharedPreferences.
/// Call [AirtableConfig.load()] once at startup (in main.dart) before
/// using any other value. After that every getter is synchronous.
class AirtableConfig {
  AirtableConfig._();

  // ─── SharedPreferences keys ──────────────────────────────────────────────
  static const _kToken = 'at_token';
  static const _kBaseId = 'at_base_id';

  // Table names
  static const _kTblEmployees = 'at_tbl_employees';
  static const _kTblOperations = 'at_tbl_operations';
  static const _kTblPaquets = 'at_tbl_paquets';
  static const _kTblArticles = 'at_tbl_articles';
  static const _kTblMachines = 'at_tbl_machines';
  static const _kTblProdLog = 'at_tbl_prod_log';
  static const _kTblEmployeeDay = 'at_tbl_employee_day';
  static const _kTblDates = 'at_tbl_dates';
  static const _kTblSewingSet = 'at_tbl_sewing_set';
  static const _kTblPauses = 'at_tbl_pauses';
  static const _kTblStops = 'at_tbl_stops';

  // ── Employee fields ──
  static const _kFldEmpName = 'at_fld_emp_name';
  static const _kFldEmpDept = 'at_fld_emp_dept';
  static const _kFldEmpPassword = 'at_fld_emp_password';
  static const _kFldEmpSalaryDay = 'at_fld_emp_salary_day';
  static const _kFldEmpBarcode = 'at_fld_emp_barcode';

  // ── Machine fields ──
  static const _kFldMachName = 'at_fld_mach_name';
  static const _kFldMachDeviceId = 'at_fld_mach_device_id';

  // ── Paquet fields ──
  static const _kFldPaqPaquet = 'at_fld_paq_paquet';
  static const _kFldPaqBarcode = 'at_fld_paq_barcode';
  static const _kFldPaqN = 'at_fld_paq_n';
  static const _kFldPaqTaille = 'at_fld_paq_taille';
  static const _kFldPaqFeuilles = 'at_fld_paq_feuilles';
  static const _kFldPaqArticle = 'at_fld_paq_article';

  // ── Operation fields ──
  static const _kFldOpName = 'at_fld_op_name';
  static const _kFldOpOperation = 'at_fld_op_operation';
  static const _kFldOpStdTime = 'at_fld_op_std_time';
  static const _kFldOpPrimTime = 'at_fld_op_prim_time';
  static const _kFldOpPrice = 'at_fld_op_price';
  static const _kFldOpArticlePrice = 'at_fld_op_article_price';

  // ── Article fields ──
  static const _kFldArtName = 'at_fld_art_name';
  static const _kFldArtOperations = 'at_fld_art_operations';

  // ── Production Log fields ──
  static const _kFldProdStartTime = 'at_fld_prod_start_time';
  static const _kFldProdEndTime = 'at_fld_prod_end_time';
  static const _kFldProdName = 'at_fld_prod_name';
  static const _kFldProdPaquet = 'at_fld_prod_paquet';
  static const _kFldProdSewingSet = 'at_fld_prod_sewing_set';
  static const _kFldProdEmployeeDay = 'at_fld_prod_employee_day';
  static const _kFldProdOperation = 'at_fld_prod_operation';
  static const _kFldProdMachine = 'at_fld_prod_machine';
  static const _kFldProdQty = 'at_fld_prod_qty';
  static const _kFldProdTargetTime = 'at_fld_prod_target_time';
  static const _kFldProdJustSalary = 'at_fld_prod_just_salary';
  static const _kFldProdTargetCout = 'at_fld_prod_target_cout';
  static const _kFldProdStopReason = 'at_fld_prod_stop_reason';
  static const _kFldProdType = 'at_fld_prod_type';

  // ── Employee Day fields ──
  static const _kFldEdEmployee = 'at_fld_ed_employee';
  static const _kFldEdDate = 'at_fld_ed_date';
  static const _kFldEdName = 'at_fld_ed_name';

  // ── Date fields ──
  static const _kFldDateDate = 'at_fld_date_date';

  // ── Sewing Set fields ──
  static const _kFldSsName = 'at_fld_ss_name';
  static const _kFldSsStartSet = 'at_fld_ss_start_set';
  static const _kFldSsEndSet = 'at_fld_ss_end_set';
  static const _kFldSsArticle = 'at_fld_ss_article';
  static const _kFldSsOperation = 'at_fld_ss_operation';
  static const _kFldSsEmployeeDay = 'at_fld_ss_employee_day';
  static const _kFldSsMachine = 'at_fld_ss_machine';
  static const _kFldSsDate = 'at_fld_ss_date';

  // ── Pause fields ──
  static const _kFldPausesProdLog = 'at_fld_pauses_prod_log';
  static const _kFldPausesStart = 'at_fld_pauses_start';
  static const _kFldPausesEnd = 'at_fld_pauses_end';
  static const _kFldPausesReason = 'at_fld_pauses_reason';

  // ── Stop fields ──
  static const _kFldStopsProdLog = 'at_fld_stops_prod_log';
  static const _kFldStopsStart = 'at_fld_stops_start';
  static const _kFldStopsEnd = 'at_fld_stops_end';
  static const _kFldStopsReason = 'at_fld_stops_reason';

  // ─── Defaults (your original hardcoded values) ───────────────────────────
  static const _defaults = <String, String>{
    _kToken:
        'patV8iYKOEsUkDNTh.3e853424a078d2fa131b4fbbacb7a610a7e3d6194be235830aa23d90b89c32a7',
    _kBaseId: 'app1E36pLOgUMkevr',

    _kTblEmployees: 'Employees',
    _kTblOperations: 'Operations',
    _kTblPaquets: 'Paquets',
    _kTblArticles: 'Articles',
    _kTblMachines: 'Machines',
    _kTblProdLog: 'Production Log',
    _kTblEmployeeDay: 'Employee Day',
    _kTblDates: 'Dates',
    _kTblSewingSet: 'Sewing Set',
    _kTblPauses: 'Pauses',
    _kTblStops: 'Stops',

    // Employee
    _kFldEmpName: 'Name',
    _kFldEmpDept: 'Département',
    _kFldEmpPassword: 'Password',
    _kFldEmpSalaryDay: 'Salary Day',
    _kFldEmpBarcode: 'Barecod',

    // Machine
    _kFldMachName: 'Name',
    _kFldMachDeviceId: 'Device ID',

    // Paquet
    _kFldPaqPaquet: 'Paquet',
    _kFldPaqBarcode: 'Barecode_pa',
    _kFldPaqN: 'Paquet N',
    _kFldPaqTaille: 'Taille',
    _kFldPaqFeuilles: 'Feuilles (from Rouleaux Lignes)',
    _kFldPaqArticle: 'Article',

    // Operation
    _kFldOpName: 'Name',
    _kFldOpOperation: 'Operation',
    _kFldOpStdTime: 'Standard Time',
    _kFldOpPrimTime: 'Primary Time',
    _kFldOpPrice: 'Price Operation',
    _kFldOpArticlePrice: 'Article Price (from Articles)',

    // Article
    _kFldArtName: 'Name',
    _kFldArtOperations: 'Operations',

    // Production Log
    _kFldProdStartTime: 'Start Time',
    _kFldProdEndTime: 'End Time',
    _kFldProdName: 'Name',
    _kFldProdPaquet: 'Paquet',
    _kFldProdSewingSet: 'Sewing Set',
    _kFldProdEmployeeDay: 'Employee Day',
    _kFldProdOperation: 'Operation',
    _kFldProdMachine: 'Machine',
    _kFldProdQty: 'Qty Paquet',
    _kFldProdTargetTime: 'Target Paquet Time',
    _kFldProdJustSalary: 'Just Salary Paquet Time',
    _kFldProdTargetCout: 'Target Time Cout Paquet',
    _kFldProdStopReason: 'Stop Reason',
    _kFldProdType: 'Type',

    // Employee Day
    _kFldEdEmployee: 'Employee',
    _kFldEdDate: 'Date',
    _kFldEdName: 'Name',

    // Date
    _kFldDateDate: 'Date',

    // Sewing Set
    _kFldSsName: 'Name',
    _kFldSsStartSet: 'Start Set',
    _kFldSsEndSet: 'End Set',
    _kFldSsArticle: 'Article',
    _kFldSsOperation: 'Operation',
    _kFldSsEmployeeDay: 'Employee Day',
    _kFldSsMachine: 'Machine',
    _kFldSsDate: 'Date',

    // Pauses
    _kFldPausesProdLog: 'Production Log',
    _kFldPausesStart: 'Start Pause',
    _kFldPausesEnd: 'End Pause',
    _kFldPausesReason: 'Reason',

    // Stops
    _kFldStopsProdLog: 'Production Log',
    _kFldStopsStart: 'Start Stop',
    _kFldStopsEnd: 'End Stop',
    _kFldStopsReason: 'Reason',
  };

  // ─── In-memory cache (populated by load()) ───────────────────────────────
  static final Map<String, String> _cache = {};
  static bool _loaded = false;

  /// Call once at app startup. Fills [_cache] from SharedPreferences,
  /// falling back to [_defaults] for any key not yet saved.
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in _defaults.keys) {
      _cache[key] = prefs.getString(key) ?? _defaults[key]!;
    }
    _loaded = true;
  }

  /// Persists a single key–value pair to SharedPreferences and updates cache.
  static Future<void> set(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
    _cache[key] = value;
  }

  /// Persists an entire map at once (used by the admin page Save button).
  static Future<void> saveAll(Map<String, String> values) async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in values.entries) {
      await prefs.setString(entry.key, entry.value);
      _cache[entry.key] = entry.value;
    }
  }

  /// Resets all values to factory defaults.
  static Future<void> resetToDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in _defaults.entries) {
      await prefs.setString(entry.key, entry.value);
      _cache[entry.key] = entry.value;
    }
  }

  static String _get(String key) {
    assert(_loaded, 'AirtableConfig.load() must be called before use');
    return _cache[key] ?? _defaults[key]!;
  }

  // ─── Public getters ───────────────────────────────────────────────────────

  // Connection
  static String get token => _get(_kToken);
  static String get baseId => _get(_kBaseId);

  // Table names
  static String get employeesTable => _get(_kTblEmployees);
  static String get operationsTable => _get(_kTblOperations);
  static String get paquetsTable => _get(_kTblPaquets);
  static String get articlesTable => _get(_kTblArticles);
  static String get machinesTable => _get(_kTblMachines);
  static String get productionLogTable => _get(_kTblProdLog);
  static String get employeeDayTable => _get(_kTblEmployeeDay);
  static String get datesTable => _get(_kTblDates);
  static String get sewingSetTable => _get(_kTblSewingSet);
  static String get pausesTable => _get(_kTblPauses);
  static String get stopsTable => _get(_kTblStops);

  // ── Employee columns ──
  static String get fldEmpName => _get(_kFldEmpName);
  static String get fldEmpDept => _get(_kFldEmpDept);
  static String get fldEmpPassword => _get(_kFldEmpPassword);
  static String get fldEmpSalaryDay => _get(_kFldEmpSalaryDay);
  static String get fldEmpBarcode => _get(_kFldEmpBarcode);

  // ── Machine columns ──
  static String get fldMachName => _get(_kFldMachName);
  static String get fldMachDeviceId => _get(_kFldMachDeviceId);

  // ── Paquet columns ──
  static String get fldPaqPaquet => _get(_kFldPaqPaquet);
  static String get fldPaqBarcode => _get(_kFldPaqBarcode);
  static String get fldPaqN => _get(_kFldPaqN);
  static String get fldPaqTaille => _get(_kFldPaqTaille);
  static String get fldPaqFeuilles => _get(_kFldPaqFeuilles);
  static String get fldPaqArticle => _get(_kFldPaqArticle);

  // ── Operation columns ──
  static String get fldOpName => _get(_kFldOpName);
  static String get fldOpOperation => _get(_kFldOpOperation);
  static String get fldOpStdTime => _get(_kFldOpStdTime);
  static String get fldOpPrimTime => _get(_kFldOpPrimTime);
  static String get fldOpPrice => _get(_kFldOpPrice);
  static String get fldOpArticlePrice => _get(_kFldOpArticlePrice);

  // ── Article columns ──
  static String get fldArtName => _get(_kFldArtName);
  static String get fldArtOperations => _get(_kFldArtOperations);

  // ── Production Log columns ──
  static String get fldProdStartTime => _get(_kFldProdStartTime);
  static String get fldProdEndTime => _get(_kFldProdEndTime);
  static String get fldProdName => _get(_kFldProdName);
  static String get fldProdPaquet => _get(_kFldProdPaquet);
  static String get fldProdSewingSet => _get(_kFldProdSewingSet);
  static String get fldProdEmployeeDay => _get(_kFldProdEmployeeDay);
  static String get fldProdOperation => _get(_kFldProdOperation);
  static String get fldProdMachine => _get(_kFldProdMachine);
  static String get fldProdQty => _get(_kFldProdQty);
  static String get fldProdTargetTime => _get(_kFldProdTargetTime);
  static String get fldProdJustSalary => _get(_kFldProdJustSalary);
  static String get fldProdTargetCout => _get(_kFldProdTargetCout);
  static String get fldProdStopReason => _get(_kFldProdStopReason);
  static String get fldProdType => _get(_kFldProdType);

  // ── Employee Day columns ──
  static String get fldEdEmployee => _get(_kFldEdEmployee);
  static String get fldEdDate => _get(_kFldEdDate);
  static String get fldEdName => _get(_kFldEdName);

  // ── Date columns ──
  static String get fldDateDate => _get(_kFldDateDate);

  // ── Sewing Set columns ──
  static String get fldSsName => _get(_kFldSsName);
  static String get fldSsStartSet => _get(_kFldSsStartSet);
  static String get fldSsEndSet => _get(_kFldSsEndSet);
  static String get fldSsArticle => _get(_kFldSsArticle);
  static String get fldSsOperation => _get(_kFldSsOperation);
  static String get fldSsEmployeeDay => _get(_kFldSsEmployeeDay);
  static String get fldSsMachine => _get(_kFldSsMachine);
  static String get fldSsDate => _get(_kFldSsDate);

  // ── Pause columns ──
  static String get fldPausesProdLog => _get(_kFldPausesProdLog);
  static String get fldPausesStart => _get(_kFldPausesStart);
  static String get fldPausesEnd => _get(_kFldPausesEnd);
  static String get fldPausesReason => _get(_kFldPausesReason);

  // ── Stop columns ──
  static String get fldStopsProdLog => _get(_kFldStopsProdLog);
  static String get fldStopsStart => _get(_kFldStopsStart);
  static String get fldStopsEnd => _get(_kFldStopsEnd);
  static String get fldStopsReason => _get(_kFldStopsReason);

  // ─── Helpers (unchanged API used by the rest of the app) ─────────────────
  static String tableUrl(String tableName) =>
      'https://api.airtable.com/v0/$baseId/${Uri.encodeComponent(tableName)}';

  static Map<String, String> get headers => {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  // ─── Expose keys for the admin page ──────────────────────────────────────
  static String get keyToken => _kToken;
  static String get keyBaseId => _kBaseId;
  static String get keyTblEmployees => _kTblEmployees;
  static String get keyTblOperations => _kTblOperations;
  static String get keyTblPaquets => _kTblPaquets;
  static String get keyTblArticles => _kTblArticles;
  static String get keyTblMachines => _kTblMachines;
  static String get keyTblProdLog => _kTblProdLog;
  static String get keyTblEmployeeDay => _kTblEmployeeDay;
  static String get keyTblDates => _kTblDates;
  static String get keyTblSewingSet => _kTblSewingSet;
  static String get keyTblPauses => _kTblPauses;
  static String get keyTblStops => _kTblStops;
  static String get keyFldEmpName => _kFldEmpName;
  static String get keyFldEmpDept => _kFldEmpDept;
  static String get keyFldEmpPassword => _kFldEmpPassword;
  static String get keyFldEmpSalaryDay => _kFldEmpSalaryDay;
  static String get keyFldEmpBarcode => _kFldEmpBarcode;
  static String get keyFldMachName => _kFldMachName;
  static String get keyFldMachDeviceId => _kFldMachDeviceId;
  static String get keyFldPaqPaquet => _kFldPaqPaquet;
  static String get keyFldPaqBarcode => _kFldPaqBarcode;
  static String get keyFldPaqN => _kFldPaqN;
  static String get keyFldPaqTaille => _kFldPaqTaille;
  static String get keyFldPaqFeuilles => _kFldPaqFeuilles;
  static String get keyFldPaqArticle => _kFldPaqArticle;
  static String get keyFldOpName => _kFldOpName;
  static String get keyFldOpOperation => _kFldOpOperation;
  static String get keyFldOpStdTime => _kFldOpStdTime;
  static String get keyFldOpPrimTime => _kFldOpPrimTime;
  static String get keyFldOpPrice => _kFldOpPrice;
  static String get keyFldOpArticlePrice => _kFldOpArticlePrice;
  static String get keyFldArtName => _kFldArtName;
  static String get keyFldArtOperations => _kFldArtOperations;
  static String get keyFldProdStartTime => _kFldProdStartTime;
  static String get keyFldProdEndTime => _kFldProdEndTime;
  static String get keyFldProdName => _kFldProdName;
  static String get keyFldProdPaquet => _kFldProdPaquet;
  static String get keyFldProdSewingSet => _kFldProdSewingSet;
  static String get keyFldProdEmployeeDay => _kFldProdEmployeeDay;
  static String get keyFldProdOperation => _kFldProdOperation;
  static String get keyFldProdMachine => _kFldProdMachine;
  static String get keyFldProdQty => _kFldProdQty;
  static String get keyFldProdTargetTime => _kFldProdTargetTime;
  static String get keyFldProdJustSalary => _kFldProdJustSalary;
  static String get keyFldProdTargetCout => _kFldProdTargetCout;
  static String get keyFldProdStopReason => _kFldProdStopReason;
  static String get keyFldProdType => _kFldProdType;
  static String get keyFldEdEmployee => _kFldEdEmployee;
  static String get keyFldEdDate => _kFldEdDate;
  static String get keyFldEdName => _kFldEdName;
  static String get keyFldDateDate => _kFldDateDate;
  static String get keyFldSsName => _kFldSsName;
  static String get keyFldSsStartSet => _kFldSsStartSet;
  static String get keyFldSsEndSet => _kFldSsEndSet;
  static String get keyFldSsArticle => _kFldSsArticle;
  static String get keyFldSsOperation => _kFldSsOperation;
  static String get keyFldSsEmployeeDay => _kFldSsEmployeeDay;
  static String get keyFldSsMachine => _kFldSsMachine;
  static String get keyFldSsDate => _kFldSsDate;
  static String get keyFldPausesProdLog => _kFldPausesProdLog;
  static String get keyFldPausesStart => _kFldPausesStart;
  static String get keyFldPausesEnd => _kFldPausesEnd;
  static String get keyFldPausesReason => _kFldPausesReason;
  static String get keyFldStopsProdLog => _kFldStopsProdLog;
  static String get keyFldStopsStart => _kFldStopsStart;
  static String get keyFldStopsEnd => _kFldStopsEnd;
  static String get keyFldStopsReason => _kFldStopsReason;

  static Map<String, String> get allDefaults => Map.unmodifiable(_defaults);
  static Map<String, String> get currentValues => Map.unmodifiable(_cache);
}
