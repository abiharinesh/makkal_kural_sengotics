import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../facilities/data/facilities_repository.dart';

class AssetLifecycleAmenitiesScreen extends StatefulWidget {
  final int initialIndex;

  const AssetLifecycleAmenitiesScreen({
    super.key,
    this.initialIndex = 0,
  });

  @override
  State<AssetLifecycleAmenitiesScreen> createState() =>
      _AssetLifecycleAmenitiesScreenState();
}

class _AssetLifecycleAmenitiesScreenState
    extends State<AssetLifecycleAmenitiesScreen> {
  static const _canvas = Color(0xFFF8FAFC);
  static const _card = Colors.white;
  static const _border = Color(0xFFE2E8F0);
  static const _teal = Color(0xFF0F766E);
  static const _tealSoft = Color(0xFFECFDF5);
  static const _tealText = Color(0xFF047857);
  static const _indigo = Color(0xFF4F46E5);
  static const _indigoSoft = Color(0xFFEEF2FF);
  static const _sky = Color(0xFF0284C7);
  static const _skySoft = Color(0xFFE0F2FE);
  static const _amber = Color(0xFFD97706);
  static const _amberSoft = Color(0xFFFEF3C7);
  static const _red = Color(0xFFDC2626);
  static const _redSoft = Color(0xFFFEF2F2);
  static const _ink = Color(0xFF0F172A);
  static const _muted = Color(0xFF64748B);

  static const _stages = [
    'commissioned',
    'in_service',
    'preventive_maintenance',
    'under_repair',
    'replacement_due',
    'decommissioned',
  ];

  static const List<({String label, String route, String? typesCsv})> _tabs = [
    (label: 'Lifecycle Matrix', route: '/asset-lifecycle', typesCsv: null),
    (
      label: 'Drinking Water Points',
      route: '/asset-lifecycle/drinking-water',
      typesCsv: FacilityTypes.drinkingWaterPoint,
    ),
    (
      label: 'Public Toilets',
      route: '/asset-lifecycle/public-toilets',
      typesCsv: FacilityTypes.publicToilet,
    ),
    (
      label: 'Overhaul & Replacement',
      route: '/asset-lifecycle/overhauls',
      typesCsv: null,
    ),
  ];

  final _repo = FacilitiesRepository();
  final _searchCtrl = TextEditingController();

  late int _tabIndex;
  String _stageFilter = 'All';
  List<PublicFacility> _allAssets = const [];
  PublicFacility? _selected;
  FacilityHistoryBundle? _history;
  bool _loading = true;
  bool _loadingHistory = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialIndex.clamp(0, _tabs.length - 1);
    _loadAssets();
  }

  @override
  void didUpdateWidget(covariant AssetLifecycleAmenitiesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIdx = widget.initialIndex.clamp(0, _tabs.length - 1);
    if (nextIdx != _tabIndex) {
      setState(() {
        _tabIndex = nextIdx;
        _syncSelected(keepCurrentIfValid: true);
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAssets({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _repo.listFacilities(
        includeAllTypes: true,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _allAssets = rows;
        _loading = false;
        _syncSelected(keepCurrentIfValid: true);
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

  List<PublicFacility> get _visibleAssets {
    final typeCsv = _tabs[_tabIndex].typesCsv;
    final types = typeCsv?.split(',');
    final q = _searchCtrl.text.trim().toLowerCase();

    final list = _allAssets.where((a) {
      if (types != null && !types.contains(a.assetTypeCode)) return false;
      if (_stageFilter != 'All' && a.lifecycleStage != _stageFilter) {
        return false;
      }
      if (_tabIndex == 3 && _stageFilter == 'All') {
        // Prioritise assets needing maintenance/replacement/decommissioned first, still show all
      }
      if (q.isNotEmpty) {
        final hay =
            '${a.name} ${a.assetCode ?? ''} ${a.address ?? ''} ${a.wardLabel} ${a.manufacturer ?? ''} ${a.serialNumber ?? ''} ${FacilityTypes.labelOf(a.assetTypeCode)}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    if (_tabIndex == 3) {
      const rank = {
        'replacement_due': 0,
        'under_repair': 1,
        'preventive_maintenance': 2,
        'decommissioned': 3,
        'commissioned': 4,
        'in_service': 5,
      };
      list.sort(
        (x, y) => (rank[x.lifecycleStage] ?? 9).compareTo(
          rank[y.lifecycleStage] ?? 9,
        ),
      );
    }
    return list;
  }

  void _syncSelected({bool keepCurrentIfValid = false}) {
    final visible = _visibleAssets;
    if (visible.isEmpty) {
      _selected = null;
      _history = null;
      return;
    }
    if (keepCurrentIfValid && _selected != null) {
      final hit = visible.where((e) => e.id == _selected!.id).toList();
      if (hit.isNotEmpty) {
        _selected = hit.first;
        return;
      }
    }
    _selected = visible.first;
    _loadHistory(_selected!.id);
  }

  void _selectAsset(PublicFacility asset) {
    setState(() {
      _selected = asset;
      _history = null;
    });
    _loadHistory(asset.id);
  }

  void _switchTab(int index) {
    if (index == _tabIndex) return;
    setState(() {
      _tabIndex = index;
      _stageFilter = 'All';
      _syncSelected(keepCurrentIfValid: false);
    });
    context.go(_tabs[index].route);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleAssets;

    return Container(
      color: _canvas,
      child: RefreshIndicator(
        color: _teal,
        onRefresh: () => _loadAssets(forceRefresh: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(visible.length),
              const SizedBox(height: 14),
              _buildTabs(),
              const SizedBox(height: 16),
              _buildKpiRow(visible),
              const SizedBox(height: 18),
              if (_loading && _allAssets.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 80),
                  child: Center(
                    child: CircularProgressIndicator(color: _teal),
                  ),
                )
              else if (_error != null && _allAssets.isEmpty)
                _buildErrorBanner(_error!)
              else if (_tabIndex == 3)
                _buildOverhaulLedgerLayout(visible)
              else
                _buildSplitConsole(visible),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(int count) {
    final (title, subtitle, addLabel) = switch (_tabIndex) {
      1 => (
          'Public Drinking Water Points',
          'Smart RO Water ATMs, UV Kiosks & Borewell Taps — TDS quality, chlorine residual & filter maintenance',
          'Add Water Point',
        ),
      2 => (
          'Public Toilets & SBM Complexes',
          'Community Sanitary Blocks, e-Toilets & Market Washrooms — cleanliness audits, water tanks & shifts',
          'Add Public Toilet',
        ),
      3 => (
          'Asset Overhaul & Replacement Plan',
          'Capital replacement budget, preventive overhauls, warranty expiry & decommissioning ledger',
          'Register Asset',
        ),
      _ => (
          'Asset Lifecycle & Public Amenities',
          'End-to-end municipal asset lifecycle stages, warranty tracking, drinking water points & public toilets',
          'Register Asset',
        ),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 940;
        final heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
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
                  child: Text(
                    '$count Assets Live',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: _tealText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 13, color: _muted),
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
                  _syncSelected(keepCurrentIfValid: true);
                }),
                style: const TextStyle(fontSize: 13, color: _ink),
                decoration: InputDecoration(
                  hintText: 'Search code, model, ward...',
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
            OutlinedButton.icon(
              onPressed: () => _loadAssets(forceRefresh: true),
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
              onPressed: _openRegisterAssetDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(addLabel),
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
              heading,
              const SizedBox(height: 12),
              controls,
            ],
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(child: heading),
            const SizedBox(width: 16),
            controls,
          ],
        );
      },
    );
  }

  Widget _buildTabs() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(_tabs.length, (i) {
            final active = i == _tabIndex;
            return InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: () => _switchTab(i),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 8,
                ),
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
        ),
        _buildStageFilterDropdown(),
      ],
    );
  }

  Widget _buildStageFilterDropdown() {
    final items = ['All', ..._stages];
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: _border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _stageFilter,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: _ink,
          ),
          items: items
              .map(
                (s) => DropdownMenuItem(
                  value: s,
                  child: Text(s == 'All' ? 'All Lifecycle Stages' : _stageLabel(s)),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) {
              setState(() {
                _stageFilter = v;
                _syncSelected(keepCurrentIfValid: true);
              });
            }
          },
        ),
      ),
    );
  }

  Widget _buildKpiRow(List<PublicFacility> visible) {
    final total = visible.length;
    late List<_LifecycleKpiCard> cards;

    if (_tabIndex == 1) {
      // Drinking Water Points KPIs
      final operational = visible.where((a) => a.isOperational).length;
      final tdsItems = visible.where((a) => a.tdsPpm != null).toList();
      final avgTds = tdsItems.isEmpty
          ? 0
          : (tdsItems.fold<int>(0, (s, a) => s + (a.tdsPpm ?? 0)) /
                  tdsItems.length)
              .round();
      final alerts = visible
          .where((a) => !a.isOperational || (a.tdsPpm ?? 0) > 150)
          .length;
      final avgScore = total == 0
          ? 0
          : (visible.fold<int>(0, (s, a) => s + a.cleanlinessScore) / total)
              .round();
      cards = [
        _LifecycleKpiCard(
          title: 'DRINKING WATER POINTS',
          value: '$total',
          badgeText: '$operational Active',
          badgeBg: _skySoft,
          badgeFg: _sky,
          icon: Icons.water_drop_rounded,
          iconColor: _sky,
        ),
        _LifecycleKpiCard(
          title: 'AVG RO TDS LEVEL',
          value: '$avgTds ppm',
          badgeText: avgTds <= 150 ? 'IS 10500 Safe' : 'Filter Check Due',
          badgeBg: avgTds <= 150 ? _tealSoft : _amberSoft,
          badgeFg: avgTds <= 150 ? _tealText : _amber,
          icon: Icons.science_outlined,
          iconColor: _teal,
        ),
        _LifecycleKpiCard(
          title: 'KIOSK HYGIENE SCORE',
          value: '$avgScore%',
          badgeText: avgScore >= 80 ? 'Standard Met' : 'Sanitize Due',
          badgeBg: avgScore >= 80 ? _tealSoft : _amberSoft,
          badgeFg: avgScore >= 80 ? _tealText : _amber,
          icon: Icons.verified_outlined,
          iconColor: _indigo,
        ),
        _LifecycleKpiCard(
          title: 'WATER QUALITY / PUMP ALERTS',
          value: '$alerts',
          badgeText: alerts == 0 ? 'All Nominal' : 'Repair / Flush',
          badgeBg: alerts == 0 ? _tealSoft : _redSoft,
          badgeFg: alerts == 0 ? _tealText : _red,
          icon: Icons.warning_amber_rounded,
          iconColor: alerts == 0 ? _teal : _red,
        ),
      ];
    } else if (_tabIndex == 2) {
      // Public Toilets KPIs
      final operational = visible.where((a) => a.isOperational).length;
      final cubicles = visible.fold<int>(0, (s, a) => s + (a.cubiclesTotal ?? 0));
      final lowWater = visible.where((a) => (a.waterTankPct ?? 100) < 50).length;
      final avgSbm = total == 0
          ? 0
          : (visible.fold<int>(0, (s, a) => s + a.cleanlinessScore) / total)
              .round();
      cards = [
        _LifecycleKpiCard(
          title: 'PUBLIC TOILET UNITS',
          value: '$total',
          badgeText: '$operational Open',
          badgeBg: _tealSoft,
          badgeFg: _tealText,
          icon: Icons.wc_rounded,
          iconColor: _teal,
        ),
        _LifecycleKpiCard(
          title: 'TOTAL CUBICLE BAYS',
          value: '$cubicles',
          badgeText: 'SBM Certified',
          badgeBg: _indigoSoft,
          badgeFg: _indigo,
          icon: Icons.meeting_room_outlined,
          iconColor: _indigo,
        ),
        _LifecycleKpiCard(
          title: 'AVG SBM CLEANLINESS',
          value: '$avgSbm%',
          badgeText: avgSbm >= 80 ? 'ODF++ Compliant' : 'Deep Clean Due',
          badgeBg: avgSbm >= 80 ? _tealSoft : _amberSoft,
          badgeFg: avgSbm >= 80 ? _tealText : _amber,
          icon: Icons.cleaning_services_rounded,
          iconColor: _teal,
        ),
        _LifecycleKpiCard(
          title: 'TANK WATER / OVERHAUL ALERTS',
          value: '$lowWater',
          badgeText: lowWater == 0 ? 'Tank Supply OK' : 'Refill / Repair',
          badgeBg: lowWater == 0 ? _tealSoft : _redSoft,
          badgeFg: lowWater == 0 ? _tealText : _red,
          icon: Icons.water_damage_outlined,
          iconColor: lowWater == 0 ? _teal : _red,
        ),
      ];
    } else {
      // Lifecycle Matrix & Overhaul KPIs
      final inService =
          visible.where((a) => a.lifecycleStage == 'in_service' || a.lifecycleStage == 'commissioned').length;
      final maintenance = visible
          .where((a) =>
              a.lifecycleStage == 'preventive_maintenance' ||
              a.lifecycleStage == 'under_repair')
          .length;
      final replaceDue = visible
          .where((a) =>
              a.lifecycleStage == 'replacement_due' ||
              a.lifecycleStage == 'decommissioned')
          .length;
      final replaceCost = visible
          .where((a) =>
              a.lifecycleStage == 'under_repair' ||
              a.lifecycleStage == 'replacement_due')
          .fold<num>(0, (s, a) => s + a.replacementCostInr);
      final fmt = NumberFormat.compactCurrency(
        locale: 'en_IN',
        symbol: '₹',
      );
      cards = [
        _LifecycleKpiCard(
          title: 'TRACKED LIFECYCLE ASSETS',
          value: '$total',
          badgeText: 'Coimbatore Grid',
          badgeBg: _indigoSoft,
          badgeFg: _indigo,
          icon: Icons.inventory_2_outlined,
          iconColor: _indigo,
        ),
        _LifecycleKpiCard(
          title: 'COMMISSIONED & IN SERVICE',
          value: '$inService',
          badgeText: total == 0 ? '0%' : '${((inService / total) * 100).round()}% healthy',
          badgeBg: _tealSoft,
          badgeFg: _tealText,
          icon: Icons.autorenew_rounded,
          iconColor: _teal,
        ),
        _LifecycleKpiCard(
          title: 'SERVICE / UNDER REPAIR',
          value: '$maintenance',
          badgeText: maintenance == 0 ? 'None queued' : 'Active Work Orders',
          badgeBg: maintenance == 0 ? _tealSoft : _amberSoft,
          badgeFg: maintenance == 0 ? _tealText : _amber,
          icon: Icons.build_outlined,
          iconColor: maintenance == 0 ? _teal : _amber,
        ),
        _LifecycleKpiCard(
          title: 'REPLACEMENT / CAPEX QUEUE',
          value: fmt.format(replaceCost),
          badgeText: '$replaceDue End-of-Life',
          badgeBg: replaceDue == 0 ? _tealSoft : _redSoft,
          badgeFg: replaceDue == 0 ? _tealText : _red,
          icon: Icons.currency_rupee_rounded,
          iconColor: replaceDue == 0 ? _teal : _red,
        ),
      ];
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900 ? 4 : 2;
        final width = (constraints.maxWidth - (14 * (cols - 1))) / cols;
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

  Widget _buildSplitConsole(List<PublicFacility> visible) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1040;
        final tableCard = _buildAssetsTableCard(visible);
        final inspectorCard = _buildLifecycleInspectorCard();

        if (!wide) {
          return Column(
            children: [
              tableCard,
              const SizedBox(height: 16),
              inspectorCard,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 6, child: tableCard),
            const SizedBox(width: 16),
            Expanded(flex: 4, child: inspectorCard),
          ],
        );
      },
    );
  }

  Widget _buildAssetsTableCard(List<PublicFacility> visible) {
    final thirdColLabel = switch (_tabIndex) {
      1 => 'WATER QUALITY (TDS)',
      2 => 'TANK & SBM SCORE',
      _ => 'WARRANTY & LIFE',
    };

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
                      'Click any asset row to view lifecycle timeline & inspection logs • Showing ${visible.length}',
                      style: const TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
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
              child: const Center(
                child: Text(
                  'No assets match this lifecycle or category filter.',
                  style: TextStyle(fontSize: 13, color: _muted),
                ),
              ),
            )
          else
            Column(
              children: [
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
                  child: Row(
                    children: [
                      const Expanded(
                        flex: 3,
                        child: Text(
                          'ASSET & MODEL',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      const Expanded(
                        flex: 2,
                        child: Text(
                          'CATEGORY & WARD',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          thirdColLabel,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      const Expanded(
                        flex: 2,
                        child: Text(
                          'LIFECYCLE STAGE',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      const SizedBox(
                        width: 96,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            'ACTION',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: _muted,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ...visible.map((a) {
                  final selected = _selected?.id == a.id;
                  return InkWell(
                    onTap: () => _selectAsset(a),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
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
                                  a.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: _ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${a.assetCode ?? '#${a.id}'}${a.modelNumber != null ? ' • ${a.modelNumber}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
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
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  FacilityTypes.labelOf(a.assetTypeCode),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: _indigo,
                                  ),
                                ),
                                Text(
                                  a.wardLabel.isNotEmpty
                                      ? a.wardLabel
                                      : (a.address ?? '-'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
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
                            child: _buildThirdColumnMetric(a),
                          ),
                          Expanded(
                            flex: 2,
                            child: _LifecycleStagePill(stage: a.lifecycleStage),
                          ),
                          SizedBox(
                            width: 96,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton(
                                onPressed: () => _openLifecycleUpdateDialog(a),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _teal,
                                  side: const BorderSide(
                                    color: Color(0xFF99F6E4),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                ),
                                child: Text(
                                  _tabIndex == 1
                                      ? 'Water Check'
                                      : _tabIndex == 2
                                          ? 'Audit Toilet'
                                          : 'Update',
                                  style: const TextStyle(
                                    fontSize: 11,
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

  Widget _buildThirdColumnMetric(PublicFacility a) {
    if (_tabIndex == 1 || a.assetTypeCode == FacilityTypes.drinkingWaterPoint) {
      final tds = a.tdsPpm;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tds != null ? '$tds ppm TDS' : 'Score ${a.cleanlinessScore}%',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: (tds ?? 0) > 150 ? _red : _sky,
            ),
          ),
          Text(
            a.chlorineMgL != null ? 'Cl ${a.chlorineMgL} mg/L' : 'UV+RO Feed',
            style: const TextStyle(fontSize: 11, color: _muted),
          ),
        ],
      );
    }
    if (_tabIndex == 2 || a.assetTypeCode == FacilityTypes.publicToilet) {
      final tank = a.waterTankPct ?? a.cleanlinessScore;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tank $tank% • SBM ${a.cleanlinessScore}%',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: tank < 50 ? _red : _tealText,
            ),
          ),
          Text(
            '${a.cubiclesTotal ?? 0} Cubicles',
            style: const TextStyle(fontSize: 11, color: _muted),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${a.expectedLifeYears} yrs life',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _ink,
          ),
        ),
        Text(
          a.warrantyExpiry.isNotEmpty
              ? 'Warranty ${a.warrantyExpiry}'
              : 'Condition ${a.conditionRating}/5',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, color: _muted),
        ),
      ],
    );
  }

  Widget _buildLifecycleInspectorCard() {
    final a = _selected;
    if (a == null) {
      return Container(
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        padding: const EdgeInsets.all(24),
        child: const Center(
          child: Text(
            'Select an asset to inspect its lifecycle stage, warranty, and service timeline.',
            style: TextStyle(fontSize: 13, color: _muted),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final checklist = a.customData['checklist'];
    final checkEntries = checklist is Map
        ? checklist.entries
            .map((e) => MapEntry(e.key.toString(), e.value == true))
            .toList()
        : <MapEntry<String, bool>>[];
    final fmt = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    );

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
              _LifecycleStagePill(stage: a.lifecycleStage),
              const Spacer(),
              Text(
                '${a.conditionRating}/5 Condition',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            a.name,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${a.assetCode ?? ''} • ${a.address ?? '-'}',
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
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _MetricTile(
                        label: 'Installed',
                        value: _formatDate(a.installedAt),
                      ),
                    ),
                    Expanded(
                      child: _MetricTile(
                        label: 'Warranty Until',
                        value: a.warrantyExpiry.isNotEmpty
                            ? a.warrantyExpiry
                            : '-',
                      ),
                    ),
                    Expanded(
                      child: _MetricTile(
                        label: 'Replacement Est.',
                        value: fmt.format(a.replacementCostInr),
                      ),
                    ),
                  ],
                ),
                if (a.assetTypeCode == FacilityTypes.drinkingWaterPoint ||
                    a.assetTypeCode == FacilityTypes.publicToilet) ...[
                  const SizedBox(height: 10),
                  const Divider(height: 1, color: _border),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (a.assetTypeCode ==
                          FacilityTypes.drinkingWaterPoint) ...[
                        Expanded(
                          child: _MetricTile(
                            label: 'RO TDS Level',
                            value: '${a.tdsPpm ?? '-'} ppm',
                          ),
                        ),
                        Expanded(
                          child: _MetricTile(
                            label: 'Free Chlorine',
                            value: '${a.chlorineMgL ?? '-'} mg/L',
                          ),
                        ),
                      ] else ...[
                        Expanded(
                          child: _MetricTile(
                            label: 'Cubicle Bays',
                            value: '${a.cubiclesTotal ?? '-'}',
                          ),
                        ),
                        Expanded(
                          child: _MetricTile(
                            label: 'Water Tank',
                            value: '${a.waterTankPct ?? '-'}%',
                          ),
                        ),
                      ],
                      Expanded(
                        child: _MetricTile(
                          label: 'Hygiene Score',
                          value: '${a.cleanlinessScore}%',
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (a.manufacturer != null || a.serialNumber != null) ...[
            const SizedBox(height: 10),
            Text(
              'OEM: ${a.manufacturer ?? '-'} • Model: ${a.modelNumber ?? '-'} • S/N: ${a.serialNumber ?? '-'}',
              style: const TextStyle(fontSize: 11.5, color: _muted),
            ),
          ],
          if (checkEntries.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'QUALITY & HYGIENE CHECKLIST',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: _muted,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: checkEntries.map((c) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: c.value ? _tealSoft : _redSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        c.value
                            ? Icons.check_circle_rounded
                            : Icons.error_outline_rounded,
                        size: 13,
                        color: c.value ? _tealText : _red,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _humanizeKey(c.key),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: c.value ? _tealText : _red,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _openLifecycleUpdateDialog(a),
              icon: const Icon(Icons.autorenew_rounded, size: 17),
              label: const Text('Transition Lifecycle / Log Audit'),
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
          const SizedBox(height: 16),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'LIFECYCLE & INSPECTION TIMELINE',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: _muted,
                  letterSpacing: 0.4,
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
          _buildHistoryTimelinePreview(),
        ],
      ),
    );
  }

  Widget _buildOverhaulLedgerLayout(List<PublicFacility> visible) {
    final a = _selected;
    final fmt = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 980;
        final left = Container(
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
                'Overhaul & Replacement Priority Queue',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 10),
              ...visible.map((item) {
                final active = item.id == a?.id;
                return InkWell(
                  onTap: () => _selectAsset(item),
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
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: _ink,
                                ),
                              ),
                              Text(
                                '${item.assetCode ?? ''} • Est ${fmt.format(item.replacementCostInr)}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _LifecycleStagePill(stage: item.lifecycleStage),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        );

        final right = _buildLifecycleInspectorCard();

        if (!wide) {
          return Column(
            children: [
              left,
              const SizedBox(height: 16),
              right,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: left),
            const SizedBox(width: 16),
            Expanded(flex: 5, child: right),
          ],
        );
      },
    );
  }

  Widget _buildHistoryTimelinePreview() {
    final inspections = _history?.inspections ?? const [];
    if (inspections.isEmpty) {
      return const Text(
        'No inspection or overhaul entries logged yet.',
        style: TextStyle(fontSize: 12.5, color: _muted),
      );
    }
    return Column(
      children: inspections.take(6).map((rec) {
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: _canvas,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _indigoSoft,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      rec.actionType,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: _indigo,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (rec.costInr != null && rec.costInr! > 0)
                    Text(
                      '₹${rec.costInr}  ',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  Text(
                    _formatDate(rec.inspectedAt),
                    style: const TextStyle(fontSize: 11, color: _muted),
                  ),
                ],
              ),
              if (rec.remarks != null && rec.remarks!.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  rec.remarks!,
                  style: const TextStyle(fontSize: 12, color: _ink),
                ),
              ],
            ],
          ),
        );
      }).toList(),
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
              'Unable to load lifecycle assets: $msg',
              style: const TextStyle(fontSize: 13, color: _red),
            ),
          ),
          TextButton(
            onPressed: () => _loadAssets(forceRefresh: true),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Future<void> _openRegisterAssetDialog() async {
    String selectedType = _tabIndex == 1
        ? FacilityTypes.drinkingWaterPoint
        : _tabIndex == 2
            ? FacilityTypes.publicToilet
            : FacilityTypes.drinkingWaterPoint;
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final wardCtrl = TextEditingController(text: 'Ward 1');
    final manufacturerCtrl = TextEditingController();
    final modelCtrl = TextEditingController();
    final tdsOrCubiclesCtrl = TextEditingController(
      text: selectedType == FacilityTypes.drinkingWaterPoint ? '75' : '12',
    );
    final warrantyCtrl = TextEditingController(text: '2029-12-31');
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('Register Civic Amenity / Lifecycle Asset'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'Asset Category',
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
                      if (v != null) setDlg(() => selectedType = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: codeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Asset Code (optional auto)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: wardCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Ward',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Asset Name *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: addressCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Location / Street Address *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: manufacturerCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Manufacturer / Agency',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: modelCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Model Number',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: tdsOrCubiclesCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: selectedType ==
                                    FacilityTypes.drinkingWaterPoint
                                ? 'Initial TDS (ppm)'
                                : selectedType == FacilityTypes.publicToilet
                                    ? 'Cubicle Bays'
                                    : 'Cleanliness Score',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: warrantyCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Warranty Expiry',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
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
                      if (nameCtrl.text.trim().isEmpty ||
                          addressCtrl.text.trim().isEmpty) {
                        return;
                      }
                      setDlg(() => saving = true);
                      try {
                        final numVal =
                            int.tryParse(tdsOrCubiclesCtrl.text.trim()) ?? 80;
                        await _repo.createFacility(
                          assetTypeCode: selectedType,
                          assetCode: codeCtrl.text.trim(),
                          name: nameCtrl.text.trim(),
                          address: addressCtrl.text.trim(),
                          manufacturer: manufacturerCtrl.text.trim(),
                          modelNumber: modelCtrl.text.trim(),
                          conditionRating: 5,
                          customData: {
                            'ward': wardCtrl.text.trim(),
                            'lifecycle_stage': 'commissioned',
                            'warranty_expiry': warrantyCtrl.text.trim(),
                            'expected_life_years': 12,
                            'cleanliness_score': 92,
                            if (selectedType ==
                                FacilityTypes.drinkingWaterPoint)
                              'tds_ppm': numVal,
                            if (selectedType == FacilityTypes.publicToilet) ...{
                              'cubicles_total': numVal,
                              'water_tank_pct': 90,
                            },
                          },
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed to save: $e')),
                          );
                        }
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Commission Asset'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      _loadAssets(forceRefresh: true);
    }
  }

  Future<void> _openLifecycleUpdateDialog(PublicFacility a) async {
    String stage = _stages.contains(a.lifecycleStage)
        ? a.lifecycleStage
        : 'in_service';
    int conditionRating = a.conditionRating.clamp(1, 5);
    bool isOperational = a.isOperational;
    final costCtrl = TextEditingController();
    final scoreCtrl = TextEditingController(text: '${a.cleanlinessScore}');
    final extraCtrl = TextEditingController(
      text: a.assetTypeCode == FacilityTypes.drinkingWaterPoint
          ? '${a.tdsPpm ?? 75}'
          : a.assetTypeCode == FacilityTypes.publicToilet
              ? '${a.waterTankPct ?? 80}'
              : '',
    );
    final summaryCtrl = TextEditingController();
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: Colors.white,
          title: Text('Update Lifecycle — ${a.name}'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: stage,
                    decoration: const InputDecoration(
                      labelText: 'Lifecycle Stage',
                      border: OutlineInputBorder(),
                    ),
                    items: _stages
                        .map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text(_stageLabel(s)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setDlg(() {
                          stage = v;
                          if (v == 'decommissioned' || v == 'under_repair') {
                            isOperational = false;
                          } else {
                            isOperational = true;
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 10),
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
                            DropdownMenuItem(value: 5, child: Text('5 - Optimal')),
                            DropdownMenuItem(value: 4, child: Text('4 - Good')),
                            DropdownMenuItem(value: 3, child: Text('3 - Service Due')),
                            DropdownMenuItem(value: 2, child: Text('2 - Degraded')),
                            DropdownMenuItem(value: 1, child: Text('1 - Critical')),
                          ],
                          onChanged: (v) {
                            if (v != null) setDlg(() => conditionRating = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: scoreCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Hygiene Score (0-100)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (a.assetTypeCode == FacilityTypes.drinkingWaterPoint ||
                          a.assetTypeCode == FacilityTypes.publicToilet)
                        Expanded(
                          child: TextField(
                            controller: extraCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: a.assetTypeCode ==
                                      FacilityTypes.drinkingWaterPoint
                                  ? 'Measured TDS (ppm)'
                                  : 'Water Tank Level (%)',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      if (a.assetTypeCode == FacilityTypes.drinkingWaterPoint ||
                          a.assetTypeCode == FacilityTypes.publicToilet)
                        const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: costCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Service Cost (₹ INR)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: _teal,
                    title: const Text('Asset Operational'),
                    value: isOperational,
                    onChanged: (v) => setDlg(() => isOperational = v),
                  ),
                  TextField(
                    controller: summaryCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Inspection / Overhaul Summary *',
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
                      setDlg(() => saving = true);
                      try {
                        final extraNum = int.tryParse(extraCtrl.text.trim());
                        final score = int.tryParse(scoreCtrl.text.trim());
                        final cost = num.tryParse(costCtrl.text.trim());
                        await _repo.logConditionOrRepair(
                          a.id,
                          conditionRating: conditionRating,
                          isOperational: isOperational,
                          actionType: _stageLabel(stage),
                          lifecycleStage: stage,
                          cleanlinessScore: score?.clamp(0, 100),
                          costInr: cost,
                          summary: summaryCtrl.text.trim(),
                          customDataPatch: {
                            if (a.assetTypeCode ==
                                    FacilityTypes.drinkingWaterPoint &&
                                extraNum != null)
                              'tds_ppm': extraNum,
                            if (a.assetTypeCode == FacilityTypes.publicToilet &&
                                extraNum != null)
                              'water_tank_pct': extraNum.clamp(0, 100),
                          },
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Update failed: $e')),
                          );
                        }
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Transition'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      await _loadAssets(forceRefresh: true);
      await _loadHistory(a.id, forceRefresh: true);
    }
  }

  static String _stageLabel(String stage) {
    switch (stage) {
      case 'commissioned':
        return 'Commissioned';
      case 'in_service':
        return 'In Service';
      case 'preventive_maintenance':
        return 'Preventive Service';
      case 'under_repair':
        return 'Under Repair';
      case 'replacement_due':
        return 'Replace Due';
      case 'decommissioned':
        return 'Decommissioned';
      default:
        return stage;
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
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }
}

class _LifecycleKpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String badgeText;
  final Color badgeBg;
  final Color badgeFg;
  final IconData icon;
  final Color iconColor;

  const _LifecycleKpiCard({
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
                  fontSize: 21,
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

class _LifecycleStagePill extends StatelessWidget {
  final String stage;

  const _LifecycleStagePill({required this.stage});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, label) = switch (stage) {
      'commissioned' => (
          const Color(0xFFE0F2FE),
          const Color(0xFF0284C7),
          'Commissioned',
        ),
      'in_service' => (
          const Color(0xFFECFDF5),
          const Color(0xFF047857),
          'In Service',
        ),
      'preventive_maintenance' => (
          const Color(0xFFFEF3C7),
          const Color(0xFFD97706),
          'Preventive Service',
        ),
      'under_repair' => (
          const Color(0xFFFEF2F2),
          const Color(0xFFDC2626),
          'Under Repair',
        ),
      'replacement_due' => (
          const Color(0xFFFEF2F2),
          const Color(0xFFB91C1C),
          'Replace Due',
        ),
      _ => (
          const Color(0xFFF1F5F9),
          const Color(0xFF475569),
          'Decommissioned',
        ),
    };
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
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;

  const _MetricTile({required this.label, required this.value});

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
