import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/facilities_repository.dart';

class PublicFacilitiesScreen extends StatefulWidget {
  final int initialIndex;

  const PublicFacilitiesScreen({
    super.key,
    this.initialIndex = 0,
  });

  @override
  State<PublicFacilitiesScreen> createState() => _PublicFacilitiesScreenState();
}

class _PublicFacilitiesScreenState extends State<PublicFacilitiesScreen> {
  static const _canvas = Color(0xFFF8FAFC);
  static const _card = Colors.white;
  static const _border = Color(0xFFE2E8F0);
  static const _teal = Color(0xFF0F766E);
  static const _tealSoft = Color(0xFFECFDF5);
  static const _tealText = Color(0xFF047857);
  static const _indigo = Color(0xFF4F46E5);
  static const _indigoSoft = Color(0xFFEEF2FF);
  static const _amber = Color(0xFFD97706);
  static const _amberSoft = Color(0xFFFEF3C7);
  static const _red = Color(0xFFDC2626);
  static const _redSoft = Color(0xFFFEF2F2);
  static const _ink = Color(0xFF0F172A);
  static const _muted = Color(0xFF64748B);

  static const List<({String label, String route, String? typesCsv})> _tabs = [
    (label: 'All Facilities', route: '/facilities', typesCsv: null),
    (
      label: 'Public Parks',
      route: '/facilities/parks',
      typesCsv: FacilityTypes.publicPark,
    ),
    (
      label: 'Bus Stands & Parking',
      route: '/facilities/bus-stands',
      typesCsv: '${FacilityTypes.busStand},${FacilityTypes.parkingLot}',
    ),
    (
      label: 'Govt Offices & Halls',
      route: '/facilities/halls-offices',
      typesCsv:
          '${FacilityTypes.governmentOffice},${FacilityTypes.communityHall}',
    ),
    (
      label: 'Public Markets',
      route: '/facilities/markets',
      typesCsv: FacilityTypes.publicMarket,
    ),
    (
      label: 'Condition & Repair History',
      route: '/facilities/condition-history',
      typesCsv: null,
    ),
  ];

  final _repo = FacilitiesRepository();
  final _searchCtrl = TextEditingController();

  late int _tabIndex;
  String _statusFilter = 'All'; // All | Operational | Needs Attention | Critical
  List<PublicFacility> _allFacilities = const [];
  PublicFacility? _selected;
  FacilityHistoryBundle? _history;
  bool _loading = true;
  bool _loadingHistory = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialIndex.clamp(0, _tabs.length - 1);
    _loadFacilities();
  }

  @override
  void didUpdateWidget(covariant PublicFacilitiesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIdx = widget.initialIndex.clamp(0, _tabs.length - 1);
    if (nextIdx != _tabIndex) {
      setState(() {
        _tabIndex = nextIdx;
        _syncSelectedWithFilter();
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFacilities({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _repo.listFacilities(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _allFacilities = rows;
        _loading = false;
        _syncSelectedWithFilter(keepCurrentIfValid: true);
      });
      if (_selected != null) {
        _loadHistory(_selected!.id, forceRefresh: forceRefresh);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadHistory(int assetId, {bool forceRefresh = false}) async {
    setState(() => _loadingHistory = true);
    try {
      final bundle = await _repo.fetchHistory(
        assetId,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _history = bundle;
        _loadingHistory = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingHistory = false);
    }
  }

  List<PublicFacility> get _filteredFacilities {
    final tabTypes = _tabs[_tabIndex].typesCsv?.split(',');
    final q = _searchCtrl.text.trim().toLowerCase();

    return _allFacilities.where((f) {
      if (tabTypes != null && !tabTypes.contains(f.assetTypeCode)) {
        return false;
      }
      if (_statusFilter == 'Operational' &&
          (!f.isOperational || f.conditionRating < 4)) {
        return false;
      }
      if (_statusFilter == 'Needs Attention' &&
          (f.conditionRating != 3 || !f.isOperational)) {
        return false;
      }
      if (_statusFilter == 'Critical' &&
          (f.isOperational && f.conditionRating >= 3)) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay =
            '${f.name} ${f.assetCode ?? ''} ${f.address ?? ''} ${f.wardLabel} ${f.zoneLabel} ${FacilityTypes.labelOf(f.assetTypeCode)}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  void _syncSelectedWithFilter({bool keepCurrentIfValid = false}) {
    final visible = _filteredFacilities;
    if (visible.isEmpty) {
      _selected = null;
      _history = null;
      return;
    }
    if (keepCurrentIfValid && _selected != null) {
      final match = visible.where((e) => e.id == _selected!.id).toList();
      if (match.isNotEmpty) {
        _selected = match.first;
        return;
      }
    }
    _selected = visible.first;
    _loadHistory(_selected!.id);
  }

  void _selectFacility(PublicFacility facility) {
    setState(() {
      _selected = facility;
      _history = null;
    });
    _loadHistory(facility.id);
  }

  void _switchTab(int index) {
    if (index == _tabIndex) return;
    setState(() {
      _tabIndex = index;
      _syncSelectedWithFilter(keepCurrentIfValid: true);
    });
    context.go(_tabs[index].route);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filteredFacilities;
    final isHistoryView = _tabIndex == 5;

    return Container(
      color: _canvas,
      child: RefreshIndicator(
        color: _teal,
        onRefresh: () => _loadFacilities(forceRefresh: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(visible.length),
              const SizedBox(height: 14),
              _buildModuleTabs(),
              const SizedBox(height: 16),
              _buildKpiRow(visible),
              const SizedBox(height: 18),
              if (_loading && _allFacilities.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 80),
                  child: Center(
                    child: CircularProgressIndicator(color: _teal),
                  ),
                )
              else if (_error != null && _allFacilities.isEmpty)
                _buildErrorBanner(_error!)
              else if (isHistoryView)
                _buildConditionHistoryLayout(visible)
              else
                _buildConsoleLayout(visible),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(int count) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 920;
        final titleCol = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Public Facilities & Civic Assets',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _tealSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircleAvatar(radius: 3.5, backgroundColor: _teal),
                      const SizedBox(width: 6),
                      Text(
                        '$count Active Records',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _tealText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Parks, Bus Stands & Parking Bays, Government Offices, Community Halls, Public Markets & Repair Audits',
              style: TextStyle(fontSize: 13, color: _muted),
            ),
          ],
        );

        final controls = Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 240,
              height: 38,
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {
                  _syncSelectedWithFilter(keepCurrentIfValid: true);
                }),
                style: const TextStyle(fontSize: 13, color: _ink),
                decoration: InputDecoration(
                  hintText: 'Search park, bus stand, ward...',
                  hintStyle: const TextStyle(fontSize: 12.5, color: _muted),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: _muted,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: _border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: const BorderSide(color: _teal, width: 1.4),
                  ),
                ),
              ),
            ),
            _buildStatusFilterChipGroup(),
            OutlinedButton.icon(
              onPressed: () => _loadFacilities(forceRefresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Refresh'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _ink,
                backgroundColor: Colors.white,
                side: const BorderSide(color: _border),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _openAddFacilityDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Facility'),
              style: FilledButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
          ],
        );

        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleCol,
              const SizedBox(height: 12),
              controls,
            ],
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(child: titleCol),
            const SizedBox(width: 16),
            controls,
          ],
        );
      },
    );
  }

  Widget _buildStatusFilterChipGroup() {
    const filters = ['All', 'Operational', 'Needs Attention', 'Critical'];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: filters.map((f) {
          final active = _statusFilter == f;
          return InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () => setState(() {
              _statusFilter = f;
              _syncSelectedWithFilter(keepCurrentIfValid: true);
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: active ? _teal : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                f,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : _muted,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildModuleTabs() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(_tabs.length, (i) {
        final active = i == _tabIndex;
        return InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => _switchTab(i),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            decoration: BoxDecoration(
              color: active ? _teal : Colors.white,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: active ? _teal : _border),
            ),
            child: Text(
              _tabs[i].label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : _ink,
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildKpiRow(List<PublicFacility> visible) {
    final total = visible.length;
    final operational = visible.where((f) => f.isOperational).length;
    final critical =
        visible.where((f) => !f.isOperational || f.conditionRating <= 2).length;
    final avgHygiene = total == 0
        ? 0
        : (visible.fold<int>(0, (s, f) => s + f.cleanlinessScore) / total)
            .round();

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900 ? 4 : 2;
        final width = (constraints.maxWidth - (14 * (cols - 1))) / cols;
        final cards = [
          _KpiCard(
            title: 'MANAGED FACILITIES',
            value: '$total',
            badgeText: _tabs[_tabIndex].label,
            badgeBg: _tealSoft,
            badgeFg: _tealText,
            icon: Icons.domain_verification_rounded,
            iconColor: _teal,
          ),
          _KpiCard(
            title: 'OPERATIONAL UPTIME',
            value: '$operational / $total',
            badgeText: total == 0
                ? '0%'
                : '${((operational / total) * 100).round()}% open',
            badgeBg: _indigoSoft,
            badgeFg: _indigo,
            icon: Icons.check_circle_outline_rounded,
            iconColor: _indigo,
          ),
          _KpiCard(
            title: 'AVG HYGIENE & CONDITION',
            value: '$avgHygiene%',
            badgeText: avgHygiene >= 80 ? 'On Standard' : 'Review Due',
            badgeBg: avgHygiene >= 80 ? _tealSoft : _amberSoft,
            badgeFg: avgHygiene >= 80 ? _tealText : _amber,
            icon: Icons.cleaning_services_rounded,
            iconColor: avgHygiene >= 80 ? _teal : _amber,
          ),
          _KpiCard(
            title: 'REPAIR / HYGIENE ALERTS',
            value: '$critical',
            badgeText: critical == 0 ? 'All Clear' : 'Action Needed',
            badgeBg: critical == 0 ? _tealSoft : _redSoft,
            badgeFg: critical == 0 ? _tealText : _red,
            icon: Icons.build_circle_outlined,
            iconColor: critical == 0 ? _teal : _red,
          ),
        ];

        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: cards
              .map((c) => SizedBox(width: width, child: c))
              .toList(),
        );
      },
    );
  }

  Widget _buildConsoleLayout(List<PublicFacility> visible) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1040;
        final registry = _buildRegistryCard(visible);
        final inspector = _buildFacilityInspectorCard();

        if (!wide) {
          return Column(
            children: [
              registry,
              const SizedBox(height: 16),
              inspector,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 6, child: registry),
            const SizedBox(width: 16),
            Expanded(flex: 4, child: inspector),
          ],
        );
      },
    );
  }

  Widget _buildRegistryCard(List<PublicFacility> visible) {
    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_tabs[_tabIndex].label} Registry',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Click any facility row to inspect hygiene checklist & repair timeline • Showing ${visible.length}',
                      style: const TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => _switchTab(5),
                icon: const Icon(Icons.history_rounded, size: 16),
                label: const Text('Full Repair Ledger'),
                style: TextButton.styleFrom(foregroundColor: _teal),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (visible.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 42),
              decoration: BoxDecoration(
                color: _canvas,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: const Column(
                children: [
                  Icon(Icons.domain_disabled_rounded, size: 32, color: _muted),
                  SizedBox(height: 8),
                  Text(
                    'No matching civic facilities found',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: [
                // Static Header Row (non-scrolling fixed proportional grid)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: const BoxDecoration(
                    color: _canvas,
                    border: Border(
                      top: BorderSide(color: _border),
                      bottom: BorderSide(color: _border),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          'FACILITY',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          'TYPE & WARD',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          'CONDITION',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            'ACTION',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: _muted,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ...visible.map((f) {
                  final selected = _selected?.id == f.id;
                  return InkWell(
                    onTap: () => _selectFacility(f),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? _tealSoft : Colors.white,
                        border: Border(
                          left: BorderSide(
                            color: selected ? _teal : Colors.transparent,
                            width: 3,
                          ),
                          bottom: const BorderSide(color: _border),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  f.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  f.assetCode ?? '#${f.id}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _muted,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _TypePill(assetTypeCode: f.assetTypeCode),
                                const SizedBox(height: 4),
                                Text(
                                  f.wardLabel.isNotEmpty
                                      ? f.wardLabel
                                      : (f.address ?? '-'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: _muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _StatusBadge(facility: f),
                                const SizedBox(height: 4),
                                Text(
                                  '${f.conditionRating}/5 • Hygiene ${f.cleanlinessScore}%',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton(
                                onPressed: () => _openLogConditionDialog(f),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _teal,
                                  side: const BorderSide(
                                    color: Color(0xFF99F6E4),
                                  ),
                                  backgroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                ),
                                child: const Text(
                                  'Log Check',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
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
        ],
      ),
    );
  }

  Widget _buildFacilityInspectorCard() {
    final f = _selected;
    if (f == null) {
      return Container(
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        padding: const EdgeInsets.all(24),
        child: const Center(
          child: Text(
            'Select a facility to inspect maintenance details and audit history.',
            style: TextStyle(fontSize: 13, color: _muted),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final checklist = f.customData['checklist'];
    final checkEntries = checklist is Map
        ? checklist.entries
            .map((e) => MapEntry(e.key.toString(), e.value == true))
            .toList()
        : <MapEntry<String, bool>>[];

    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _TypePill(assetTypeCode: f.assetTypeCode),
              const Spacer(),
              _StatusBadge(facility: f),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            f.name,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${f.assetCode ?? ''} • ${f.address ?? '-'}',
            style: const TextStyle(fontSize: 12.5, color: _muted),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _canvas,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    label: 'Condition Score',
                    value: '${f.conditionRating} / 5',
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'Hygiene Rating',
                    value: '${f.cleanlinessScore}%',
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'Caretaker',
                    value: f.caretaker.isNotEmpty ? f.caretaker : 'Assigned JE',
                  ),
                ),
              ],
            ),
          ),
          if (f.notes != null && f.notes!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              f.notes!,
              style: const TextStyle(fontSize: 12.5, color: _ink, height: 1.4),
            ),
          ],
          if (checkEntries.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'LATEST MAINTENANCE & HYGIENE CHECKLIST',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: _muted,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: checkEntries.map((item) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: item.value ? _tealSoft : _redSoft,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: item.value
                          ? const Color(0xFFA7F3D0)
                          : const Color(0xFFFECACA),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        item.value
                            ? Icons.check_circle_rounded
                            : Icons.error_outline_rounded,
                        size: 14,
                        color: item.value ? _tealText : _red,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _humanizeKey(item.key),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: item.value ? _tealText : _red,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _openLogConditionDialog(f),
                  icon: const Icon(Icons.fact_check_outlined, size: 17),
                  label: const Text('Log Maintenance / Hygiene'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _teal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'RECENT CONDITION & REPAIR LOGS',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: _muted,
                  letterSpacing: 0.5,
                ),
              ),
              if (_loadingHistory)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _teal,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _buildInspectionTimelinePreview(),
        ],
      ),
    );
  }

  Widget _buildInspectionTimelinePreview({int maxItems = 4}) {
    final inspections = _history?.inspections ?? const [];
    if (_loadingHistory && inspections.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Text(
            'Loading inspection logs...',
            style: TextStyle(fontSize: 12.5, color: _muted),
          ),
        ),
      );
    }
    if (inspections.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'No inspections or repairs recorded yet for this asset.',
          style: TextStyle(fontSize: 12.5, color: _muted),
        ),
      );
    }

    return Column(
      children: inspections.take(maxItems).map((rec) {
        final ok = rec.status == 'completed';
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _canvas,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: ok ? _tealSoft : _amberSoft,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      rec.actionType,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: ok ? _tealText : _amber,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (rec.costInr != null && rec.costInr! > 0)
                    Text(
                      '₹${rec.costInr}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  if (rec.costInr != null && rec.costInr! > 0)
                    const SizedBox(width: 8),
                  Text(
                    _formatDate(rec.inspectedAt),
                    style: const TextStyle(fontSize: 11, color: _muted),
                  ),
                ],
              ),
              if (rec.remarks != null && rec.remarks!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  rec.remarks!,
                  style: const TextStyle(fontSize: 12.5, color: _ink),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                'Officer: ${rec.inspectorName}${rec.overallScore != null ? ' • Score ${rec.overallScore}/100' : ''}',
                style: const TextStyle(fontSize: 11, color: _muted),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildConditionHistoryLayout(List<PublicFacility> visible) {
    final f = _selected;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 980;
        final assetPickerCard = Container(
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Select Asset for Lifecycle Audit',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 10),
              ...visible.map((item) {
                final active = item.id == f?.id;
                return InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => _selectFacility(item),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: active ? _tealSoft : _canvas,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: active ? _teal : _border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.assetCode ?? ''} • ${FacilityTypes.labelOf(item.assetTypeCode)}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _StatusBadge(facility: item),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        );

        final detailLedger = f == null
            ? const SizedBox.shrink()
            : Container(
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _border),
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${f.name} — Condition & Repair History',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${f.assetCode ?? ''} • ${f.address ?? '-'}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => _openLogConditionDialog(f),
                          icon: const Icon(Icons.add_task_rounded, size: 16),
                          label: const Text('Log Repair / Audit'),
                          style: FilledButton.styleFrom(
                            backgroundColor: _teal,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildInspectionTimelinePreview(maxItems: 25),
                    if ((_history?.auditLogs ?? const []).isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'SYSTEM AUDIT TRAIL',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: _muted,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._history!.auditLogs.take(10).map(
                        (a) => ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                          ),
                          leading: const Icon(
                            Icons.verified_user_outlined,
                            size: 16,
                            color: _indigo,
                          ),
                          title: Text(
                            '${a.action} • ${a.actorName}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                          trailing: Text(
                            _formatDate(a.createdAt),
                            style: const TextStyle(
                              fontSize: 11,
                              color: _muted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );

        if (!wide) {
          return Column(
            children: [
              assetPickerCard,
              const SizedBox(height: 16),
              detailLedger,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 4, child: assetPickerCard),
            const SizedBox(width: 16),
            Expanded(flex: 6, child: detailLedger),
          ],
        );
      },
    );
  }

  Widget _buildErrorBanner(String msg) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _redSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: _red),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Unable to load facilities: $msg',
              style: const TextStyle(fontSize: 13, color: _red),
            ),
          ),
          TextButton(
            onPressed: () => _loadFacilities(forceRefresh: true),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddFacilityDialog() async {
    String selectedType = _tabs[_tabIndex].typesCsv?.split(',').first ??
        FacilityTypes.publicPark;
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final wardCtrl = TextEditingController();
    final caretakerCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    int conditionRating = 4;
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('Add Civic Facility Asset'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'Facility Category',
                      border: OutlineInputBorder(),
                    ),
                    items: FacilityTypes.allCodes
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(FacilityTypes.labelOf(c)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedType = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: codeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Asset Code (e.g. FAC-PRK-003)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: wardCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Ward (e.g. Ward 14)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Facility Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: addressCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Street / Locality Address',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: caretakerCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Caretaker / Sanitary Officer',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text('Initial Condition Rating:'),
                      const SizedBox(width: 12),
                      DropdownButton<int>(
                        value: conditionRating,
                        items: [1, 2, 3, 4, 5]
                            .map(
                              (n) => DropdownMenuItem(
                                value: n,
                                child: Text('$n / 5'),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setDialogState(() => conditionRating = v);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes / Maintenance Scope',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _teal),
              onPressed: saving
                  ? null
                  : () async {
                      if (codeCtrl.text.trim().isEmpty ||
                          nameCtrl.text.trim().isEmpty ||
                          addressCtrl.text.trim().isEmpty) {
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        await _repo.createFacility(
                          assetTypeCode: selectedType,
                          assetCode: codeCtrl.text.trim(),
                          name: nameCtrl.text.trim(),
                          address: addressCtrl.text.trim(),
                          conditionRating: conditionRating,
                          notes: notesCtrl.text.trim(),
                          customData: {
                            'ward': wardCtrl.text.trim(),
                            'caretaker': caretakerCtrl.text.trim(),
                            'cleanliness_score': conditionRating * 20,
                            'last_service_date': DateTime.now()
                                .toIso8601String()
                                .split('T')
                                .first,
                          },
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed to create asset: $e')),
                          );
                        }
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Create Facility'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      _loadFacilities(forceRefresh: true);
    }
  }

  Future<void> _openLogConditionDialog(PublicFacility f) async {
    int conditionRating = f.conditionRating.clamp(1, 5);
    bool isOperational = f.isOperational;
    String actionType = 'Routine Maintenance';
    final summaryCtrl = TextEditingController();
    final costCtrl = TextEditingController();
    final cleanlinessCtrl = TextEditingController(
      text: f.cleanlinessScore.toString(),
    );
    final rawChecklist = f.customData['checklist'];
    final Map<String, bool> checklist = rawChecklist is Map
        ? rawChecklist.map((k, v) => MapEntry(k.toString(), v == true))
        : {
            'surface_cleanliness_ok': true,
            'lighting_and_safety_ok': true,
            'water_and_restrooms_ok': true,
          };
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          title: Text('Log Condition & Repair — ${f.name}'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: actionType,
                    decoration: const InputDecoration(
                      labelText: 'Maintenance / Inspection Action',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      'Routine Maintenance',
                      'Hygiene & Sanitization',
                      'Equipment Repair',
                      'Structural Work',
                      'Safety Audit',
                    ]
                        .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => actionType = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: conditionRating,
                          decoration: const InputDecoration(
                            labelText: 'Condition (1-5)',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 5, child: Text('5 - Excellent')),
                            DropdownMenuItem(value: 4, child: Text('4 - Good')),
                            DropdownMenuItem(
                              value: 3,
                              child: Text('3 - Needs Attention'),
                            ),
                            DropdownMenuItem(value: 2, child: Text('2 - Poor')),
                            DropdownMenuItem(value: 1, child: Text('1 - Critical')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() => conditionRating = v);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: cleanlinessCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Hygiene Score (0-100)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: costCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Repair / Service Cost (₹ INR)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Operational',
                            style: TextStyle(fontSize: 13),
                          ),
                          activeThumbColor: _teal,
                          value: isOperational,
                          onChanged: (v) =>
                              setDialogState(() => isOperational = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Checklist Items',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _muted,
                    ),
                  ),
                  ...checklist.entries.map(
                    (entry) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeColor: _teal,
                      title: Text(
                        _humanizeKey(entry.key),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      value: entry.value,
                      onChanged: (v) => setDialogState(
                        () => checklist[entry.key] = v ?? false,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: summaryCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Work Summary / Inspection Remarks',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _teal),
              onPressed: saving
                  ? null
                  : () async {
                      if (summaryCtrl.text.trim().isEmpty) return;
                      setDialogState(() => saving = true);
                      try {
                        final hygiene = int.tryParse(cleanlinessCtrl.text.trim());
                        final cost = num.tryParse(costCtrl.text.trim());
                        await _repo.logConditionOrRepair(
                          f.id,
                          conditionRating: conditionRating,
                          isOperational: isOperational,
                          actionType: actionType,
                          summary: summaryCtrl.text.trim(),
                          costInr: cost,
                          cleanlinessScore: hygiene?.clamp(0, 100),
                          checklistResults: checklist,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed to log check: $e')),
                          );
                        }
                      }
                    },
              child: Text(saving ? 'Submitting...' : 'Save Condition Log'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      await _loadFacilities(forceRefresh: true);
      await _loadHistory(f.id, forceRefresh: true);
    }
  }

  static String _humanizeKey(String raw) {
    return raw
        .split('_')
        .where((s) => s.isNotEmpty)
        .map((s) => '${s[0].toUpperCase()}${s.substring(1)}')
        .join(' ');
  }

  static String _formatDate(DateTime? d) {
    if (d == null) return '-';
    final local = d.toLocal();
    final mm = local.month.toString().padLeft(2, '0');
    final dd = local.day.toString().padLeft(2, '0');
    return '${local.year}-$mm-$dd';
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String badgeText;
  final Color badgeBg;
  final Color badgeFg;
  final IconData icon;
  final Color iconColor;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.badgeText,
    required this.badgeBg,
    required this.badgeFg,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF64748B),
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              Icon(icon, size: 17, color: iconColor),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: badgeFg,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TypePill extends StatelessWidget {
  final String assetTypeCode;

  const _TypePill({required this.assetTypeCode});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        FacilityTypes.labelOf(assetTypeCode),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Color(0xFF4F46E5),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final PublicFacility facility;

  const _StatusBadge({required this.facility});

  @override
  Widget build(BuildContext context) {
    late Color bg;
    late Color fg;
    if (!facility.isOperational || facility.conditionRating <= 2) {
      bg = const Color(0xFFFEF2F2);
      fg = const Color(0xFFDC2626);
    } else if (facility.conditionRating == 3) {
      bg = const Color(0xFFFEF3C7);
      fg = const Color(0xFFD97706);
    } else {
      bg = const Color(0xFFECFDF5);
      fg = const Color(0xFF047857);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        facility.conditionStatusLabel,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;

  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }
}
