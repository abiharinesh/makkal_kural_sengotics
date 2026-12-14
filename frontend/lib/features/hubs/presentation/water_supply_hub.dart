import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:makkal_kural/features/auth/bloc/auth_bloc.dart';
import 'package:makkal_kural/features/modules/admin/data/super_admin_repository.dart';
import 'package:makkal_kural/features/modules/water_supply/data/water_repository.dart';

class WaterSupplyHub extends StatefulWidget {
  final int initialIndex;

  const WaterSupplyHub({super.key, this.initialIndex = 0});

  @override
  State<WaterSupplyHub> createState() => _WaterSupplyHubState();
}

class _WaterSupplyHubState extends State<WaterSupplyHub> {
  // Exact Stitch Teal & Slate Design Tokens
  static const _canvas = Color(0xFFF8FAFC);
  static const _surface = Color(0xFFFFFFFF);
  static const _surfaceMuted = Color(0xFFF1F5F9);
  static const _border = Color(0xFFE2E8F0);
  static const _textPrimary = Color(0xFF0F172A);
  static const _textSecondary = Color(0xFF475569);
  static const _textMuted = Color(0xFF64748B);

  static const _teal = Color(0xFF0F766E);
  static const _tealSoft = Color(0xFFCCFBF1);
  static const _mintSoft = Color(0xFFD1FAE5);
  static const _indigo = Color(0xFF4F46E5);
  static const _indigoSoft = Color(0xFFE0E7FF);
  static const _red = Color(0xFFDC2626);
  static const _redSoft = Color(0xFFFEE2E2);
  static const _redBorder = Color(0xFFFECACA);

  final WaterRepository _repo = WaterRepository();
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _flowRateCtrl = TextEditingController();
  final TextEditingController _pressureCtrl = TextEditingController();
  final TextEditingController _reviewCommentCtrl = TextEditingController();

  late int _activeTab; // 0: All Modules, 1: Pipeline Grid, 2: Tanks, 3: Flow Logs, 4: Infra Approvals
  bool _loading = true;
  bool _submittingFlow = false;
  String? _error;
  String _searchQuery = '';
  int _orgUnitId = 20;
  String _orgName = 'Coimbatore Municipal Corporation';

  List<Map<String, dynamic>> _pipelines = [];
  List<Map<String, dynamic>> _tanks = [];
  List<Map<String, dynamic>> _valves = [];
  List<Map<String, dynamic>> _flowLogs = [];
  List<Map<String, dynamic>> _capturedAssets = [];

  int? _selectedAssetIdForLog;
  bool _logIsPipeline = true;
  int? _selectedCaptureId;
  final Map<int, bool> _localPumpOverrides = {};
  String _pipelineFilter = 'All'; // All, DI, CI, HDPE, Leak Alert
  String _tankFilter = 'All'; // All, OHT, Sump/Borewell, Low < 25%
  String _flowFilter = 'All'; // All, Breach, Normal
  String _approvalFilter = 'All'; // All, pending, approved, rejected

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialIndex.clamp(0, 4);
    _loadData();
  }

  @override
  void didUpdateWidget(covariant WaterSupplyHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialIndex != oldWidget.initialIndex) {
      setState(() => _activeTab = widget.initialIndex.clamp(0, 4));
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _flowRateCtrl.dispose();
    _pressureCtrl.dispose();
    _reviewCommentCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final user = context.read<AuthBloc>().currentUser;
      int? orgId = user?.orgUnitId;
      String orgName = user?.orgUnitName ?? 'Coimbatore Municipal Corporation';

      if (orgId == null) {
        try {
          final orgs = await SuperAdminRepository().listPanchayats();
          if (orgs.isNotEmpty) {
            orgId = orgs.first.id;
            orgName = orgs.first.name.isNotEmpty ? orgs.first.name : orgName;
          }
        } catch (_) {}
      }
      orgId ??= 20;

      final results = await Future.wait([
        _repo.getPipelines(orgId, forceRefresh: forceRefresh),
        _repo.getTanks(orgId, forceRefresh: forceRefresh),
        _repo.getValves(orgId, forceRefresh: forceRefresh),
        _repo.getFlowLogs(orgId, forceRefresh: forceRefresh),
        _repo.getCapturedAssets(),
      ]);

      if (!mounted) return;
      final pipelines = results[0];
      final tanks = results[1];
      final captures = results[4];

      setState(() {
        _orgUnitId = orgId!;
        _orgName = orgName;
        _pipelines = pipelines;
        _tanks = tanks;
        _valves = results[2];
        _flowLogs = results[3];
        _capturedAssets = captures;
        if (_selectedAssetIdForLog == null) {
          if (pipelines.isNotEmpty) {
            _selectedAssetIdForLog = pipelines.first['id'] as int?;
            _logIsPipeline = true;
          } else if (tanks.isNotEmpty) {
            _selectedAssetIdForLog = tanks.first['id'] as int?;
            _logIsPipeline = false;
          }
        }
        if (_selectedCaptureId == null && captures.isNotEmpty) {
          _selectedCaptureId = captures.first['id'] as int?;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load water supply data: $e';
        _loading = false;
      });
    }
  }

  Future<void> _toggleValve(Map<String, dynamic> valve) async {
    final id = valve['id'] as int?;
    if (id == null) return;
    final current = (valve['status']?.toString() ?? 'open').toLowerCase();
    final next = current == 'open' ? 'closed' : 'open';
    try {
      await _repo.toggleValve(id, next);
      await _loadData(forceRefresh: true);
    } catch (e) {
      _showSnack('Failed to toggle valve: $e', isError: true);
    }
  }

  Future<void> _simulateLeak(int pipelineId) async {
    try {
      await _repo.simulateLeak(pipelineId);
      _showSnack('Leak alert triggered & High-urgency Complaint auto-created.');
      await _loadData(forceRefresh: true);
    } catch (e) {
      _showSnack('Failed to simulate leak: $e', isError: true);
    }
  }

  Future<void> _submitFlowReading() async {
    final flowRate = double.tryParse(_flowRateCtrl.text.trim());
    final pressure = double.tryParse(_pressureCtrl.text.trim());
    if (flowRate == null || pressure == null || _selectedAssetIdForLog == null) {
      _showSnack('Select an asset and enter valid Flow Rate & Pressure.', isError: true);
      return;
    }

    setState(() => _submittingFlow = true);
    try {
      await _repo.createFlowLog({
        if (_logIsPipeline) 'pipeline_id': _selectedAssetIdForLog,
        if (!_logIsPipeline) 'tank_id': _selectedAssetIdForLog,
        'flow_rate_lps': flowRate,
        'pressure_bar': pressure,
      });
      _flowRateCtrl.clear();
      _pressureCtrl.clear();
      _showSnack(
        pressure < 1.5
            ? 'Pressure < 1.5 bar logged — leak_alert & High-urgency Complaint created!'
            : 'Flow reading logged successfully.',
      );
      await _loadData(forceRefresh: true);
    } catch (e) {
      _showSnack('Failed to submit flow log: $e', isError: true);
    } finally {
      if (mounted) setState(() => _submittingFlow = false);
    }
  }

  Future<void> _approveCapture(Map<String, dynamic> asset) async {
    final id = asset['id'] as int?;
    if (id == null) return;
    try {
      await _repo.approveCapturedAsset(
        id,
        _reviewCommentCtrl.text.trim().isEmpty
            ? 'Verified & published by Commissioner'
            : _reviewCommentCtrl.text.trim(),
      );
      _reviewCommentCtrl.clear();
      _showSnack(
        asset['type'] == 'main_pipeline'
            ? 'Approved & published live WaterPipeline to GIS Grid!'
            : 'Infrastructure capture approved.',
      );
      await _loadData(forceRefresh: true);
    } catch (e) {
      _showSnack('Approval failed: $e', isError: true);
    }
  }

  Future<void> _rejectCapture(Map<String, dynamic> asset) async {
    final id = asset['id'] as int?;
    if (id == null) return;
    try {
      await _repo.rejectCapturedAsset(
        id,
        _reviewCommentCtrl.text.trim().isEmpty
            ? 'Incomplete field specs'
            : _reviewCommentCtrl.text.trim(),
      );
      _reviewCommentCtrl.clear();
      _showSnack('Infrastructure capture rejected.');
      await _loadData(forceRefresh: true);
    } catch (e) {
      _showSnack('Reject failed: $e', isError: true);
    }
  }

  Future<void> _deletePipeline(Map<String, dynamic> p) async {
    final id = p['id'] as int?;
    if (id == null) return;
    final name = p['name']?.toString() ?? 'Pipeline #$id';
    try {
      await _repo.deletePipeline(id);
      _showSnack('Removed pipeline "$name".');
      await _loadData(forceRefresh: true);
    } catch (e) {
      _showSnack('Failed to delete pipeline: $e', isError: true);
    }
  }

  void _openFlowLogModal() {
    final flowCtrl = TextEditingController();
    final pressCtrl = TextEditingController();
    int? assetId = _selectedAssetIdForLog;
    bool isPipe = _logIsPipeline;
    if (assetId == null) {
      if (_pipelines.isNotEmpty && _pipelines.first['id'] is int) {
        assetId = _pipelines.first['id'] as int;
        isPipe = true;
      } else if (_tanks.isNotEmpty && _tanks.first['id'] is int) {
        assetId = _tanks.first['id'] as int;
        isPipe = false;
      }
    }
    final options = <(bool isPipe, int id, String label)>[
      for (final p in _pipelines)
        if (p['id'] is int)
          (true, p['id'] as int, p['name']?.toString() ?? 'Pipeline #${p['id']}'),
      for (final t in _tanks)
        if (t['id'] is int)
          (false, t['id'] as int, t['name']?.toString() ?? 'Tank #${t['id']}'),
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Log Flow & Pressure Reading'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (options.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: assetId != null
                        ? '${isPipe ? 'p' : 't'}_$assetId'
                        : null,
                    isExpanded: true,
                    decoration: _inputDeco('Asset / Pipeline'),
                    items: options
                        .map((o) => DropdownMenuItem<String>(
                              value: '${o.$1 ? 'p' : 't'}_${o.$2}',
                              child: Text(o.$3, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (val) {
                      if (val == null) return;
                      final parts = val.split('_');
                      setDlg(() {
                        isPipe = parts[0] == 'p';
                        assetId = int.tryParse(parts[1]);
                      });
                    },
                  ),
                const SizedBox(height: 12),
                TextField(
                  controller: flowCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _inputDeco('Flow Rate (L/s) * e.g. 6.5'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: pressCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _inputDeco('Pressure (bar) * e.g. 2.6'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final flow = double.tryParse(flowCtrl.text.trim());
                final press = double.tryParse(pressCtrl.text.trim());
                if (flow == null || press == null || assetId == null) {
                  _showSnack(
                    'Enter valid Flow Rate and Pressure values.',
                    isError: true,
                  );
                  return;
                }
                Navigator.of(ctx).pop();
                try {
                  await _repo.createFlowLog({
                    if (isPipe) 'pipeline_id': assetId,
                    if (!isPipe) 'tank_id': assetId,
                    'flow_rate_lps': flow,
                    'pressure_bar': press,
                  });
                  _showSnack(
                    press < 1.5
                        ? 'Pressure < 1.5 bar logged — leak_alert & High-urgency Complaint created!'
                        : 'Flow reading logged successfully.',
                  );
                  await _loadData(forceRefresh: true);
                } catch (e) {
                  _showSnack('Failed to submit reading: $e', isError: true);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
              ),
              child: const Text('Submit Reading'),
            ),
          ],
        ),
      ),
    );
  }

  void _openSubmitCaptureModal({String defaultType = 'overhead_tank'}) {
    final nameCtrl = TextEditingController();
    final matCtrl = TextEditingController(text: 'HDPE');
    final diaCtrl = TextEditingController(text: '200');
    String selectedType = defaultType;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(
            defaultType == 'overhead_tank'
                ? 'Submit Tank / Borewell Field Capture'
                : 'Submit Infrastructure Field Capture',
          ),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedType,
                  decoration: _inputDeco('Asset Type'),
                  items: const [
                    DropdownMenuItem(
                      value: 'overhead_tank',
                      child: Text('Overhead Tank (OHT)'),
                    ),
                    DropdownMenuItem(
                      value: 'borewell',
                      child: Text('Borewell Pump'),
                    ),
                    DropdownMenuItem(
                      value: 'valve',
                      child: Text('Sluice / Gate Valve'),
                    ),
                    DropdownMenuItem(
                      value: 'main_pipeline',
                      child: Text('Main Pipeline Extension'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedType = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: _inputDeco('Location / Asset Description *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: matCtrl,
                  decoration: _inputDeco('Material (DI / CI / HDPE / RCC)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: diaCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _inputDeco('Diameter / Capacity Spec'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final comment = nameCtrl.text.trim();
                if (comment.isEmpty) return;
                Navigator.of(ctx).pop();
                try {
                  await _repo.submitCapturedAsset({
                    'type': selectedType,
                    'org_unit_id': _orgUnitId,
                    'latitude': 11.0168,
                    'longitude': 76.9558,
                    'material': matCtrl.text.trim(),
                    'diameter_mm': double.tryParse(diaCtrl.text.trim()) ?? 200,
                    'comment': comment,
                  });
                  _showSnack('Submitted field capture for Commissioner review.');
                  await _loadData(forceRefresh: true);
                } catch (e) {
                  _showSnack('Submission failed: $e', isError: true);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
              ),
              child: const Text('Submit Capture'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddAssetModal() {
    final nameCtrl = TextEditingController();
    final matCtrl = TextEditingController(text: 'HDPE');
    final diaCtrl = TextEditingController(text: '200');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Water Pipeline Asset'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Pipeline / Feeder Name *',
                  hintText: 'e.g., R.S. Puram Lawley Road Feeder',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: matCtrl,
                decoration: const InputDecoration(labelText: 'Material (DI / CI / HDPE)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: diaCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Diameter (mm)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              Navigator.of(ctx).pop();
              try {
                await _repo.createPipeline({
                  'name': name,
                  'org_unit_id': _orgUnitId,
                  'material': matCtrl.text.trim(),
                  'diameter_mm': double.tryParse(diaCtrl.text.trim()) ?? 200.0,
                  'path_geojson': {
                    'type': 'LineString',
                    'coordinates': [
                      [76.9514, 11.0089],
                      [76.9585, 11.0132],
                    ],
                  },
                });
                _showSnack('Added pipeline "$name"');
                await _loadData(forceRefresh: true);
              } catch (e) {
                _showSnack('Failed to create pipeline: $e', isError: true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _teal,
              foregroundColor: Colors.white,
            ),
            child: const Text('Add Pipeline'),
          ),
        ],
      ),
    );
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? _red : _teal,
      ),
    );
  }

  List<Map<String, dynamic>> get _filteredPipelines {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _pipelines;
    return _pipelines
        .where((p) => p.values.join(' ').toLowerCase().contains(q))
        .toList();
  }

  List<Map<String, dynamic>> get _filteredTanks {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _tanks;
    return _tanks
        .where((t) => t.values.join(' ').toLowerCase().contains(q))
        .toList();
  }

  List<Map<String, dynamic>> get _filteredFlowLogs {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _flowLogs;
    return _flowLogs
        .where((l) => l.values.join(' ').toLowerCase().contains(q))
        .toList();
  }

  List<Map<String, dynamic>> get _filteredCaptures {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _capturedAssets;
    return _capturedAssets
        .where((c) => c.values.join(' ').toLowerCase().contains(q))
        .toList();
  }

  String _assetNameForLog(Map<String, dynamic> log) {
    final pipeId = log['pipeline_id'] as int?;
    final tankId = log['tank_id'] as int?;
    if (pipeId != null) {
      for (final p in _pipelines) {
        if (p['id'] == pipeId) return p['name']?.toString() ?? 'Pipeline #$pipeId';
      }
      return 'Pipeline #$pipeId';
    }
    if (tankId != null) {
      for (final t in _tanks) {
        if (t['id'] == tankId) return t['name']?.toString() ?? 'Tank #$tankId';
      }
      return 'Tank #$tankId';
    }
    return 'Distribution Node';
  }

  @override
  Widget build(BuildContext context) {
    final pendingCaptures =
        _capturedAssets.where((a) => a['status'] == 'pending').length;

    return Container(
      color: _canvas,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(pendingCaptures),
            const SizedBox(height: 14),
            _buildSubNavTabs(pendingCaptures),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _redSoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _redBorder),
                ),
                child: Text(_error!, style: const TextStyle(color: _red, fontSize: 13)),
              ),
            ],
            const SizedBox(height: 16),
            if (_loading && _pipelines.isEmpty && _tanks.isEmpty)
              const SizedBox(
                height: 280,
                child: Center(child: CircularProgressIndicator(color: _teal)),
              )
            else if (_activeTab == 0)
              _buildAllModulesView(pendingCaptures)
            else if (_activeTab == 1)
              _buildPipelineGridTab()
            else if (_activeTab == 2)
              _buildTanksBorewellsTab()
            else if (_activeTab == 3)
              _buildFlowLogsTab()
            else
              _buildInfraApprovalsTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(int pendingCaptures) {
    final subtitleTitle = switch (_activeTab) {
      0 => 'Water Supply Management — Unified Console',
      1 => 'Pipeline Grid & Gate Valve Network',
      2 => 'Overhead Tanks & Borewells Monitor',
      3 => 'Chronological Flow & Pressure Telemetry',
      _ => 'Infrastructure Approvals & GIS Review',
    };
    final primaryBtnLabel = switch (_activeTab) {
      1 => 'Add Pipeline Line',
      2 => 'Add Tank / Borewell',
      3 => 'Log Flow Reading',
      4 => 'Submit Field Capture',
      _ => 'Add Water Asset',
    };

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$_orgName  >  Public Works  >  Water Supply',
              style: const TextStyle(fontSize: 12.5, color: _textMuted),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _tealSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 7, color: _teal),
                  SizedBox(width: 6),
                  Text(
                    '6:00–9:30 AM & 4:30–7:00 PM Schedule',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _teal,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitleTitle,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
                letterSpacing: -0.4,
              ),
            ),
          ],
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            SizedBox(
              width: 245,
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _searchQuery = v),
                style: const TextStyle(fontSize: 13, color: _textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search pipeline, OHT tank, valve, or ward...',
                  hintStyle: const TextStyle(fontSize: 12.5, color: _textMuted),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 17,
                    color: _textMuted,
                  ),
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: _border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: _border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: _teal),
                  ),
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => _loadData(forceRefresh: true),
              icon: _loading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _teal,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Refresh'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _textPrimary,
                backgroundColor: _surface,
                side: const BorderSide(color: _border),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () {
                if (_activeTab == 3) {
                  _openFlowLogModal();
                } else if (_activeTab == 2) {
                  _openSubmitCaptureModal(defaultType: 'overhead_tank');
                } else if (_activeTab == 4) {
                  _openSubmitCaptureModal(defaultType: 'valve');
                } else {
                  _openAddAssetModal();
                }
              },
              icon: const Icon(Icons.add_rounded, size: 17),
              label: Text(
                primaryBtnLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSubNavTabs(int pendingCaptures) {
    final tabs = [
      (0, 'Unified Console', '/water'),
      (1, 'Pipeline Grid', '/water/pipeline-grid'),
      (2, 'Tanks & Borewells', '/water/tanks'),
      (3, 'Flow Logs', '/water/flow-logs'),
      (4, 'Infra Approvals ($pendingCaptures)', '/water/approvals'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: tabs.map((t) {
        final active = _activeTab == t.$1;
        return InkWell(
          onTap: () {
            setState(() => _activeTab = t.$1);
            context.go(t.$3);
          },
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: active ? _teal : _surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: active ? _teal : _border),
            ),
            child: Text(
              t.$2,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : _textSecondary,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 0: ALL MODULES (UNIFIED CONSOLE)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildAllModulesView(int pendingCaptures) {
    final tanks = _filteredTanks;
    final pipes = _filteredPipelines;
    final valves = _valves;
    final logs = _filteredFlowLogs;
    final captures = _filteredCaptures;

    final avgFill = tanks.isEmpty
        ? 0
        : (tanks.fold<double>(
                  0,
                  (s, t) =>
                      s + ((t['current_level_pct'] as num?)?.toDouble() ?? 0),
                ) /
                tanks.length)
            .round();
    final leakCount = pipes.where((p) => p['status'] == 'leak_alert').length;
    final openValves = valves.where((v) => v['status'] == 'open').length;
    final closedValves = valves.length - openValves;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow([
          _kpiCard(
            label: 'OVERHEAD TANKS & BOREWELLS',
            value: '${tanks.length}',
            trailing: _pill('Avg $avgFill% fill level', _tealSoft, _teal),
          ),
          _kpiCard(
            label: 'ACTIVE PIPELINES',
            value: '${pipes.length}',
            trailing: _pill(
              '$leakCount leak alert${leakCount == 1 ? '' : 's'}',
              leakCount > 0 ? _redSoft : _mintSoft,
              leakCount > 0 ? _red : _teal,
            ),
          ),
          _kpiCard(
            label: 'GATE VALVES',
            value: '${valves.length}',
            trailing: Text(
              '$openValves Open • $closedValves Closed',
              style: const TextStyle(fontSize: 12, color: _textMuted),
            ),
          ),
          _kpiCard(
            label: "TODAY'S WATER SUPPLY",
            value: '2.4 ML',
            trailing: _pill('Morning shift active', _mintSoft, _teal),
          ),
        ]),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 980;
            final mapCard = _buildGisMapCard(pipes, tanks, valves);
            final tableCard = _buildPipelinesAndValvesCard(pipes, valves);
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 56, child: mapCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 44, child: tableCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                mapCard,
                const SizedBox(height: 16),
                tableCard,
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        _buildTanksMonitorStrip(tanks.take(3).toList()),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 980;
            final flowCard = _buildCompactFlowCard(logs);
            final approvalsCard = _buildCompactApprovalsCard(captures);
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 58, child: flowCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 42, child: approvalsCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                flowCard,
                const SizedBox(height: 16),
                approvalsCard,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _filterBar({
    required List<String> options,
    required String active,
    required ValueChanged<String> onSelect,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((opt) {
        final isSel = active == opt;
        return InkWell(
          onTap: () => onSelect(opt),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isSel ? _tealSoft : _surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: isSel ? _teal : _border),
            ),
            child: Text(
              opt,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSel ? _teal : _textSecondary,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 1: PIPELINE GRID & GATE VALVES
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildPipelineGridTab() {
    final allPipes = _filteredPipelines;
    final pipes = allPipes.where((p) {
      if (_pipelineFilter == 'All') return true;
      if (_pipelineFilter == 'Leak Alert') return p['status'] == 'leak_alert';
      return (p['material']?.toString().toUpperCase() ?? '') == _pipelineFilter;
    }).toList();
    final valves = _valves;
    final leakCount = allPipes.where((p) => p['status'] == 'leak_alert').length;
    final openValves = valves.where((v) => v['status'] == 'open').length;

    final matCounts = <String, int>{};
    for (final p in allPipes) {
      final m = (p['material']?.toString() ?? 'HDPE').toUpperCase();
      matCounts[m] = (matCounts[m] ?? 0) + 1;
    }

    final gateValvesCard = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Gate & Sluice Valve Control Matrix',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              _pill('$openValves/${valves.length} Open', _tealSoft, _teal),
            ],
          ),
          const SizedBox(height: 12),
          if (valves.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No valves registered for this municipality.',
                style: TextStyle(fontSize: 13, color: _textMuted),
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: valves.map((v) {
                final isOpen = (v['status']?.toString() ?? 'open') == 'open';
                final numStr = v['valve_number']?.toString() ?? 'V-${v['id']}';
                final vType = v['type']?.toString() ?? 'Gate Valve';
                return Container(
                  width: 210,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _canvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isOpen ? _tealSoft : _redBorder,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              numStr,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: _textPrimary,
                              ),
                            ),
                            Text(
                              vType,
                              style: const TextStyle(
                                fontSize: 11,
                                color: _textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            _pill(
                              isOpen ? 'OPEN' : 'CLOSED',
                              isOpen ? _mintSoft : _redSoft,
                              isOpen ? _teal : _red,
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: isOpen,
                        activeTrackColor: _teal,
                        onChanged: (_) => _toggleValve(v),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );

    final materialBreakdownCard = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Network Material & Diameter Summary',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (matCounts.isEmpty)
            const Text(
              'No pipeline materials recorded.',
              style: TextStyle(fontSize: 13, color: _textMuted),
            )
          else
            ...matCounts.entries.map((e) {
              final ratio = allPipes.isEmpty ? 0.0 : e.value / allPipes.length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          e.key,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _textPrimary,
                          ),
                        ),
                        Text(
                          '${e.value} line${e.value == 1 ? '' : 's'} (${(ratio * 100).round()}%)',
                          style: const TextStyle(
                            fontSize: 12,
                            color: _textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 7,
                        backgroundColor: _surfaceMuted,
                        valueColor: const AlwaysStoppedAnimation(_teal),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow([
          _kpiCard(
            label: 'TOTAL PIPELINES',
            value: '${allPipes.length}',
            trailing: _pill('${allPipes.length - leakCount} Active', _mintSoft, _teal),
          ),
          _kpiCard(
            label: 'LEAK ALERTS',
            value: '$leakCount',
            valueColor: leakCount > 0 ? _red : _textPrimary,
            trailing: _pill('Auto-Complaint Triggered', _redSoft, _red),
          ),
          _kpiCard(
            label: 'GATE VALVES',
            value: '${valves.length}',
            trailing: Text('$openValves Open', style: const TextStyle(fontSize: 12, color: _textMuted)),
          ),
          _kpiCard(
            label: 'NETWORK COVERAGE',
            value: '${(allPipes.length * 2.8).toStringAsFixed(1)} km',
            trailing: const Text('DI / CI / HDPE', style: TextStyle(fontSize: 12, color: _textMuted)),
          ),
        ]),
        const SizedBox(height: 14),
        _filterBar(
          options: const ['All', 'DI', 'CI', 'HDPE', 'Leak Alert'],
          active: _pipelineFilter,
          onSelect: (v) => setState(() => _pipelineFilter = v),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 980;
            final leftCol = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildGisMapCard(pipes, _tanks, valves),
                const SizedBox(height: 16),
                gateValvesCard,
              ],
            );
            final rightCol = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPipelinesAndValvesCard(
                  pipes,
                  valves,
                  allowDelete: true,
                ),
                const SizedBox(height: 16),
                materialBreakdownCard,
              ],
            );
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 55, child: leftCol),
                  const SizedBox(width: 16),
                  Expanded(flex: 45, child: rightCol),
                ],
              );
            }
            return Column(
              children: [leftCol, const SizedBox(height: 16), rightCol],
            );
          },
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 2: TANKS & BOREWELLS (EXACT STITCH 4674779177db4985b9fe979bc5c73573)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildTanksBorewellsTab() {
    final allTanks = _filteredTanks;
    final tanks = allTanks.where((t) {
      if (_tankFilter == 'All') return true;
      final tp = (t['type']?.toString() ?? '').toLowerCase();
      final pct = (t['current_level_pct'] as num?)?.toDouble() ?? 100;
      if (_tankFilter == 'Low < 25%') return pct < 25;
      if (_tankFilter == 'Overhead Tanks') return tp.contains('overhead');
      if (_tankFilter == 'Sumps & Borewells') return !tp.contains('overhead');
      return true;
    }).toList();
    final avgFill = allTanks.isEmpty
        ? 0
        : (allTanks.fold<double>(
                  0,
                  (s, t) =>
                      s + ((t['current_level_pct'] as num?)?.toDouble() ?? 0),
                ) /
                allTanks.length)
            .round();
    final activePumps = allTanks.where((t) {
      final id = t['id'] as int? ?? 0;
      return _localPumpOverrides[id] ??
          ((t['pump_status']?.toString() ?? 'off').toLowerCase() == 'on');
    }).length;
    final criticalTanks = allTanks
        .where((t) => ((t['current_level_pct'] as num?)?.toDouble() ?? 100) < 25)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow([
          _kpiCard(
            label: 'TOTAL STORAGE ASSETS',
            value: '${allTanks.length}',
            trailing: const Text(
              'OHT • Sump • Borewell',
              style: TextStyle(fontSize: 12, color: _textMuted),
            ),
          ),
          _kpiCard(
            label: 'AVG FILL LEVEL',
            value: '$avgFill%',
            trailing: const Text(
              'Normal capacity',
              style: TextStyle(fontSize: 12, color: _teal, fontWeight: FontWeight.w600),
            ),
          ),
          _kpiCard(
            label: 'ACTIVE PUMPS',
            value: '$activePumps ON',
            trailing: Text(
              '${allTanks.length - activePumps} Standby / OFF',
              style: const TextStyle(fontSize: 12, color: _textMuted),
            ),
          ),
          _kpiCard(
            label: 'CRITICAL ALERTS',
            value: '$criticalTanks',
            valueColor: criticalTanks > 0 ? _red : _textPrimary,
            trailing: const Text(
              '< 25% / Low Pressure',
              style: TextStyle(fontSize: 12, color: _red, fontWeight: FontWeight.w600),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        _filterBar(
          options: const ['All', 'Overhead Tanks', 'Sumps & Borewells', 'Low < 25%'],
          active: _tankFilter,
          onSelect: (v) => setState(() => _tankFilter = v),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 1020
                ? 3
                : constraints.maxWidth >= 660
                    ? 2
                    : 1;
            const gap = 16.0;
            final cardW =
                (constraints.maxWidth - (cols - 1) * gap) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: tanks
                  .map((t) => SizedBox(
                        width: cardW,
                        child: _buildDetailedTankCard(t),
                      ))
                  .toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildDetailedTankCard(Map<String, dynamic> t) {
    final id = t['id'] as int? ?? 0;
    final name = t['name']?.toString() ?? 'Tank #$id';
    final type = (t['type']?.toString() ?? 'overhead_tank').replaceAll('_', ' ');
    final cap = (t['capacity_liters'] as num?)?.toDouble() ?? 100000;
    final pct = ((t['current_level_pct'] as num?)?.toDouble() ?? 0).clamp(0, 100);
    final liters = ((cap * pct) / 100).round();
    final isLow = pct < 25;
    final pumpOn = _localPumpOverrides[id] ??
        ((t['pump_status']?.toString() ?? 'off').toLowerCase() == 'on');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isLow ? _red : _border,
          width: isLow ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isLow ? _redSoft : _surfaceMuted,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  type.contains('borewell')
                      ? Icons.water_rounded
                      : Icons.water_damage_outlined,
                  size: 18,
                  color: isLow ? _red : _teal,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    Text(
                      type,
                      style: const TextStyle(fontSize: 11.5, color: _textMuted),
                    ),
                  ],
                ),
              ),
              _dotPill(
                pumpOn ? 'Pump ON' : 'Pump OFF',
                pumpOn ? _tealSoft : _indigoSoft,
                pumpOn ? _teal : _textSecondary,
              ),
            ],
          ),
          if (isLow) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _redSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 15, color: _red),
                  SizedBox(width: 6),
                  Text(
                    'Low Level < 25% • Auto-Alert',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _red,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Fill Level',
                style: TextStyle(fontSize: 12, color: _textSecondary),
              ),
              Text(
                '${NumberFormat('#,##0').format(liters)} / ${NumberFormat('#,##0').format(cap.round())} L  ${pct.round()}%',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: isLow ? _red : _teal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: pct / 100,
              minHeight: 7,
              backgroundColor: _surfaceMuted,
              valueColor: AlwaysStoppedAnimation(isLow ? _red : _teal),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Switch(
                    value: pumpOn,
                    activeTrackColor: _teal,
                    onChanged: (v) {
                      setState(() => _localPumpOverrides[id] = v);
                      _showSnack(
                        '$name pump switched ${v ? 'ON' : 'OFF'}.',
                      );
                    },
                  ),
                  const Text(
                    'Pump Control',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    _activeTab = 3;
                    _selectedAssetIdForLog = id;
                    _logIsPipeline = false;
                  });
                  context.go('/water/flow-logs');
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: _textPrimary,
                  side: const BorderSide(color: _border),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'View Telemetry',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 3: FLOW LOGS (EXACT STITCH 3e516c0f97e944b4af3163d9ac300dce)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildFlowLogsTab() {
    final allLogs = _filteredFlowLogs;
    final logs = allLogs.where((l) {
      final bar = (l['pressure_bar'] as num?)?.toDouble() ?? 2.0;
      if (_flowFilter == 'Breach < 1.5 bar') return bar < 1.5;
      if (_flowFilter == 'Normal') return bar >= 1.5;
      return true;
    }).toList();
    final avgPressure = allLogs.isEmpty
        ? 0.0
        : allLogs.fold<double>(
              0,
              (s, l) => s + ((l['pressure_bar'] as num?)?.toDouble() ?? 0),
            ) /
            allLogs.length;
    final breaches = allLogs
        .where((l) => ((l['pressure_bar'] as num?)?.toDouble() ?? 2.0) < 1.5)
        .length;
    final latestLpm = allLogs.isEmpty
        ? 0
        : (((allLogs.first['flow_rate_lps'] as num?)?.toDouble() ?? 0) * 60).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow([
          _kpiCard(
            label: 'LOGS TODAY',
            value: '${allLogs.length}',
            trailing: const Text(
              '(IoT + Operator)',
              style: TextStyle(fontSize: 12, color: _textMuted),
            ),
          ),
          _kpiCard(
            label: 'AVG PRESSURE',
            value: '${avgPressure.toStringAsFixed(1)} bar',
            trailing: const Text(
              'Normal > 1.5 bar',
              style: TextStyle(
                fontSize: 12,
                color: _teal,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _kpiCard(
            label: 'BREACH ALERTS (< 1.5 BAR)',
            value: '$breaches',
            valueColor: breaches > 0 ? _red : _textPrimary,
            trailing: const Text(
              'Auto-Complaint Triggered',
              style: TextStyle(
                fontSize: 11.5,
                color: _red,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _kpiCard(
            label: 'CURRENT FLOW RATE',
            value: '$latestLpm L/min',
            trailing: const Text(
              'Live Telemetry',
              style: TextStyle(fontSize: 12, color: _textMuted),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        _filterBar(
          options: const ['All', 'Breach < 1.5 bar', 'Normal'],
          active: _flowFilter,
          onSelect: (v) => setState(() => _flowFilter = v),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 960;
            final tableCard = _buildFullFlowTableCard(logs);
            final entryCard = _buildManualFlowEntryCard();
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 62, child: tableCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 38, child: entryCard),
                ],
              );
            }
            return Column(
              children: [tableCard, const SizedBox(height: 16), entryCard],
            );
          },
        ),
      ],
    );
  }

  Widget _buildFullFlowTableCard(List<Map<String, dynamic>> logs) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Text(
                      'Chronological Flow & Pressure Telemetry',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _pill('Live Stream', _surfaceMuted, _textSecondary),
                  ],
                ),
                const Text(
                  'CBE-MC Network',
                  style: TextStyle(fontSize: 12, color: _textMuted),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          Container(
            color: _canvas,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: const Row(
              children: [
                Expanded(flex: 22, child: _Head('TIMESTAMP')),
                Expanded(flex: 28, child: _Head('ASSET / LINE')),
                Expanded(flex: 25, child: _Head('FLOW RATE (L/S)')),
                Expanded(flex: 25, child: _Head('PRESSURE (BAR)')),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          if (logs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: Text(
                  'No flow telemetry recorded yet.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            ...logs.map((l) {
              final lps = (l['flow_rate_lps'] as num?)?.toDouble() ?? 0;
              final lpm = (lps * 60).round();
              final bar = (l['pressure_bar'] as num?)?.toDouble() ?? 0;
              final isBreach = bar < 1.5;
              final dt = DateTime.tryParse(l['logged_at']?.toString() ?? '')
                  ?.toLocal();
              final ts = dt != null
                  ? DateFormat('dd MMM, hh:mm a').format(dt)
                  : 'Recent';
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: _border, width: 0.7),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 22,
                      child: Text(
                        ts,
                        style:
                            const TextStyle(fontSize: 12, color: _textMuted),
                      ),
                    ),
                    Expanded(
                      flex: 28,
                      child: Text(
                        _assetNameForLog(l),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _textPrimary,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 25,
                      child: Text(
                        '${lps.toStringAsFixed(1)} L/s ($lpm L/min)',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 25,
                      child: Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${bar.toStringAsFixed(1)} bar',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: isBreach ? _red : _teal,
                            ),
                          ),
                          _pill(
                            isBreach ? '< 1.5 bar Breach' : 'Normal',
                            isBreach ? _redSoft : _mintSoft,
                            isBreach ? _red : _teal,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildManualFlowEntryCard() {
    final options = <(bool isPipe, int id, String label)>[
      for (final p in _pipelines)
        if (p['id'] is int)
          (true, p['id'] as int, p['name']?.toString() ?? 'Pipeline #${p['id']}'),
      for (final t in _tanks)
        if (t['id'] is int)
          (false, t['id'] as int, t['name']?.toString() ?? 'Tank #${t['id']}'),
    ];

    final currentKey = _selectedAssetIdForLog != null
        ? '${_logIsPipeline ? 'p' : 't'}_$_selectedAssetIdForLog'
        : (options.isNotEmpty
            ? '${options.first.$1 ? 'p' : 't'}_${options.first.$2}'
            : null);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Manual Flow Log Entry',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _surfaceMuted,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'POST /flow-logs',
                  style: TextStyle(fontSize: 10.5, color: _textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Asset / Pipeline',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          if (options.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: currentKey,
              isExpanded: true,
              decoration: _inputDeco('Select pipeline or tank'),
              items: options
                  .map((o) => DropdownMenuItem<String>(
                        value: '${o.$1 ? 'p' : 't'}_${o.$2}',
                        child: Text(o.$3, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (val) {
                if (val == null) return;
                final parts = val.split('_');
                setState(() {
                  _logIsPipeline = parts[0] == 'p';
                  _selectedAssetIdForLog = int.tryParse(parts[1]);
                });
              },
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Flow Rate (L/s)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _flowRateCtrl,
                      keyboardType: TextInputType.number,
                      decoration: _inputDeco('e.g. 6.5'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pressure (bar)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _pressureCtrl,
                      keyboardType: TextInputType.number,
                      decoration: _inputDeco('e.g. 2.6'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _surfaceMuted,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _border),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: _textMuted),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Values < 1.5 bar automatically flag leak_alert & create a High-urgency Complaint.',
                    style: TextStyle(fontSize: 11.5, color: _textSecondary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _submittingFlow ? null : _submitFlowReading,
            style: ElevatedButton.styleFrom(
              backgroundColor: _teal,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            child: _submittingFlow
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Submit Reading',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // TAB 4: INFRA APPROVALS (EXACT STITCH 17cb374d2cee4e7e892ea72818a9829d)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildInfraApprovalsTab() {
    final allCaptures = _filteredCaptures;
    final captures = allCaptures.where((c) {
      if (_approvalFilter == 'All') return true;
      return (c['status']?.toString().toLowerCase() ?? 'pending') ==
          _approvalFilter.toLowerCase();
    }).toList();
    final pending = allCaptures.where((c) => c['status'] == 'pending').length;
    final approved = allCaptures.where((c) => c['status'] == 'approved').length;
    final rejected = allCaptures.where((c) => c['status'] == 'rejected').length;

    Map<String, dynamic>? selected;
    for (final c in captures) {
      if (c['id'] == _selectedCaptureId) {
        selected = c;
        break;
      }
    }
    selected ??= captures.isNotEmpty ? captures.first : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _kpiRow([
          _kpiCard(
            label: 'PENDING APPROVALS',
            value: '$pending',
            trailing: const Text(
              'Awaiting Admin Review',
              style: TextStyle(fontSize: 12, color: _textMuted),
            ),
          ),
          _kpiCard(
            label: 'APPROVED THIS MONTH',
            value: '$approved',
            trailing: const Text(
              'Auto-synced to GIS',
              style: TextStyle(fontSize: 12, color: _teal, fontWeight: FontWeight.w600),
            ),
          ),
          _kpiCard(
            label: 'REJECTED',
            value: '$rejected',
            trailing: const Text(
              'Incomplete specs',
              style: TextStyle(fontSize: 12, color: _textMuted),
            ),
          ),
          _kpiCard(
            label: 'FIELD CAPTURES TOTAL',
            value: '${allCaptures.length}',
            trailing: const Text(
              'GPS-tagged captures',
              style: TextStyle(fontSize: 12, color: _textMuted),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        _filterBar(
          options: const ['All', 'Pending', 'Approved', 'Rejected'],
          active: _approvalFilter,
          onSelect: (v) => setState(() => _approvalFilter = v),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 960;
            final listPane = _buildCaptureQueuePane(captures, selected);
            final previewPane = _buildCapturePreviewPane(selected);
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 58, child: listPane),
                  const SizedBox(width: 16),
                  Expanded(flex: 42, child: previewPane),
                ],
              );
            }
            return Column(
              children: [listPane, const SizedBox(height: 16), previewPane],
            );
          },
        ),
      ],
    );
  }

  Widget _buildCaptureQueuePane(
    List<Map<String, dynamic>> captures,
    Map<String, dynamic>? selected,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Field-Submitted Infrastructure Captures',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              Text(
                '${captures.length} records',
                style: const TextStyle(fontSize: 12, color: _textMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (captures.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'No field-captured water assets found.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            ...captures.map((c) {
              final id = c['id'] as int? ?? 0;
              final isSelected = selected?['id'] == id;
              final type = c['type']?.toString() ?? 'valve';
              final status = c['status']?.toString() ?? 'pending';
              final material = c['material']?.toString() ?? 'HDPE';
              final dia = c['diameter_mm']?.toString() ?? '200';
              final lat = (c['latitude'] as num?)?.toDouble() ?? 11.0168;
              final lng = (c['longitude'] as num?)?.toDouble() ?? 76.9558;
              final agent = c['agent_name']?.toString() ?? 'Field Engineer';
              final comment = c['comment']?.toString() ?? '';
              final isPending = status == 'pending';

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  onTap: () => setState(() => _selectedCaptureId = id),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? _teal : _border,
                        width: isSelected ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    comment.isNotEmpty
                                        ? comment.split('—').first.trim()
                                        : '${type.toUpperCase()} Capture #$id',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: _textPrimary,
                                    ),
                                  ),
                                  _pill(type, _surfaceMuted, _textSecondary),
                                ],
                              ),
                            ),
                            _dotPill(
                              status[0].toUpperCase() + status.substring(1),
                              status == 'approved'
                                  ? _mintSoft
                                  : status == 'rejected'
                                      ? _redSoft
                                      : _indigoSoft,
                              status == 'approved'
                                  ? _teal
                                  : status == 'rejected'
                                      ? _red
                                      : _indigo,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 12,
                          children: [
                            Text(
                              agent,
                              style: const TextStyle(
                                fontSize: 12,
                                color: _textSecondary,
                              ),
                            ),
                            Text(
                              '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _canvas,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: _border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'SPECS',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: _textMuted,
                                    ),
                                  ),
                                  Text(
                                    '$material • ${dia}mm',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                              if (type == 'main_pipeline' && isPending) ...[
                                const SizedBox(height: 6),
                                const Text(
                                  'Approving auto-generates live WaterPipeline in Pipeline Grid',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: _teal,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (isPending) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _reviewCommentCtrl,
                                  style: const TextStyle(fontSize: 12),
                                  decoration: _inputDeco(
                                      'Reviewer Comment (optional)...'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton.icon(
                                onPressed: () => _approveCapture(c),
                                icon: const Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 15),
                                label: Text(
                                  type == 'main_pipeline'
                                      ? 'Approve & Publish to GIS'
                                      : 'Approve',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _teal,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: () => _rejectCapture(c),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _red,
                                  backgroundColor: _redSoft,
                                  side: const BorderSide(color: _redBorder),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: const Text(
                                  'Reject',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildCapturePreviewPane(Map<String, dynamic>? selected) {
    final lat = (selected?['latitude'] as num?)?.toDouble() ?? 11.0012;
    final lng = (selected?['longitude'] as num?)?.toDouble() ?? 77.0289;
    final status = selected?['status']?.toString() ?? 'pending';
    final type = selected?['type']?.toString() ?? 'valve';
    final agent = selected?['agent_name']?.toString() ?? 'Field Engineer';
    final mat = selected?['material']?.toString() ?? 'Cast Iron';
    final dia = selected?['diameter_mm']?.toString() ?? '200';
    final title = selected?['comment']?.toString().split('—').first.trim() ??
        'Capture #${selected?['id'] ?? ''}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.map_outlined, size: 17, color: _teal),
                  SizedBox(width: 6),
                  Text(
                    'Capture GIS Preview',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              _pill(status, _indigoSoft, _indigo),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 220,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F6F9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _WaterGridPainter()),
                  ),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _teal, width: 1.5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.circle, size: 10, color: _teal),
                          const SizedBox(width: 6),
                          Text(
                            '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: _pill('CBE-MC GIS • WGS84', _surface, _textMuted),
                  ),
                ],
              ),
            ),
          ),
          if (selected != null) ...[
            const SizedBox(height: 14),
            const Text(
              'SELECTED CAPTURE',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: _textMuted,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _metaBox('Asset Type', type)),
                const SizedBox(width: 8),
                Expanded(child: _metaBox('Submitted By', agent)),
              ],
            ),
            const SizedBox(height: 8),
            _metaBox(
              'GPS / GeoJSON Coordinates',
              '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
            ),
            const SizedBox(height: 8),
            _metaBox('Technical Specifications', '$mat • ${dia}mm'),
          ],
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // UNIFIED CONSOLE SHARED WIDGETS
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildGisMapCard(
    List<Map<String, dynamic>> pipes,
    List<Map<String, dynamic>> tanks,
    List<Map<String, dynamic>> valves,
  ) {
    final leakPipe = pipes.firstWhere(
      (p) => p['status'] == 'leak_alert',
      orElse: () => pipes.isNotEmpty ? pipes.first : <String, dynamic>{},
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.map_outlined, size: 17, color: _teal),
                  SizedBox(width: 6),
                  Text(
                    'Interactive GIS Pipe & Valve Map',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _legendDot('Mainline', _teal),
                  const SizedBox(width: 10),
                  _legendDot('OHT/Sump', _indigo),
                  const SizedBox(width: 10),
                  _legendDot('Leak Alert', _red),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 265,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F6F9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _PipeNetworkPainter()),
                  ),
                  if (tanks.isNotEmpty)
                    Align(
                      alignment: const Alignment(-0.72, -0.70),
                      child: _mapNodeChip(
                        '${tanks[0]['name']} • ${(tanks[0]['current_level_pct'] as num?)?.round() ?? 82}%',
                        _indigo,
                      ),
                    ),
                  if (valves.isNotEmpty)
                    Align(
                      alignment: const Alignment(0.10, -0.70),
                      child: _mapNodeChip(
                        '${valves[0]['valve_number'] ?? 'Valve RS-01'} • ${valves[0]['status']}',
                        _teal,
                        filled: true,
                      ),
                    ),
                  if (tanks.length > 1)
                    Align(
                      alignment: const Alignment(0.56, -0.10),
                      child: _mapNodeChip(
                        '${tanks[1]['name']} • ${(tanks[1]['current_level_pct'] as num?)?.round() ?? 64}%',
                        _indigo,
                      ),
                    ),
                  if (leakPipe.isNotEmpty)
                    Align(
                      alignment: const Alignment(-0.20, 0.34),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _redSoft,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _red),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.circle, size: 7, color: _red),
                            const SizedBox(width: 6),
                            Text(
                              '${leakPipe['name']} • ${leakPipe['status'] == 'leak_alert' ? 'Leak Detected' : 'Operational'}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: leakPipe['status'] == 'leak_alert'
                                    ? _red
                                    : _teal,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (valves.length > 1)
                    Align(
                      alignment: const Alignment(0.45, 0.72),
                      child: _mapNodeChip(
                        '${valves[1]['valve_number'] ?? 'Valve GP-09'} • ${valves[1]['status']}',
                        _textSecondary,
                      ),
                    ),
                  Positioned(
                    left: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _surface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _border),
                      ),
                      child: const Text(
                        '11.0168° N, 76.9558° E • CBE-MC GIS',
                        style: TextStyle(fontSize: 10.5, color: _textMuted),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPipelinesAndValvesCard(
    List<Map<String, dynamic>> pipes,
    List<Map<String, dynamic>> valves, {
    bool allowDelete = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Active Pipelines & Valves',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
                Text(
                  'Live Telemetry',
                  style: TextStyle(fontSize: 12, color: _textMuted),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          Container(
            color: _canvas,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: const Row(
              children: [
                Expanded(flex: 32, child: _Head('ASSET / LINE')),
                Expanded(flex: 18, child: _Head('MATERIAL')),
                Expanded(flex: 25, child: _Head('STATUS')),
                Expanded(flex: 25, child: _Head('ACTION')),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          ...pipes.asMap().entries.map((entry) {
            final idx = entry.key;
            final p = entry.value;
            final id = p['id'] as int? ?? 0;
            final name = p['name']?.toString() ?? 'Pipeline #$id';
            final mat = p['material']?.toString() ?? 'HDPE';
            final dia = (p['diameter_mm'] as num?)?.round() ?? 200;
            final isLeak = p['status'] == 'leak_alert';
            final matchedValve = idx < valves.length ? valves[idx] : null;
            final valveOpen = matchedValve != null &&
                (matchedValve['status']?.toString() ?? 'open') == 'open';

            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: _border, width: 0.7)),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 32,
                    child: Text(
                      name,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Expanded(
                    flex: 18,
                    child: Text(
                      '$mat\n${dia}mm',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: _textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 25,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _pill(
                        isLeak ? 'Leak Alert' : 'Operational',
                        isLeak ? _redSoft : _tealSoft,
                        isLeak ? _red : _teal,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 25,
                    child: Row(
                      children: [
                        if (matchedValve != null)
                          Transform.scale(
                            scale: 0.78,
                            child: Switch(
                              value: valveOpen,
                              activeTrackColor: _teal,
                              onChanged: (_) => _toggleValve(matchedValve),
                            ),
                          ),
                        Expanded(
                          child: isLeak
                              ? InkWell(
                                  onTap: () => context.go('/complaints'),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _red,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'Dispatch',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                )
                              : InkWell(
                                  onTap: () => _simulateLeak(id),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _surface,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: _border),
                                    ),
                                    child: const Text(
                                      'Sim Leak',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: _textPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        if (allowDelete) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'Delete Pipeline',
                            onPressed: () => _deletePipeline(p),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                              color: _red,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTanksMonitorStrip(List<Map<String, dynamic>> tanks) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Tanks & Borewells Monitor',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              Text(
                'Ultrasonic Level Sensors',
                style: TextStyle(fontSize: 12, color: _textMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 780 && tanks.isNotEmpty) {
                return Row(
                  children: [
                    for (int i = 0; i < tanks.length; i++) ...[
                      Expanded(child: _miniTankCard(tanks[i])),
                      if (i < tanks.length - 1) const SizedBox(width: 12),
                    ],
                  ],
                );
              }
              return Column(
                children: tanks
                    .map((t) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _miniTankCard(t),
                        ))
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _miniTankCard(Map<String, dynamic> t) {
    final name = t['name']?.toString() ?? 'Tank';
    final cap = (t['capacity_liters'] as num?)?.toDouble() ?? 100000;
    final pct = ((t['current_level_pct'] as num?)?.toDouble() ?? 0).clamp(0, 100);
    final liters = ((cap * pct) / 100).round();
    final isLow = pct < 25;
    final pumpOn = (t['pump_status']?.toString() ?? 'off').toLowerCase() == 'on';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _canvas,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: isLow ? _red : _border, width: isLow ? 1.4 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _pill(
                pumpOn ? 'Pump ON' : 'Pump OFF',
                pumpOn ? _tealSoft : _redSoft,
                pumpOn ? _teal : _red,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${pct.round()}% of ${NumberFormat('#,##0').format(cap.round())} L',
            style: const TextStyle(fontSize: 11.5, color: _textMuted),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: pct / 100,
              minHeight: 6,
              backgroundColor: _surfaceMuted,
              valueColor: AlwaysStoppedAnimation(isLow ? _red : _teal),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isLow
                    ? 'Low Level < 25% Auto-Alert'
                    : '${NumberFormat('#,##0').format(liters)} L',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isLow ? _red : _textSecondary,
                ),
              ),
              Text(
                '${NumberFormat('#,##0').format(cap.round())} L Cap',
                style: const TextStyle(fontSize: 11.5, color: _textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactFlowCard(List<Map<String, dynamic>> logs) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Chronological Flow & Pressure Telemetry',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _activeTab = 3),
                child: const Text('View All', style: TextStyle(color: _teal)),
              ),
            ],
          ),
          ...logs.take(3).map((l) {
            final lps = (l['flow_rate_lps'] as num?)?.toDouble() ?? 0;
            final bar = (l['pressure_bar'] as num?)?.toDouble() ?? 0;
            final isBreach = bar < 1.5;
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: _border, width: 0.7)),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(
                      _assetNameForLog(l),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      '${lps.toStringAsFixed(1)} L/s',
                      style: const TextStyle(
                        fontSize: 12,
                        color: _textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _pill(
                        '${bar.toStringAsFixed(1)} bar${isBreach ? ' (< 1.5)' : ''}',
                        isBreach ? _redSoft : _tealSoft,
                        isBreach ? _red : _teal,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _flowRateCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 12),
                  decoration: _inputDeco('Flow Rate (L/s)'),
                ),
              ),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _pressureCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 12),
                  decoration: _inputDeco('Pressure (bar)'),
                ),
              ),
              ElevatedButton(
                onPressed: _submittingFlow ? null : _submitFlowReading,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Submit Reading',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactApprovalsCard(List<Map<String, dynamic>> captures) {
    final pendingList =
        captures.where((c) => c['status'] == 'pending').take(2).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Field-Submitted Infra Approvals (${captures.where((c) => c['status'] == 'pending').length} Pending)',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              _pill('GIS Queue', _indigoSoft, _indigo),
            ],
          ),
          const SizedBox(height: 12),
          if (pendingList.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'All field captures have been reviewed.',
                style: TextStyle(fontSize: 12.5, color: _textMuted),
              ),
            )
          else
            ...pendingList.map((c) {
              final type = c['type']?.toString() ?? 'valve';
              final mat = c['material']?.toString() ?? 'HDPE';
              final dia = c['diameter_mm']?.toString() ?? '200';
              final comment = c['comment']?.toString() ?? 'Captured Asset';
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _canvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        comment.split('—').first.trim(),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '$type • $mat • ${dia}mm',
                        style: const TextStyle(fontSize: 11.5, color: _textMuted),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          ElevatedButton(
                            onPressed: () => _approveCapture(c),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _teal,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(7),
                              ),
                            ),
                            child: Text(
                              type == 'main_pipeline'
                                  ? 'Approve & Publish to GIS'
                                  : 'Approve',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () => _rejectCapture(c),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _red,
                              side: const BorderSide(color: _redBorder),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(7),
                              ),
                            ),
                            child: const Text(
                              'Reject',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  // ── Helper UI Builders ──────────────────────────────────────────────────

  Widget _kpiRow(List<Widget> cards) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return Row(
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i < cards.length - 1) const SizedBox(width: 12),
              ],
            ],
          );
        }
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards.map((c) => SizedBox(width: 240, child: c)).toList(),
        );
      },
    );
  }

  Widget _kpiCard({
    required String label,
    required String value,
    Color? valueColor,
    required Widget trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _textMuted,
              letterSpacing: 0.4,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: valueColor ?? _textPrimary,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(child: trailing),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metaBox(String label, String value) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _canvas,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, color: _textMuted),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _mapNodeChip(String text, Color color, {bool filled = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: filled ? _tealSoft : _surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 7, color: color),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: filled ? _teal : _textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 8, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _dotPill(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 6, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  InputDecoration _inputDeco(String hint) {
    return InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12, color: _textMuted),
      filled: true,
      fillColor: _canvas,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _teal),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  final String text;
  const _Head(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: Color(0xFF64748B),
        letterSpacing: 0.3,
      ),
    );
  }
}

class _WaterGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xFFE2E8F0).withValues(alpha: 0.8)
      ..strokeWidth = 1.0;
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PipeNetworkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xFFE2E8F0).withValues(alpha: 0.75)
      ..strokeWidth = 1.0;
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final mainPipe = Paint()
      ..color = const Color(0xFF0F766E)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(size.width * 0.14, size.height * 0.25)
      ..lineTo(size.width * 0.50, size.height * 0.25)
      ..lineTo(size.width * 0.68, size.height * 0.54)
      ..lineTo(size.width * 0.86, size.height * 0.54);
    canvas.drawPath(path, mainPipe);

    final branchPipe = Paint()
      ..color = const Color(0xFF0F766E)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final bPath = Path()
      ..moveTo(size.width * 0.45, size.height * 0.25)
      ..lineTo(size.width * 0.45, size.height * 0.80)
      ..lineTo(size.width * 0.82, size.height * 0.80);
    canvas.drawPath(bPath, branchPipe);

    final leakLine = Paint()
      ..color = const Color(0xFFDC2626)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(size.width * 0.62, size.height * 0.54),
      Offset(size.width * 0.62, size.height * 0.78),
      leakLine,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
