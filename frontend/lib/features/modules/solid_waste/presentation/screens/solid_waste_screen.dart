import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:makkal_kural/features/auth/bloc/auth_bloc.dart';
import 'package:makkal_kural/features/modules/solid_waste/data/models/solid_waste_models.dart';
import 'package:makkal_kural/features/modules/solid_waste/data/solid_waste_repository.dart';
import 'package:makkal_kural/features/modules/solid_waste/presentation/widgets/attendance_panel.dart';
import 'package:makkal_kural/features/modules/solid_waste/presentation/widgets/bin_qr_rfid_widgets.dart';
import 'package:makkal_kural/features/modules/solid_waste/presentation/widgets/bins_panel.dart';
import 'package:makkal_kural/features/modules/solid_waste/presentation/widgets/rounds_panel.dart';

/// Solid waste management — Stitch Teal & Slate Civic Operations Console.
class SolidWasteScreen extends StatefulWidget {
  final int initialIndex;

  const SolidWasteScreen({super.key, this.initialIndex = 0});

  @override
  State<SolidWasteScreen> createState() => _SolidWasteScreenState();
}

class _SolidWasteScreenState extends State<SolidWasteScreen> {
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
  static const _amber = Color(0xFFD97706);
  static const _amberSoft = Color(0xFFFEF3C7);
  static const _red = Color(0xFFDC2626);
  static const _redSoft = Color(0xFFFEE2E2);
  static const _redBorder = Color(0xFFFECACA);

  final SolidWasteRepository _repo = SolidWasteRepository();
  final TextEditingController _searchCtrl = TextEditingController();

  late int _activeTab; // 0: Overview, 1: Bins GIS, 2: Routes & Rounds, 3: Attendance, 4: QR & RFID Tags
  bool _loading = true;
  String? _error;
  String _searchQuery = '';
  String _queueFilter = 'All'; // All, Needs Clearance, Overflowing, Normal
  String _shiftFilter = 'morning'; // All Shifts, morning, afternoon
  double _mapZoom = 1.0;
  int? _selectedBinId;

  SolidWasteSummary _summary = SolidWasteSummary.empty;
  List<WasteBin> _bins = const [];
  List<CollectionRoute> _routes = const [];
  List<CollectionTrip> _trips = const [];
  AttendanceSheet _attendance = AttendanceSheet.empty;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialIndex.clamp(0, 4);
    _loadAll();
  }

  @override
  void didUpdateWidget(covariant SolidWasteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialIndex != oldWidget.initialIndex) {
      setState(() => _activeTab = widget.initialIndex.clamp(0, 4));
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repo.fetchSummary(forceRefresh: forceRefresh),
        _repo.listBins(forceRefresh: forceRefresh),
        _repo.listRoutes(forceRefresh: forceRefresh),
        _repo.listTrips(forceRefresh: forceRefresh),
        _repo.listAttendance(forceRefresh: forceRefresh),
      ]);
      if (!mounted) return;
      final binsPage = results[1] as BinPage;
      setState(() {
        _summary = results[0] as SolidWasteSummary;
        _bins = binsPage.items;
        _routes = results[2] as List<CollectionRoute>;
        _trips = (results[3] as TripPage).items;
        _attendance = results[4] as AttendanceSheet;
        if (_selectedBinId == null && _bins.isNotEmpty) {
          _selectedBinId = _bins.first.id;
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load solid waste operations: $e';
        _loading = false;
      });
    }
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

  List<WasteBin> get _filteredBins {
    final q = _searchQuery.trim().toLowerCase();
    return _bins.where((b) {
      if (_queueFilter == 'Needs Clearance' && !b.fillLevel.needsClearance) {
        return false;
      }
      if (_queueFilter == 'Overflowing' &&
          b.fillLevel != BinFillLevel.overflowing) {
        return false;
      }
      if (_queueFilter == 'Normal' && b.fillLevel.needsClearance) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay =
            '${b.binCode} ${b.binType} ${b.wardNumber ?? ''} ${b.landmark ?? ''} ${b.rfidTagUid ?? ''} ${b.qrCode ?? ''}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  List<CollectionTrip> get _filteredTrips {
    final q = _searchQuery.trim().toLowerCase();
    return _trips.where((t) {
      if (_shiftFilter != 'All Shifts' &&
          t.shift.toLowerCase() != _shiftFilter.toLowerCase()) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay =
            '${t.tripNumber} ${t.routeName ?? ''} ${t.routeCode ?? ''} ${t.vehicleNumber ?? ''}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  List<AttendanceRecord> get _filteredAttendance {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _attendance.items;
    return _attendance.items
        .where((a) => '${a.workerName} ${a.shift}'.toLowerCase().contains(q))
        .toList();
  }

  WasteBin? _resolveSelectedBin() {
    if (_bins.isEmpty) return null;
    if (_selectedBinId != null) {
      for (final b in _bins) {
        if (b.id == _selectedBinId) return b;
      }
    }
    return _bins.first;
  }

  Future<void> _markBinEmptied(WasteBin bin) async {
    try {
      await _repo.recordReading(bin.id, fillPct: 0, emptied: true);
      _showSnack('${bin.binCode} marked emptied (0% • SLA closed).');
      await _loadAll(forceRefresh: true);
    } catch (e) {
      _showSnack('Failed to mark bin emptied: $e', isError: true);
    }
  }

  void _openRecordReadingDialog(WasteBin bin) {
    final pctCtrl = TextEditingController(text: '${bin.fillPct}');
    final remarksCtrl = TextEditingController();
    bool emptied = false;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Update Reading • ${bin.binCode}'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: emptied,
                  activeTrackColor: _teal,
                  title: const Text('Bin Emptied Now'),
                  onChanged: (v) => setDlg(() {
                    emptied = v;
                    if (v) pctCtrl.text = '0';
                  }),
                ),
                TextField(
                  controller: pctCtrl,
                  enabled: !emptied,
                  keyboardType: TextInputType.number,
                  decoration: _inputDeco('Fill Level % (0–100)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: remarksCtrl,
                  decoration: _inputDeco('Remarks (optional)'),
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
                final pct = emptied ? 0 : (int.tryParse(pctCtrl.text.trim()) ?? 0);
                Navigator.of(ctx).pop();
                try {
                  await _repo.recordReading(
                    bin.id,
                    fillPct: pct.clamp(0, 100),
                    emptied: emptied,
                    remarks: remarksCtrl.text.trim(),
                  );
                  _showSnack('Updated reading for ${bin.binCode}.');
                  await _loadAll(forceRefresh: true);
                } catch (e) {
                  _showSnack('Failed to record reading: $e', isError: true);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
              ),
              child: const Text('Save Reading'),
            ),
          ],
        ),
      ),
    );
  }

  void _openAddBinDialog() {
    String binType = kBinTypes.first;
    final capCtrl = TextEditingController(text: '1100');
    final wardCtrl = TextEditingController(text: 'Ward 1');
    final landmarkCtrl = TextEditingController();
    final latCtrl = TextEditingController(text: '11.0168');
    final lngCtrl = TextEditingController(text: '76.9558');
    final rfidCtrl = TextEditingController();
    String tagProtocol = 'QR+RFID';

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Add Waste Bin'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: binType,
                  decoration: _inputDeco('Bin Type'),
                  items: kBinTypes
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => binType = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: capCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _inputDeco('Capacity (Litres)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: wardCtrl,
                  decoration: _inputDeco('Ward Number (e.g. Ward 14)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: landmarkCtrl,
                  decoration: _inputDeco('Landmark *'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: latCtrl,
                        keyboardType: TextInputType.number,
                        decoration: _inputDeco('Latitude'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: lngCtrl,
                        keyboardType: TextInputType.number,
                        decoration: _inputDeco('Longitude'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: rfidCtrl,
                        decoration: _inputDeco('RFID UID (auto if blank)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: tagProtocol,
                        decoration: _inputDeco('Tag Type'),
                        items: const ['QR+RFID', 'QR+NFC+UHF-RFID', 'UHF-RFID', 'QR']
                            .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setDlg(() => tagProtocol = v);
                        },
                      ),
                    ),
                  ],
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
                final cap = int.tryParse(capCtrl.text.trim()) ?? 1100;
                final lat = double.tryParse(latCtrl.text.trim()) ?? 11.0168;
                final lng = double.tryParse(lngCtrl.text.trim()) ?? 76.9558;
                Navigator.of(ctx).pop();
                try {
                  await _repo.createBin(
                    binType: binType,
                    capacityLitres: cap,
                    latitude: lat,
                    longitude: lng,
                    wardNumber: wardCtrl.text.trim(),
                    landmark: landmarkCtrl.text.trim(),
                    rfidTagUid: rfidCtrl.text.trim(),
                    tagProtocol: tagProtocol,
                  );
                  _showSnack('Created new waste bin.');
                  await _loadAll(forceRefresh: true);
                } catch (e) {
                  _showSnack('Failed to create bin: $e', isError: true);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
              ),
              child: const Text('Create Bin'),
            ),
          ],
        ),
      ),
    );
  }

  void _openStartRoundDialog() {
    if (_routes.isEmpty) {
      _showSnack('Create a collection route in Routes & Rounds first.', isError: true);
      return;
    }
    int routeId = _routes.first.id;
    String shift = 'morning';
    final vehicleCtrl = TextEditingController(text: 'TN-38-G-1402');
    final crewCtrl = TextEditingController(text: '3');

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Start Collection Round'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: routeId,
                  isExpanded: true,
                  decoration: _inputDeco('Collection Route'),
                  items: _routes
                      .map((r) => DropdownMenuItem(
                            value: r.id,
                            child: Text(
                              '${r.routeCode} • ${r.name}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => routeId = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: shift,
                  decoration: _inputDeco('Shift'),
                  items: kShifts
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => shift = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: vehicleCtrl,
                  decoration: _inputDeco('Vehicle Number'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: crewCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _inputDeco('Crew Size'),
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
                Navigator.of(ctx).pop();
                try {
                  await _repo.startTrip(
                    routeId: routeId,
                    shift: shift,
                    vehicleNumber: vehicleCtrl.text.trim(),
                    crewSize: int.tryParse(crewCtrl.text.trim()),
                  );
                  _showSnack('Started collection round.');
                  await _loadAll(forceRefresh: true);
                } catch (e) {
                  _showSnack('Could not start round: $e', isError: true);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
              ),
              child: const Text('Start Round'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _completeNextStop(CollectionTrip trip) async {
    try {
      final detail = await _repo.getTrip(trip.id, forceRefresh: true);
      final nextStop = detail.stops.cast<TripStop?>().firstWhere(
            (s) => s != null && !s.settled,
            orElse: () => null,
          );
      if (nextStop == null) {
        _showSnack('All stops on ${trip.tripNumber} are already settled.');
        return;
      }
      await _repo.completeStop(trip.id, nextStop.id, binFillPct: 0);
      _showSnack('Completed Stop #${nextStop.seq}: ${nextStop.label}');
      await _loadAll(forceRefresh: true);
    } catch (e) {
      _showSnack('Failed to complete stop: $e', isError: true);
    }
  }

  void _openCloseWeighbridgeDialog(CollectionTrip trip) {
    final totalCtrl = TextEditingController(text: '1650');
    final wetCtrl = TextEditingController(text: '1000');
    final dryCtrl = TextEditingController(text: '645');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Close & Weighbridge • ${trip.tripNumber}'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: totalCtrl,
                keyboardType: TextInputType.number,
                decoration: _inputDeco('Total Waste Collected (kg)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: wetCtrl,
                keyboardType: TextInputType.number,
                decoration: _inputDeco('Segregated Wet Waste (kg)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dryCtrl,
                keyboardType: TextInputType.number,
                decoration: _inputDeco('Segregated Dry Waste (kg)'),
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
              Navigator.of(ctx).pop();
              try {
                await _repo.closeTrip(
                  trip.id,
                  wasteCollectedKg: double.tryParse(totalCtrl.text.trim()),
                  segregatedWetKg: double.tryParse(wetCtrl.text.trim()),
                  segregatedDryKg: double.tryParse(dryCtrl.text.trim()),
                );
                _showSnack('Round ${trip.tripNumber} closed & reconciled.');
                await _loadAll(forceRefresh: true);
              } catch (e) {
                _showSnack('Failed to close round: $e', isError: true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _teal,
              foregroundColor: Colors.white,
            ),
            child: const Text('Close Round'),
          ),
        ],
      ),
    );
  }

  Future<void> _markWorkerPresent(AttendanceRecord r) async {
    try {
      await _repo.markAttendance(
        workerName: r.workerName,
        status: AttendanceStatus.present,
        isContract: r.isContract,
        shift: r.shift,
        routeId: r.routeId,
      );
      _showSnack('${r.workerName} marked PRESENT.');
      await _loadAll(forceRefresh: true);
    } catch (e) {
      _showSnack('Failed to mark attendance: $e', isError: true);
    }
  }

  Future<void> _checkOutWorker(AttendanceRecord r) async {
    try {
      await _repo.checkOut(r.id);
      _showSnack('${r.workerName} checked out.');
      await _loadAll(forceRefresh: true);
    } catch (e) {
      _showSnack('Checkout failed: $e', isError: true);
    }
  }

  String _routeCodeFor(int? routeId, {String? fallback}) {
    if (routeId != null) {
      for (final r in _routes) {
        if (r.id == routeId) return r.routeCode;
      }
    }
    return fallback ?? 'RT-000001';
  }

  @override
  Widget build(BuildContext context) {
    final orgName =
        context.read<AuthBloc>().currentUser?.orgUnitName ??
            'Coimbatore Municipal Corporation';

    return Container(
      color: _canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(orgName),
                const SizedBox(height: 12),
                _buildSubNavTabs(),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _redSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _redBorder),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(fontSize: 13, color: _red),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
              ],
            ),
          ),
          Expanded(
            child: _activeTab == 0
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: _buildOverviewConsole(),
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Container(
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _activeTab == 1
                          ? BinsPanel(
                              repo: _repo,
                              onChanged: () => _loadAll(forceRefresh: true),
                            )
                          : _activeTab == 2
                              ? RoundsPanel(
                                  repo: _repo,
                                  onChanged: () => _loadAll(forceRefresh: true),
                                )
                              : _activeTab == 3
                                  ? AttendancePanel(
                                      repo: _repo,
                                      onChanged: () =>
                                          _loadAll(forceRefresh: true),
                                    )
                                  : BinQrRfidPanel(
                                      bins: _bins,
                                      repo: _repo,
                                      onChanged: () =>
                                          _loadAll(forceRefresh: true),
                                    ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(String orgName) {
    final title = switch (_activeTab) {
      1 => 'Smart Bins & GIS Clearance Map',
      2 => 'Collection Routes & Daily Rounds',
      3 => 'Sanitation Crew Shift Attendance',
      4 => 'Smart Bin QR & RFID Tag Console',
      _ => 'Solid Waste & Sanitation Operations',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(
              '$orgName  >  Municipality  >  Solid Waste Management',
              style: const TextStyle(fontSize: 12.5, color: _textMuted),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: _tealSoft,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _teal.withValues(alpha: 0.28)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 7, color: _teal),
                  SizedBox(width: 6),
                  Text(
                    'Morning Shift Active • Transfer Weighbridge Online',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _teal,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
                letterSpacing: -0.5,
              ),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: 250,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(fontSize: 13, color: _textPrimary),
                    decoration: _inputDeco(
                      'Search bin code, landmark, route, worker...',
                      prefix: const Icon(
                        Icons.search_rounded,
                        size: 17,
                        color: _textMuted,
                      ),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _loadAll(forceRefresh: true),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _activeTab == 2
                      ? _openStartRoundDialog
                      : _openAddBinDialog,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(
                    _activeTab == 2 ? 'Start Round' : 'Add Waste Bin',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _teal,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSubNavTabs() {
    final tabs = <(int, String, String)>[
      (0, 'Overview Console', '/municipality/solid-waste'),
      (
        1,
        'Bins & GIS Map (${_summary.binsRed} Red)',
        '/municipality/solid-waste/bins',
      ),
      (2, 'Routes & Rounds', '/municipality/solid-waste/routes'),
      (3, 'Crew Attendance', '/municipality/solid-waste/attendance'),
      (4, 'QR & RFID Tags', '/municipality/solid-waste/tags'),
    ];
    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Wrap(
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
      ),
    );
  }

  Widget _buildOverviewConsole() {
    final p = _summary.todayProgress;
    final kpis = [
      _kpiCard(
        label: 'BINS NEEDING CLEARANCE',
        value: '${_summary.binsRed}',
        trailing: _pill(
          '${_summary.binsOverflowing} Overflowing • ${_summary.binsSlaAtRisk} SLA At Risk',
          _redSoft,
          _red,
        ),
      ),
      _kpiCard(
        label: 'ACTIVE BINS IN SERVICE',
        value: '${_summary.binsActive}',
        trailing: Text(
          '${_summary.binsGreen} Green • ${_summary.binsYellow} Yellow • ${_summary.binsRed} Red',
          style: const TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: "TODAY'S COLLECTION ROUNDS",
        value: '${p.percent}%',
        trailing: _pill(
          '${p.completed}/${p.total} stops • ${NumberFormat('#,##0').format(_summary.wasteCollectedKg.round())} kg',
          _tealSoft,
          _teal,
        ),
      ),
      _kpiCard(
        label: 'WORKERS ON DUTY',
        value: '${_summary.workersPresent}',
        trailing: _pill(
          '${_summary.workersAbsent} Absent • ${_summary.workersOnLeave} Leave',
          _indigoSoft,
          _indigo,
        ),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 960) {
              return Row(
                children: [
                  for (int i = 0; i < kpis.length; i++) ...[
                    Expanded(child: kpis[i]),
                    if (i < kpis.length - 1) const SizedBox(width: 14),
                  ],
                ],
              );
            }
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: kpis.map((c) => SizedBox(width: 260, child: c)).toList(),
            );
          },
        ),
        const SizedBox(height: 18),
        if (_loading && _bins.isEmpty && _trips.isEmpty)
          const SizedBox(
            height: 300,
            child: Center(child: CircularProgressIndicator(color: _teal)),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 1020;
              final leftCol = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildBinGisMapCard(),
                  const SizedBox(height: 18),
                  _buildBinClearanceQueueCard(),
                ],
              );
              final rightCol = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildActiveRoundsCard(),
                  const SizedBox(height: 18),
                  _buildCrewAttendanceCard(),
                ],
              );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 58, child: leftCol),
                    const SizedBox(width: 18),
                    Expanded(flex: 42, child: rightCol),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  leftCol,
                  const SizedBox(height: 18),
                  rightCol,
                ],
              );
            },
          ),
      ],
    );
  }

  // ── LEFT TOP: INTERACTIVE BIN & ROUTE GIS MAP ─────────────────────────────
  Widget _buildBinGisMapCard() {
    final pins = _bins.take(8).toList();
    final sel = _resolveSelectedBin();
    final selColor = sel == null
        ? _teal
        : sel.fillLevel.needsClearance
            ? _red
            : sel.fillLevel == BinFillLevel.medium
                ? _amber
                : _teal;
    final selSoft = sel == null
        ? _mintSoft
        : sel.fillLevel.needsClearance
            ? _redSoft
            : sel.fillLevel == BinFillLevel.medium
                ? _amberSoft
                : _mintSoft;

    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.map_outlined, size: 18, color: _teal),
                    SizedBox(width: 8),
                    Text(
                      'Interactive Bin & Route GIS Map',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _legendDot('Empty/Low (<40%)', _teal),
                    _legendDot('Medium (40-74%)', _amber),
                    _legendDot('High/Overflowing (>=75%)', _red),
                    Container(
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () => setState(
                              () =>
                                  _mapZoom = (_mapZoom + 0.15).clamp(0.85, 1.45),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              child: Text('+', style: TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ),
                          Container(width: 1, height: 18, color: _border),
                          InkWell(
                            onTap: () => setState(
                              () =>
                                  _mapZoom = (_mapZoom - 0.15).clamp(0.85, 1.45),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              child: Text('−', style: TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          SizedBox(
            height: 360,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Container(color: const Color(0xFFF1F5FB)),
                ),
                Positioned.fill(
                  child: Transform.scale(
                    scale: _mapZoom,
                    child: CustomPaint(painter: _WasteRouteMapPainter()),
                  ),
                ),
                const Positioned(
                  top: 20,
                  left: 28,
                  child: Text(
                    'R.S. PURAM',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: _textMuted,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                const Positioned(
                  top: 22,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Text(
                      'SAIBABA COLONY',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: _textMuted,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                ),
                const Positioned(
                  top: 48,
                  right: 28,
                  child: Text(
                    'GANDHIPURAM',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: _textMuted,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                const Positioned(
                  bottom: 108,
                  left: 28,
                  child: Text(
                    'VADAVALLI',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: _textMuted,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                const Positioned(
                  bottom: 108,
                  right: 28,
                  child: Text(
                    'SINGANALLUR',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: _textMuted,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                for (int i = 0; i < pins.length; i++)
                  _buildBinPin(pins[i], i, sel?.id),
                if (sel != null)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _surface.withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${sel.binCode} • ${titleCase(sel.binType)} (${NumberFormat('#,##0').format(sel.capacityLitres)} L)',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: _textPrimary,
                                    ),
                                  ),
                                  _pill(
                                    '${sel.fillLevel.wire} ${sel.fillPct}%',
                                    selSoft,
                                    selColor,
                                  ),
                                  _pill(
                                    sel.fillLevel == BinFillLevel.overflowing
                                        ? 'SLA Critical'
                                        : sel.fillLevel.needsClearance
                                            ? 'SLA At Risk'
                                            : 'Normal SLA',
                                    _surfaceMuted,
                                    _textSecondary,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '${sel.wardNumber ?? 'Ward'} • ${sel.landmark ?? 'Coimbatore'}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: _textSecondary,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BinQrIconButton(
                                tooltip: 'Open QR & RFID Sticker',
                                onPressed: () => showBinQrRfidPopup(
                                  context,
                                  bin: sel,
                                  repo: _repo,
                                  onChanged: () => _loadAll(forceRefresh: true),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: () => _openRecordReadingDialog(sel),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _textPrimary,
                                  side: const BorderSide(color: _border),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                ),
                                child: const Text(
                                  'Record Reading',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: () => _markBinEmptied(sel),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _teal,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                ),
                                child: const Text(
                                  'Mark Emptied',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBinPin(WasteBin b, int index, int? selectedId) {
    const offsets = [
      Offset(0.62, 0.25),
      Offset(0.16, 0.38),
      Offset(0.78, 0.56),
      Offset(0.24, 0.62),
      Offset(0.28, 0.28),
      Offset(0.50, 0.20),
      Offset(0.45, 0.48),
      Offset(0.84, 0.28),
    ];
    final pos = offsets[index % offsets.length];
    final isSelected = b.id == selectedId;
    final color = b.fillLevel.needsClearance
        ? _red
        : b.fillLevel == BinFillLevel.medium
            ? _amber
            : _teal;

    return Align(
      alignment: Alignment(pos.dx * 2 - 1, pos.dy * 2 - 1),
      child: GestureDetector(
        onTap: () => setState(() => _selectedBinId = b.id),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: isSelected ? 18 : 14,
              height: isSelected ? 18 : 14,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.4),
                    blurRadius: b.fillLevel == BinFillLevel.overflowing ? 10 : 4,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: _surface.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: isSelected ? color : _border,
                  width: isSelected ? 1.4 : 1,
                ),
              ),
              child: Text(
                b.binCode,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? color : _textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── LEFT BOTTOM: SMART BIN CLEARANCE QUEUE ────────────────────────────────
  Widget _buildBinClearanceQueueCard() {
    final bins = _filteredBins;
    final needsClearanceCount =
        _bins.where((b) => b.fillLevel.needsClearance).length;
    final overflowCount =
        _bins.where((b) => b.fillLevel == BinFillLevel.overflowing).length;
    final normalCount = _bins.length - needsClearanceCount;

    final filters = [
      ('All', 'All (${_bins.length})'),
      ('Needs Clearance', 'Needs Clearance ($needsClearanceCount)'),
      ('Overflowing', 'Overflowing ($overflowCount)'),
      ('Normal', 'Low/Medium ($normalCount)'),
    ];

    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                const Text(
                  'Smart Bin Clearance Queue',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: filters.map((f) {
                    final active = _queueFilter == f.$1;
                    return InkWell(
                      onTap: () => setState(() => _queueFilter = f.$1),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: active ? _teal : _surfaceMuted,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          f.$2,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: active ? Colors.white : _textSecondary,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          Container(
            color: _surfaceMuted,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: const Row(
              children: [
                Expanded(flex: 16, child: _Head('BIN CODE')),
                Expanded(flex: 20, child: _Head('TYPE & CAPACITY')),
                Expanded(flex: 26, child: _Head('WARD & LANDMARK')),
                Expanded(flex: 22, child: _Head('FILL %')),
                Expanded(flex: 16, child: Align(alignment: Alignment.centerRight, child: _Head('ACTION'))),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          if (bins.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'No bins match the current filter.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            ...bins.take(8).map((b) {
              final barColor = b.fillLevel.needsClearance
                  ? _red
                  : b.fillLevel == BinFillLevel.medium
                      ? _indigo
                      : _teal;
              final pillBg = b.fillLevel.needsClearance
                  ? _redSoft
                  : b.fillLevel == BinFillLevel.medium
                      ? _indigoSoft
                      : _tealSoft;
              final pillFg = b.fillLevel.needsClearance
                  ? _red
                  : b.fillLevel == BinFillLevel.medium
                      ? _indigo
                      : _teal;

              return InkWell(
                onTap: () => setState(() => _selectedBinId = b.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: _border, width: 0.7),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 16,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b.binCode,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _textPrimary,
                              ),
                            ),
                            if (b.rfidTagUid != null &&
                                b.rfidTagUid!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                b.rfidTagUid!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: _indigo,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 20,
                        child: Text(
                          '${b.binType} •\n${NumberFormat('#,##0').format(b.capacityLitres)} L',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: _textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 26,
                        child: Text(
                          '${b.wardNumber ?? 'Ward'} • ${b.landmark ?? ''}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: _textPrimary,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 22,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: (b.fillPct / 100).clamp(0.0, 1.0),
                                minHeight: 5,
                                backgroundColor: _surfaceMuted,
                                valueColor: AlwaysStoppedAnimation(barColor),
                              ),
                            ),
                            const SizedBox(height: 5),
                            _pill(
                              '${b.fillPct}% ${b.fillLevel.wire}',
                              pillBg,
                              pillFg,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 16,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BinQrIconButton(
                                onPressed: () => showBinQrRfidPopup(
                                  context,
                                  bin: b,
                                  repo: _repo,
                                  onChanged: () => _loadAll(forceRefresh: true),
                                ),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: () => _openRecordReadingDialog(b),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _teal,
                                  side: const BorderSide(color: _border),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text(
                                  'Update',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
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

  // ── RIGHT TOP: ACTIVE COLLECTION ROUNDS (TODAY) ───────────────────────────
  Widget _buildActiveRoundsCard() {
    final trips = _filteredTrips;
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
            padding: const EdgeInsets.all(16),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                const Text(
                  'Active Collection Rounds (Today)',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: _surfaceMuted,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: ['All Shifts', 'morning', 'afternoon'].map((s) {
                          final active = _shiftFilter == s;
                          final label = s == 'All Shifts'
                              ? s
                              : s[0].toUpperCase() + s.substring(1);
                          return InkWell(
                            onTap: () => setState(() => _shiftFilter = s),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: active ? _surface : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight:
                                      active ? FontWeight.w700 : FontWeight.w500,
                                  color: active ? _teal : _textSecondary,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: _openStartRoundDialog,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _teal,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        '+ Start Round',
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
          const Divider(height: 1, color: _border),
          Padding(
            padding: const EdgeInsets.all(14),
            child: trips.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No collection rounds scheduled for this shift.',
                        style: TextStyle(fontSize: 13, color: _textMuted),
                      ),
                    ),
                  )
                : Column(
                    children: trips.take(4).map((t) {
                      final prog = t.progress;
                      final isDone = t.status == TripStatus.completed;
                      final isBehind = !isDone && prog.band == 'behind';
                      final statusBg = isDone
                          ? _tealSoft
                          : isBehind
                              ? _indigoSoft
                              : _indigoSoft;
                      final statusFg = isDone ? _teal : _indigo;
                      final rCode = _routeCodeFor(
                        t.routeId,
                        fallback: t.routeCode,
                      );

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: _canvas,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    '${t.tripNumber} • $rCode ${t.routeName ?? ''}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: _textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _pill(t.status.wire, statusBg, statusFg),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Vehicle ${t.vehicleNumber ?? 'Assigned'} • Crew: ${t.crewSize ?? 3}${isDone ? ' • ${prog.completed}/${prog.total} stops (100% Complete)' : ''}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _textSecondary,
                              ),
                            ),
                            if (!isDone) ...[
                              const SizedBox(height: 8),
                              Text(
                                '${prog.completed}/${prog.total} stops (${prog.percent}% ${prog.label})',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: isBehind ? _red : _textSecondary,
                                ),
                              ),
                              const SizedBox(height: 5),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: prog.fraction,
                                  minHeight: 6,
                                  backgroundColor: _surfaceMuted,
                                  valueColor: AlwaysStoppedAnimation(
                                    isBehind ? _red : _teal,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  ElevatedButton(
                                    onPressed: () => _completeNextStop(t),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _teal,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: const Text(
                                      'Complete Next Stop',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    onPressed: () =>
                                        _openCloseWeighbridgeDialog(t),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: _textPrimary,
                                      backgroundColor: _surface,
                                      side: const BorderSide(color: _border),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: const Text(
                                      'Close & Weighbridge',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ] else if (t.wasteCollectedKg != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: _mintSoft.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _teal.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.check_circle_outline_rounded,
                                      size: 16,
                                      color: _teal,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${NumberFormat('#,##0').format(t.wasteCollectedKg!.round())} kg total (Wet: ${t.segregatedWetKg?.round() ?? 0} kg • Dry: ${t.segregatedDryKg?.round() ?? 0} kg • ${t.weights?.unaccounted ?? 0} kg unaccounted — ${t.weights?.reconciles == true ? 'Reconciles' : 'Variance'})',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: _teal,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }

  // ── RIGHT BOTTOM: SANITATION CREW SHIFT ATTENDANCE ────────────────────────
  Widget _buildCrewAttendanceCard() {
    final rows = _filteredAttendance;
    final dateStr = _attendance.date.isNotEmpty
        ? _attendance.date
        : DateFormat('yyyy-MM-dd').format(DateTime.now());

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
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sanitation Crew Shift Attendance',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _pill('$dateStr • Morning Shift', _surfaceMuted, _textSecondary),
                    Text(
                      '${_attendance.present} Present • ${_attendance.absent} Absent • ${_attendance.onLeave} Leave',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'No shift attendance logged today.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            ...rows.take(6).map((a) {
              final inStr = a.checkInAt != null
                  ? DateFormat('hh:mm a').format(a.checkInAt!.toLocal())
                  : '—';
              final outStr = a.checkOutAt != null
                  ? ' – ${DateFormat('hh:mm a').format(a.checkOutAt!.toLocal())}'
                  : '';
              final routeCode = _routeCodeFor(a.routeId);
              final isPresent = a.status == AttendanceStatus.present;
              final isHalf = a.status == AttendanceStatus.halfDay;
              final statusBg = isPresent
                  ? _tealSoft
                  : isHalf
                      ? _indigoSoft
                      : _redSoft;
              final statusFg = isPresent
                  ? _teal
                  : isHalf
                      ? _indigo
                      : _red;

              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: _border, width: 0.7),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RichText(
                            text: TextSpan(
                              text: a.workerName,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: _textPrimary,
                              ),
                              children: [
                                TextSpan(
                                  text: a.isContract
                                      ? ' (Contract)'
                                      : ' (Permanent)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w500,
                                    color: _textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$routeCode • $inStr$outStr',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _pill(a.status.wire, statusBg, statusFg),
                    const SizedBox(width: 8),
                    if (a.status == AttendanceStatus.absent)
                      ElevatedButton(
                        onPressed: () => _markWorkerPresent(a),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _teal,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Mark Present',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    else if (a.checkOutAt != null)
                      _pill('Checked Out', _surfaceMuted, _textMuted)
                    else
                      OutlinedButton(
                        onPressed: () => _checkOutWorker(a),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _textPrimary,
                          side: const BorderSide(color: _border),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Check Out',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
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

  // ── SHARED UI HELPERS ─────────────────────────────────────────────────────
  Widget _kpiCard({
    required String label,
    required String value,
    required Widget trailing,
  }) {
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
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _textMuted,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                  height: 1,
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

  Widget _pill(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _legendDot(String text, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 8, color: color),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _textSecondary,
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDeco(String hint, {Widget? prefix}) {
    return InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12.5, color: _textMuted),
      prefixIcon: prefix,
      filled: true,
      fillColor: _surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: Color(0xFF64748B),
        letterSpacing: 0.4,
      ),
    );
  }
}

class _WasteRouteMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFCBD5E1).withValues(alpha: 0.45)
      ..strokeWidth = 1.0;

    const step = 34.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final pts = [
      Offset(size.width * 0.16, size.height * 0.38),
      Offset(size.width * 0.28, size.height * 0.28),
      Offset(size.width * 0.50, size.height * 0.20),
      Offset(size.width * 0.62, size.height * 0.25),
      Offset(size.width * 0.78, size.height * 0.56),
      Offset(size.width * 0.24, size.height * 0.62),
      Offset(size.width * 0.16, size.height * 0.38),
    ];

    final routePaint = Paint()
      ..color = const Color(0xFF0F766E).withValues(alpha: 0.7)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < pts.length - 1; i++) {
      _drawDashedLine(canvas, pts[i], pts[i + 1], routePaint);
    }
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    final dx = p2.dx - p1.dx;
    final dy = p2.dy - p1.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    const dash = 6.0;
    const gap = 4.0;
    double covered = 0;
    while (covered < dist) {
      final start = covered / dist;
      final end = math.min((covered + dash) / dist, 1.0);
      canvas.drawLine(
        Offset(p1.dx + dx * start, p1.dy + dy * start),
        Offset(p1.dx + dx * end, p1.dy + dy * end),
        paint,
      );
      covered += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
