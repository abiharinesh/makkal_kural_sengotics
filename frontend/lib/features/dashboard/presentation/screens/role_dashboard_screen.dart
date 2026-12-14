import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:makkal_kural/config/app_theme.dart';
import 'package:makkal_kural/core/api/api_client.dart';
import 'package:makkal_kural/core/models/user_model.dart';
import 'package:makkal_kural/core/navigation/screen_icons.dart';
import 'package:makkal_kural/core/widgets/app_loading_state.dart';
import 'package:makkal_kural/features/dashboard/data/dashboard_models.dart';
import 'package:makkal_kural/features/dashboard/data/dashboard_repository.dart';
import 'package:makkal_kural/features/dashboard/presentation/widgets/dashboard_widget_card.dart';

/// Landing dashboard for every signed-in role.
///
/// Renders Stitch Teal & Slate Executive Command Centers for:
/// 1. District Collector / Tenant Admin (`tenant_admin`, `district_panchayat_officer`)
/// 2. Municipal Corporation Commissioner — CBE-MC (`municipal_commissioner` Corp)
/// 3. Municipal Commissioner — Mettupalayam MTP-MU (`municipal_commissioner` Muni)
/// And falls back to the dynamic low-code widget grid for other roles.
class RoleDashboardScreen extends StatefulWidget {
  const RoleDashboardScreen({super.key, this.user, this.previewRole});

  final UserModel? user;
  final String? previewRole;

  @override
  State<RoleDashboardScreen> createState() => _RoleDashboardScreenState();
}

class _RoleDashboardScreenState extends State<RoleDashboardScreen> {
  // Exact Stitch Teal & Slate Civic Tokens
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

  final _repo = DashboardRepository();
  final _searchCtrl = TextEditingController();

  RoleDashboardData _data = RoleDashboardData.empty;
  bool _loading = true;
  String? _error;
  String _searchQuery = '';
  String _branchFilter = 'All Org Units';
  String _permitStageFilter = 'All';
  int? _selectedMapPinIdx;

  // Live auxiliary module snapshots (hydrated silently from real APIs)
  Map<String, dynamic> _swmSummary = const {};
  List<Map<String, dynamic>> _swmRoutes = const [];
  List<Map<String, dynamic>> _swmTrips = const [];
  List<Map<String, dynamic>> _tradeLicences = const [];
  List<Map<String, dynamic>> _vitalEvents = const [];
  Map<String, dynamic> _execSummary = const {};

  CancelToken? _sseCancel;
  StreamSubscription<void>? _sseSub;

  String get _effectiveRole => widget.previewRole ?? widget.user?.role ?? '';

  bool get _isDistrictDashboard =>
      _effectiveRole == 'tenant_admin' ||
      _effectiveRole == 'district_panchayat_officer';

  bool get _isMtpDashboard {
    if (_effectiveRole != 'municipal_commissioner') return false;
    final orgName = (widget.user?.orgUnitName ?? '').toLowerCase();
    return widget.user?.orgUnitId == 21 || orgName.contains('mettupalayam');
  }

  bool get _isCbeCorpDashboard =>
      _effectiveRole == 'municipal_commissioner' && !_isMtpDashboard;

  @override
  void initState() {
    super.initState();
    if (widget.previewRole == null) {
      final cached = ApiClient.instance.getCached('/api/dashboard');
      if (cached is Map) {
        _data = RoleDashboardData.fromJson(Map<String, dynamic>.from(cached));
        _loading = false;
      }
      final cancel = CancelToken();
      _sseCancel = cancel;
      _sseSub = _repo.liveUpdates(cancel).listen((_) {
        if (mounted && !_loading) {
          _load(forceRefresh: true, silent: true);
        }
      });
    }
    _load(forceRefresh: true, silent: !_data.isEmpty);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _sseSub?.cancel();
    _sseCancel?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(RoleDashboardScreen old) {
    super.didUpdateWidget(old);
    if (widget.previewRole != old.previewRole) {
      _load(forceRefresh: true);
    }
  }

  Future<void> _load({bool forceRefresh = false, bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final d = widget.previewRole == null
          ? await _repo.mine(forceRefresh: forceRefresh)
          : await _repo.preview(widget.previewRole!);
      if (!mounted) return;
      setState(() {
        _data = d;
        _loading = false;
        _error = null;
      });
      _loadAuxiliaryModules();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (_data.isEmpty) _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadAuxiliaryModules() async {
    if (!_isCbeCorpDashboard && !_isMtpDashboard) return;
    final api = ApiClient.instance;
    try {
      final results = await Future.wait([
        api
            .get('/api/commissioner/executive-summary', forceRefresh: true)
            .catchError((_) => null),
        api
            .get('/api/solid-waste/summary', forceRefresh: true)
            .catchError((_) => null),
        api
            .get('/api/solid-waste/routes', forceRefresh: true)
            .catchError((_) => null),
        api
            .get('/api/solid-waste/trips', forceRefresh: true)
            .catchError((_) => null),
        if (_isMtpDashboard) ...[
          api
              .get('/api/municipality/trade-licences', forceRefresh: true)
              .catchError((_) => null),
          api
              .get('/api/municipality/vital-events', forceRefresh: true)
              .catchError((_) => null),
        ],
      ]);
      if (!mounted) return;
      setState(() {
        if (results[0] is Map) {
          _execSummary = Map<String, dynamic>.from(results[0] as Map);
        }
        if (results[1] is Map) {
          _swmSummary = Map<String, dynamic>.from(results[1] as Map);
        }
        if (results[2] is List) {
          _swmRoutes = (results[2] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        if (results[3] is Map && (results[3] as Map)['items'] is List) {
          _swmTrips = ((results[3] as Map)['items'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
        if (_isMtpDashboard && results.length >= 6) {
          final tlRaw = results[4];
          if (tlRaw is Map && tlRaw['items'] is List) {
            _tradeLicences = (tlRaw['items'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          } else if (tlRaw is List) {
            _tradeLicences = tlRaw
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
          final veRaw = results[5];
          if (veRaw is Map && veRaw['items'] is List) {
            _vitalEvents = (veRaw['items'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          } else if (veRaw is List) {
            _vitalEvents = veRaw
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        }
      });
    } catch (_) {}
  }

  DashboardWidgetData? _widgetByCode(String code) {
    for (final w in _data.widgets) {
      if (w.code == code) return w;
    }
    return null;
  }

  String _formatInr(num? raw) {
    final v = (raw ?? 0).toDouble();
    if (v >= 10000000) {
      return '₹${(v / 10000000).toStringAsFixed(2)} Cr';
    }
    if (v >= 100000) {
      return '₹${(v / 100000).toStringAsFixed(1)} L';
    }
    return '₹${NumberFormat('#,##0').format(v.round())}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _canvas,
      body: RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: _body(),
      ),
    );
  }

  Widget _body() {
    if (_loading && _data.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: AppLoadingState(
          style: AppLoadingStyle.dashboard,
          message: 'Loading live telemetry dashboard...',
        ),
      );
    }
    if (_error != null && _data.isEmpty) return _errorState();

    final moduleNav = (widget.user?.nav ?? const [])
        .where((s) => s.route != '/dashboard')
        .toList();
    if (_data.isEmpty && moduleNav.isEmpty) return _emptyState();

    Widget content;
    if (_isDistrictDashboard) {
      content = _buildDistrictCollectorDashboard();
    } else if (_isCbeCorpDashboard) {
      content = _buildCbeCorpDashboard();
    } else if (_isMtpDashboard) {
      content = _buildMtpMunicipalityDashboard();
    } else {
      content = _buildGenericLowCodeDashboard(moduleNav);
    }

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      child: content,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 1. COIMBATORE DISTRICT ADMIN / COLLECTOR (Screen a2e892aa)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildDistrictCollectorDashboard() {
    final openW = _widgetByCode('complaints_open');
    final overdueW = _widgetByCode('complaints_overdue');
    final slaW = _widgetByCode('sla_compliance');
    final taxW = _widgetByCode('tax_collected');
    final trendW = _widgetByCode('complaints_trend');
    final catW = _widgetByCode('complaints_by_category');
    final revW = _widgetByCode('revenue_mix');
    final branchW = _widgetByCode('complaints_by_branch');

    final branchRows = branchW?.rows ?? const [];
    final branchOptions = [
      'All Org Units',
      ...branchRows
          .map((r) => r['Branch']?.toString() ?? '')
          .where((b) => b.isNotEmpty),
    ];
    final activeBranch =
        branchOptions.contains(_branchFilter) ? _branchFilter : 'All Org Units';

    final q = _searchQuery.trim().toLowerCase();
    final filteredBranches = branchRows.where((r) {
      final bName = r['Branch']?.toString() ?? '';
      if (activeBranch != 'All Org Units' && bName != activeBranch) return false;
      if (q.isNotEmpty && !bName.toLowerCase().contains(q)) return false;
      return true;
    }).toList();

    final openVal = openW?.value ?? 0;
    final overdueVal = overdueW?.value ?? 0;
    final slaVal = (slaW?.value ?? 100).toDouble();
    final taxVal = taxW?.value ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopExecutiveHeader(
          breadcrumb: 'Tamil Nadu  >  Coimbatore District  >  District Collectorate',
          statusPillText: 'SSE Real-Time Sync • Live Stream',
          secondaryPillText: 'Scope: Urban + Rural (${widget.user?.orgUnitName ?? 'District-Wide'})',
          title: 'District Executive Command Center',
          subtitlePill: 'role_dashboards: $_effectiveRole',
          searchHint: 'Jump to branch, ward, ticket ID...',
          controls: [
            _dropdownPill(
              value: activeBranch,
              items: branchOptions,
              onChanged: (v) => setState(() => _branchFilter = v),
            ),
            if (widget.user?.isPlatformAdmin == true)
              OutlinedButton.icon(
                onPressed: () => context.go('/superadmin/dashboards'),
                icon: const Icon(Icons.dashboard_customize_outlined, size: 15),
                label: const Text('Customize Widgets'),
                style: _outlinedBtnStyle(),
              ),
            ElevatedButton.icon(
              onPressed: () => _load(forceRefresh: true),
              icon: _loading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Force Refresh'),
              style: _tealBtnStyle(),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _responsiveFourCards([
          _kpiCard(
            label: 'OPEN COMPLAINTS (DISTRICT)',
            value: NumberFormat('#,##0').format(openVal),
            icon: Icons.support_agent_rounded,
            iconColor: _teal,
            badge: openW?.delta != null
                ? _pill(
                    '${openW!.delta! >= 0 ? '+' : ''}${openW.delta}%',
                    openW.tone == WidgetTone.good ? _mintSoft : _redSoft,
                    openW.tone == WidgetTone.good ? _teal : _red,
                  )
                : null,
            footerLeft: openW?.caption ?? 'Active district queue',
            footerLinkLabel: 'View Queue →',
            onTap: () => context.go(openW?.route ?? '/complaints'),
          ),
          _kpiCard(
            label: 'OVERDUE SLA BREACHES',
            value: NumberFormat('#,##0').format(overdueVal),
            icon: Icons.warning_amber_rounded,
            iconColor: _red,
            badge: _pill(
              overdueVal > 0 ? 'Critical Alert' : 'Zero Breaches',
              overdueVal > 0 ? _redSoft : _mintSoft,
              overdueVal > 0 ? _red : _teal,
            ),
            footerLeft: overdueW?.caption ?? 'Tracked in SLA engine',
            footerLinkLabel: 'SLA Triage →',
            footerColor: overdueVal > 0 ? _red : _teal,
            onTap: () => context.go(overdueW?.route ?? '/analytics/sla'),
          ),
          _kpiCard(
            label: 'SLA COMPLIANCE RATE',
            value: '${slaVal.toStringAsFixed(1)}%',
            icon: Icons.verified_user_outlined,
            iconColor: _teal,
            badge: _pill(
              slaVal >= 85 ? 'On Track' : 'Needs Review',
              slaVal >= 85 ? _mintSoft : _amberSoft,
              slaVal >= 85 ? _teal : _amber,
            ),
            progress: (slaVal / 100).clamp(0.0, 1.0),
            progressColor: slaVal >= 85 ? _teal : _amber,
            footerLeft: slaW?.caption ?? 'Target: 90.0%',
            footerLinkLabel: 'Analytics →',
            onTap: () => context.go('/analytics'),
          ),
          _kpiCard(
            label: 'TOTAL REVENUE COLLECTED',
            value: _formatInr(taxVal),
            icon: Icons.account_balance_wallet_outlined,
            iconColor: _indigo,
            badge: taxW?.delta != null
                ? _pill('+${taxW!.delta}% YoY', _indigoSoft, _indigo)
                : null,
            progress: 0.78,
            progressColor: _teal,
            footerLeft: taxW?.caption ?? 'Consolidated receipts',
            footerLinkLabel: 'Revenue Ledger →',
            onTap: () => context.go(taxW?.route ?? '/revenue/property-tax'),
          ),
        ]),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1040;
            final velocityCard = _buildVelocityBarCard(
              title: '30-Day District Complaint Velocity',
              subtitle: 'Logged vs Resolved across Coimbatore org units',
              series: trendW?.series ?? const [],
              caption: trendW?.caption ?? 'Daily complaint stream',
              onFilterTap: () => context.go('/analytics'),
            );
            final donutCard = _buildDonutCategoryCard(
              title: 'Grievances by Civic Category',
              subtitle: 'Click legend to filter active queue',
              series: catW?.series ?? const [],
              centerLabel: 'ACTIVE',
              footerLinkText: 'Filter Matrix',
              onFooterTap: () => context.go('/complaints'),
            );
            final revMixCard = _buildSeriesBreakdownCard(
              title: 'District Revenue Engine Mix',
              subtitle: '${_formatInr(taxVal)} Collected',
              series: revW?.series ?? const [],
              footerLeft: 'Treasury Synced',
              footerRight: 'Logs',
              onFooterTap: () => context.go('/revenue/property-tax'),
            );

            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: velocityCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 4, child: donutCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 3, child: revMixCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                velocityCard,
                const SizedBox(height: 16),
                donutCard,
                const SizedBox(height: 16),
                revMixCard,
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        _buildBranchEscalationTableCard(filteredBranches),
      ],
    );
  }

  Widget _buildBranchEscalationTableCard(List<Map<String, dynamic>> rows) {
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
            padding: const EdgeInsets.all(16),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Branch-Wise Pending Queue & SLA Escalation Matrix',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Real-time load balancing across Municipal Corporations, Municipalities, Unions & Village Panchayats',
                      style: TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _pill(
                      'Low-Code Layout • ${_data.widgets.length} active widgets',
                      _indigoSoft,
                      _indigo,
                    ),
                    _pill('${rows.length} Org Units', _surfaceMuted, _textSecondary),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          Container(
            color: _surfaceMuted,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: const Row(
              children: [
                Expanded(flex: 32, child: _Head('ORG UNIT / BRANCH NAME')),
                Expanded(flex: 16, child: _Head('TYPE')),
                Expanded(flex: 14, child: _Head('OPEN TICKETS')),
                Expanded(flex: 16, child: _Head('STATUS')),
                Expanded(flex: 22, child: Align(alignment: Alignment.centerRight, child: _Head('QUICK ACTION'))),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'No branches match the current search/filter.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            ...rows.map((r) {
              final branch = r['Branch']?.toString() ?? 'Branch';
              final openCount = r['Open Count'] ?? r['open_count'] ?? 0;
              final statusStr = r['Status']?.toString() ?? 'Normal';
              final isAttn = statusStr.toLowerCase().contains('attention');
              final bLower = branch.toLowerCase();
              final unitType = bLower.contains('corporation')
                  ? 'Corp'
                  : bLower.contains('municipality')
                      ? 'Municipality'
                      : bLower.contains('union')
                          ? 'Union'
                          : 'Panchayat';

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
                      flex: 32,
                      child: Text(
                        branch,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _textPrimary,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 16,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _pill(
                          unitType,
                          unitType == 'Corp' ? _tealSoft : _indigoSoft,
                          unitType == 'Corp' ? _teal : _indigo,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 14,
                      child: Text(
                        '$openCount',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 16,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _pill(
                          statusStr,
                          isAttn ? _redSoft : _mintSoft,
                          isAttn ? _red : _teal,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 22,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton(
                            onPressed: () => context.go('/complaints'),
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
                              'Inspect Branch',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          OutlinedButton(
                            onPressed: () => context.go('/analytics/sla'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _red,
                              backgroundColor: _redSoft.withValues(alpha: 0.6),
                              side: const BorderSide(color: _redBorder),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Escalate',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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

  // ═══════════════════════════════════════════════════════════════════════════
  // 2. MUNICIPAL CORPORATION COMMISSIONER — CBE-MC (Screen ed1e1923)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildCbeCorpDashboard() {
    final openW = _widgetByCode('complaints_open');
    final binsRedW = _widgetByCode('bins_red');
    final permitsW = _widgetByCode('permits_pending');
    final taxW = _widgetByCode('tax_collected');
    final binMapW = _widgetByCode('bin_fill_map');
    final taxTrendW = _widgetByCode('tax_collection_trend');
    final permitsStageW = _widgetByCode('permits_by_stage');
    final defaultersW = _widgetByCode('tax_defaulters_list');

    final execKpis = (_execSummary['kpis'] is Map)
        ? Map<String, dynamic>.from(_execSummary['kpis'] as Map)
        : const <String, dynamic>{};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopExecutiveHeader(
          breadcrumb:
              'Coimbatore District  >  ${widget.user?.orgUnitName ?? 'Coimbatore Municipal Corporation (CBE-MC)'}  >  Executive Dashboard',
          statusPillText: 'SSE Live Stream Active',
          secondaryPillText: 'Scope: 100 Wards • Corporation Command',
          title: 'Municipal Corporation Commissioner — CBE-MC',
          searchHint: 'Quick Jump: Ward, Bin ID, Permit...',
          controls: [
            ElevatedButton.icon(
              onPressed: () => context.go('/complaints'),
              icon: const Icon(Icons.engineering_rounded, size: 15),
              label: const Text('Dispatch Crew'),
              style: _tealBtnStyle(),
            ),
            OutlinedButton.icon(
              onPressed: () => context.go('/municipality/building-permits'),
              icon: const Icon(Icons.domain_verification_outlined, size: 15),
              label: const Text('Review Permits'),
              style: _outlinedBtnStyle(),
            ),
            OutlinedButton.icon(
              onPressed: () => _load(forceRefresh: true),
              icon: _loading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _teal,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('Refresh'),
              style: _outlinedBtnStyle(),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _responsiveFourCards([
          _kpiCard(
            label: 'OPEN GRIEVANCES',
            value: NumberFormat('#,##0').format(openW?.value ?? 0),
            icon: Icons.mark_chat_unread_outlined,
            iconColor: _indigo,
            badge: _pill(
              '${execKpis['resolution_rate'] ?? '94.2%'} Resolution',
              _indigoSoft,
              _indigo,
            ),
            footerLeft: openW?.caption ?? 'AI Voice + Portal',
            footerLinkLabel: 'View Queue →',
            onTap: () => context.go('/complaints'),
          ),
          _kpiCard(
            label: 'SMART BINS OVERDUE / RED',
            value: NumberFormat('#,##0').format(binsRedW?.value ?? 0),
            icon: Icons.delete_sweep_outlined,
            iconColor: _red,
            badge: _pill(
              (binsRedW?.value ?? 0) > 0 ? 'SLA At Risk' : 'All Clear',
              (binsRedW?.value ?? 0) > 0 ? _redSoft : _mintSoft,
              (binsRedW?.value ?? 0) > 0 ? _red : _teal,
            ),
            footerLeft: binsRedW?.caption ?? 'Fill ≥ 75% across wards',
            footerLinkLabel: 'View Bins →',
            footerColor: (binsRedW?.value ?? 0) > 0 ? _red : _teal,
            onTap: () => context.go('/municipality/solid-waste/bins'),
          ),
          _kpiCard(
            label: 'PENDING BUILDING PERMITS',
            value: NumberFormat('#,##0').format(permitsW?.value ?? 0),
            icon: Icons.apartment_rounded,
            iconColor: _amber,
            badge: _pill(
              permitsW?.caption ?? 'Awaiting Review',
              _amberSoft,
              _amber,
            ),
            footerLeft: 'Town Planning Desk',
            footerLinkLabel: 'Review Queue →',
            onTap: () => context.go('/municipality/building-permits'),
          ),
          _kpiCard(
            label: 'CORPORATION TAX COLLECTED',
            value: _formatInr(taxW?.value ?? 0),
            icon: Icons.account_balance_rounded,
            iconColor: _teal,
            badge: taxW?.delta != null
                ? _pill('+${taxW!.delta}% YoY', _mintSoft, _teal)
                : null,
            progress: 0.75,
            progressColor: _teal,
            footerLeft: taxW?.caption ?? 'Property & Trade MTD',
            footerLinkLabel: 'Tax Ledger →',
            onTap: () => context.go('/revenue/property-tax'),
          ),
        ]),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1000;
            final gisCard = _buildCorpWasteGisMapCard(
              binMapW?.points ?? const [],
            );
            final revTrendCard = _buildSingleBarChartCard(
              title: 'Monthly Property Tax & Urban Revenue Trend',
              subtitle: 'Realized monthly collection velocity',
              badge: 'CBE-MC FY',
              series: taxTrendW?.series ?? const [],
              barColor: _teal,
              onTap: () => context.go('/revenue/property-tax'),
            );
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: gisCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 5, child: revTrendCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                gisCard,
                const SizedBox(height: 16),
                revTrendCard,
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1000;
            final permitsCard = _buildPermitsStageCard(
              permitsStageW?.series ?? const [],
            );
            final defaultersCard = _buildTaxDefaultersCard(
              defaultersW?.rows ?? const [],
            );
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: permitsCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 7, child: defaultersCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                permitsCard,
                const SizedBox(height: 16),
                defaultersCard,
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        _buildBottomActionStrip(
          title: 'Real-Time Commissioner Actions',
          buttons: [
            OutlinedButton(
              onPressed: () => context.go('/analytics/sla'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _red,
                backgroundColor: _redSoft.withValues(alpha: 0.7),
                side: const BorderSide(color: _redBorder),
              ),
              child: const Text('Review SLA Escalations'),
            ),
            ElevatedButton(
              onPressed: () => context.go('/municipality/solid-waste'),
              style: _tealBtnStyle(),
              child: const Text('Launch SWM Command'),
            ),
            ElevatedButton(
              onPressed: () => context.go('/tenders'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _indigo,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              child: const Text('Approve Tender Awards'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCorpWasteGisMapCard(List<MapPoint> points) {
    final activeIdx = (_selectedMapPinIdx != null &&
            _selectedMapPinIdx! < points.length)
        ? _selectedMapPinIdx!
        : 0;
    final sel = points.isNotEmpty ? points[activeIdx] : null;
    final redCount = points.where((p) => p.tone == WidgetTone.bad).length;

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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sensors_rounded, size: 18, color: _teal),
                  SizedBox(width: 8),
                  Text(
                    'Live Waste Bin Fill & Sanitation GIS Map (CBE-MC)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  _pill('${points.length} IoT Bins', _surfaceMuted, _textSecondary),
                  _pill('$redCount Critical', _redSoft, _red),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 250,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5FB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _DashGridPainter()),
                  ),
                  for (int i = 0; i < points.take(8).length; i++)
                    _buildMapDot(points[i], i, activeIdx),
                  if (sel != null)
                    Positioned(
                      right: 12,
                      top: 12,
                      child: Container(
                        width: 245,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _surface.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _border),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sel.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: _textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _pill(
                                  sel.value ?? 'Active',
                                  sel.tone == WidgetTone.bad
                                      ? _redSoft
                                      : _mintSoft,
                                  sel.tone == WidgetTone.bad ? _red : _teal,
                                ),
                                TextButton(
                                  onPressed: () => context
                                      .go('/municipality/solid-waste/bins'),
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(
                                    'Inspect →',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: _teal,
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
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            children: [
              _legendDot('Red (>=75%)', _red),
              _legendDot('Amber (40-74%)', _amber),
              _legendDot('Green (<40%)', _teal),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMapDot(MapPoint p, int idx, int activeIdx) {
    const pos = [
      Offset(0.24, 0.28),
      Offset(0.45, 0.45),
      Offset(0.70, 0.65),
      Offset(0.18, 0.62),
      Offset(0.56, 0.22),
      Offset(0.32, 0.72),
      Offset(0.82, 0.35),
      Offset(0.48, 0.68),
    ];
    final o = pos[idx % pos.length];
    final c = p.tone == WidgetTone.bad
        ? _red
        : p.tone == WidgetTone.warn
            ? _amber
            : _teal;
    final selected = idx == activeIdx;
    return Align(
      alignment: Alignment(o.dx * 2 - 1, o.dy * 2 - 1),
      child: GestureDetector(
        onTap: () => setState(() => _selectedMapPinIdx = idx),
        child: Container(
          width: selected ? 18 : 13,
          height: selected ? 18 : 13,
          decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: c.withValues(alpha: 0.45),
                blurRadius: selected ? 8 : 4,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermitsStageCard(List<SeriesPoint> series) {
    final stages = ['All', ...series.map((s) => s.label)];
    final safeStage =
        stages.contains(_permitStageFilter) ? _permitStageFilter : 'All';
    final filtered = safeStage == 'All'
        ? series
        : series.where((s) => s.label == safeStage).toList();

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
              const Expanded(
                child: Text(
                  'Building Plan Permits by Approval Stage',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
              ),
              _pill(
                '${series.fold<int>(0, (s, p) => s + p.value.round())} Total',
                _surfaceMuted,
                _textSecondary,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: stages.take(5).map((st) {
              final act = safeStage == st;
              return InkWell(
                onTap: () => setState(() => _permitStageFilter = st),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: act ? _teal : _surfaceMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    st,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: act ? Colors.white : _textSecondary,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          _buildDonutInnerContent(
            series: filtered,
            centerLabel: 'PERMITS',
          ),
        ],
      ),
    );
  }

  Widget _buildTaxDefaultersCard(List<Map<String, dynamic>> rows) {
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
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Top Commercial & Property Tax Defaulters',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                        ),
                      ),
                      Text(
                        'Pending property tax demand queue',
                        style: TextStyle(fontSize: 12, color: _textMuted),
                      ),
                    ],
                  ),
                ),
                _pill('${rows.length} Accounts', _redSoft, _red),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          Container(
            color: _surfaceMuted,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: const Row(
              children: [
                Expanded(flex: 25, child: _Head('DEMAND ID')),
                Expanded(flex: 25, child: _Head('DUE AMOUNT')),
                Expanded(flex: 22, child: _Head('STATUS')),
                Expanded(flex: 28, child: Align(alignment: Alignment.centerRight, child: _Head('ACTION'))),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'No overdue property tax accounts.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            ...rows.map((r) {
              final idStr = r['Demand ID']?.toString() ?? '—';
              final amt = r['Due Amount']?.toString() ?? '₹0';
              final status = r['Status']?.toString() ?? 'Overdue';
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
                      flex: 25,
                      child: Text(
                        idStr,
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
                        amt,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _red,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 22,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _pill(status, _amberSoft, _amber),
                      ),
                    ),
                    Expanded(
                      flex: 28,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton(
                          onPressed: () => context.go('/revenue/property-tax'),
                          style: _tealBtnStyle(compact: true),
                          child: const Text(
                            'Send Demand Notice',
                            style: TextStyle(fontSize: 11),
                          ),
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

  // ═══════════════════════════════════════════════════════════════════════════
  // 3. MUNICIPALITY ADMIN — METTUPALAYAM MTP-MU (Screen 4efbd01d)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildMtpMunicipalityDashboard() {
    final openW = _widgetByCode('complaints_open');
    final taxW = _widgetByCode('tax_collected');
    final execKpis = (_execSummary['kpis'] is Map)
        ? Map<String, dynamic>.from(_execSummary['kpis'] as Map)
        : const <String, dynamic>{};
    final swmToday = (_swmSummary['today'] is Map)
        ? Map<String, dynamic>.from(_swmSummary['today'] as Map)
        : const <String, dynamic>{};
    final swmPct =
        (swmToday['progress'] is Map && swmToday['progress']['percent'] is num)
            ? (swmToday['progress']['percent'] as num).toInt()
            : 0;

    final birthsCount = _vitalEvents
        .where((e) => (e['event_type']?.toString() ?? '') == 'BIRTH')
        .length;
    final deathsCount = _vitalEvents
        .where((e) => (e['event_type']?.toString() ?? '') == 'DEATH')
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopExecutiveHeader(
          breadcrumb:
              'Coimbatore District  >  Mettupalayam Municipality (MTP-MU)  >  Command Center',
          statusPillText: 'SSE Live Node Active',
          secondaryPillText: 'Scope: Municipality (33 Wards)',
          title: 'Municipal Commissioner — Mettupalayam (MTP-MU)',
          searchHint: 'Search wards, licences, CRS ID...',
          controls: [
            _pill(
              'IST ${DateFormat('hh:mm a').format(DateTime.now())}',
              _surface,
              _textSecondary,
              bordered: true,
            ),
            ElevatedButton.icon(
              onPressed: () => _load(forceRefresh: true),
              icon: _loading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('Reload Dashboard'),
              style: _tealBtnStyle(),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _responsiveFourCards([
          _kpiCard(
            label: 'GRIEVANCES OPEN',
            value: NumberFormat('#,##0').format(openW?.value ?? 0),
            icon: Icons.support_agent_outlined,
            iconColor: _red,
            badge: _pill('Live Queue', _mintSoft, _teal),
            progress: 0.72,
            progressColor: _teal,
            footerLeft: 'AI Voice + Citizen Portal',
            footerLinkLabel: 'Open →',
            onTap: () => context.go('/complaints'),
          ),
          _kpiCard(
            label: 'SLA COMPLIANCE RATE',
            value: '${execKpis['resolution_rate'] ?? '93.2%'}',
            icon: Icons.verified_outlined,
            iconColor: _teal,
            badge: _pill('Above Benchmark', _mintSoft, _teal),
            progress: 0.93,
            progressColor: _teal,
            footerLeft: 'Target: 90.0%',
            footerLinkLabel: 'SLA Report →',
            onTap: () => context.go('/analytics/sla'),
          ),
          _kpiCard(
            label: 'ACTIVE TRADE LICENCES',
            value: '${_tradeLicences.length}',
            icon: Icons.storefront_outlined,
            iconColor: _indigo,
            badge: _pill(
              '${_tradeLicences.where((l) => (l['status']?.toString() ?? '') != 'APPROVED').length} Pending',
              _amberSoft,
              _amber,
            ),
            progress: 0.65,
            progressColor: _indigo,
            footerLeft: 'Across 33 Wards',
            footerLinkLabel: 'Renewals →',
            onTap: () => context.go('/municipality/trade-licences'),
          ),
          _kpiCard(
            label: 'FY REVENUE REALIZED',
            value: _formatInr(taxW?.value ?? 0),
            icon: Icons.account_balance_outlined,
            iconColor: _teal,
            progress: 0.84,
            progressColor: _teal,
            footerLeft: taxW?.caption ?? 'Target tracking',
            footerLinkLabel: 'Collection →',
            onTap: () => context.go('/revenue/property-tax'),
          ),
        ]),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1000;
            final velocityCard = _buildVelocityBarCard(
              title: '30-Day Complaint Velocity & Disposal',
              subtitle: 'Daily citizen tickets vs field disposals across Mettupalayam',
              series: _widgetByCode('complaints_trend')?.series ?? const [],
              caption: 'Monthly Resolution Telemetry',
              onFilterTap: () => context.go('/complaints'),
            );
            final swmCard = Container(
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
                      const Expanded(
                        child: Text(
                          'Solid Waste Route Clearance (SWM)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _textPrimary,
                          ),
                        ),
                      ),
                      _pill('Morning Shift: $swmPct%', _mintSoft, _teal),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Active collection routes and trip stop completion across MTP-MU',
                    style: TextStyle(fontSize: 12, color: _textMuted),
                  ),
                  const SizedBox(height: 14),
                  if (_swmRoutes.isEmpty && _swmTrips.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          'No solid waste routes logged for Mettupalayam yet.',
                          style: TextStyle(fontSize: 13, color: _textMuted),
                        ),
                      ),
                    )
                  else
                    ...(_swmTrips.isNotEmpty ? _swmTrips : _swmRoutes)
                        .take(4)
                        .map((item) {
                      final name = item['route'] is Map
                          ? '${item['route']['route_code']} • ${item['route']['name']}'
                          : (item['name']?.toString() ?? 'SWM Route');
                      final pct = (item['progress'] is Map &&
                              item['progress']['percent'] is num)
                          ? (item['progress']['percent'] as num).toInt()
                          : 100;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: _textPrimary,
                                    ),
                                  ),
                                ),
                                Text(
                                  '$pct%',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: pct < 50 ? _amber : _teal,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: (pct / 100).clamp(0.0, 1.0),
                                minHeight: 7,
                                backgroundColor: _surfaceMuted,
                                valueColor: AlwaysStoppedAnimation(
                                  pct < 50 ? _amber : _teal,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  const Divider(height: 20, color: _border),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Live Transfer Weighbridge Telemetry',
                        style: TextStyle(fontSize: 11.5, color: _textMuted),
                      ),
                      TextButton(
                        onPressed: () =>
                            context.go('/municipality/solid-waste'),
                        child: const Text(
                          'Fleet Telemetry →',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _teal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: velocityCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 6, child: swmCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                velocityCard,
                const SizedBox(height: 16),
                swmCard,
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        _buildBottomActionStrip(
          title: 'Direct Statutory & Council Actions',
          buttons: [
            OutlinedButton(
              onPressed: () => context.go('/tenders'),
              style: _outlinedBtnStyle(),
              child: const Text('Open Approvals Queue'),
            ),
            ElevatedButton(
              onPressed: () => context.go('/analytics'),
              style: _tealBtnStyle(),
              child: const Text('Generate Daily Digest'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1000;
            final tradeCard = _buildMtpTradeLicencesCard();
            final crsCard = _buildMtpCrsCard(birthsCount, deathsCount);
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: tradeCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 6, child: crsCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tradeCard,
                const SizedBox(height: 16),
                crsCard,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildMtpTradeLicencesCard() {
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
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Expiring Trade Licences & Enforcement',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      context.go('/municipality/trade-licences/renewals'),
                  child: const Text(
                    'Batch Notice →',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _teal,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          if (_tradeLicences.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'No expiring trade licences queued.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            ..._tradeLicences.take(4).map((l) {
              final name = l['trade_name']?.toString() ?? 'Establishment';
              final status = l['status']?.toString() ?? 'APPROVED';
              final valid = l['valid_until']?.toString().split('T').first ?? '—';
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: _border, width: 0.7)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary,
                            ),
                          ),
                          Text(
                            'Valid until: $valid',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _pill(status, _amberSoft, _amber),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () =>
                          context.go('/municipality/trade-licences'),
                      style: _outlinedBtnStyle(compact: true),
                      child: const Text('Inspect', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildMtpCrsCard(int birthsCount, int deathsCount) {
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
                'Civil Registration System (CRS)',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              _pill('TN-RBD Live Node', _mintSoft, _teal),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _surfaceMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'BIRTHS LOGGED',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: _textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$birthsCount',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _surfaceMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'DEATHS LOGGED',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: _textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$deathsCount',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_vitalEvents.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text(
                  'No vital events logged in MTP-MU queue.',
                  style: TextStyle(fontSize: 12.5, color: _textMuted),
                ),
              ),
            )
          else
            ..._vitalEvents.take(4).map((e) {
              final subject =
                  e['subject_name']?.toString() ?? 'Citizen Record #${e['id']}';
              final status = e['status']?.toString() ?? 'VERIFIED';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        subject,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _textPrimary,
                        ),
                      ),
                    ),
                    _pill(status, _mintSoft, _teal),
                  ],
                ),
              );
            }),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => context.go('/municipality/vital-events'),
              child: const Text(
                'Launch CRS Registry →',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _teal,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // 4. GENERIC LOW-CODE FALLBACK FOR OTHER ROLES
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildGenericLowCodeDashboard(List<dynamic> screens) {
    final roleAccent = AppTheme.roleAccent(
      widget.user?.role,
      branchName: widget.user?.orgUnitName,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopExecutiveHeader(
          breadcrumb:
              '${widget.user?.orgUnitName ?? 'Coimbatore'}  >  Command Dashboard',
          statusPillText: 'SSE Real-Time Sync',
          secondaryPillText: _scopeBadge(widget.user),
          title: _headerTitle(widget.user),
          searchHint: 'Quick search...',
          controls: [
            ElevatedButton.icon(
              onPressed: () => _load(forceRefresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('Reload'),
              style: _tealBtnStyle(),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (!_data.isEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columns = width < 600 ? 1 : width < 920 ? 2 : 4;
              const gap = 14.0;
              final cellWidth = (width - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final w in _data.widgets)
                    SizedBox(
                      width: cellWidth * w.columnSpan.clamp(1, columns) +
                          gap * (w.columnSpan.clamp(1, columns) - 1),
                      height: switch (w.widgetType) {
                        'map' => 300,
                        'table' => 300,
                        'bar_chart' => 256,
                        'pie_chart' => 256,
                        _ => 148,
                      },
                      child: DashboardWidgetCard(
                        data: w,
                        accentColor: roleAccent,
                        onOpen: (route) => context.go(route),
                      ),
                    ),
                ],
              );
            },
          ),
        if (screens.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Text(
            'Your Modules',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final s in screens)
                InkWell(
                  onTap: () => context.go(s.route),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 220,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: _tealSoft,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Icon(screenIcon(s.icon), size: 17, color: _teal),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.labelEn,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SHARED STITCH PRIMITIVES (ZERO DUPLICATION)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildTopExecutiveHeader({
    required String breadcrumb,
    required String statusPillText,
    required String secondaryPillText,
    required String title,
    String? subtitlePill,
    required String searchHint,
    required List<Widget> controls,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  breadcrumb,
                  style: const TextStyle(fontSize: 12.5, color: _textMuted),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _mintSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.circle, size: 7, color: _teal),
                      const SizedBox(width: 6),
                      Text(
                        statusPillText,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _teal,
                        ),
                      ),
                    ],
                  ),
                ),
                _pill(secondaryPillText, _indigoSoft, _indigo),
              ],
            ),
            if (_data.generatedAt != null)
              Text(
                'Synced ${DateFormat('hh:mm a').format(_data.generatedAt!.toLocal())}',
                style: const TextStyle(fontSize: 11.5, color: _textMuted),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                    letterSpacing: -0.4,
                  ),
                ),
                if (subtitlePill != null)
                  _pill(subtitlePill, _surfaceMuted, _textSecondary),
              ],
            ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 225,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(fontSize: 12.5, color: _textPrimary),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: searchHint,
                      hintStyle:
                          const TextStyle(fontSize: 12, color: _textMuted),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 16,
                        color: _textMuted,
                      ),
                      filled: true,
                      fillColor: _surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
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
                ...controls,
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _responsiveFourCards(List<Widget> cards) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 960) {
          return Row(
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i < cards.length - 1) const SizedBox(width: 14),
              ],
            ],
          );
        }
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards.map((c) => SizedBox(width: 260, child: c)).toList(),
        );
      },
    );
  }

  Widget _kpiCard({
    required String label,
    required String value,
    required IconData icon,
    required Color iconColor,
    Widget? badge,
    double? progress,
    Color? progressColor,
    required String footerLeft,
    required String footerLinkLabel,
    Color? footerColor,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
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
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: _textMuted,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 15, color: iconColor),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                    height: 1,
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 8),
                  Flexible(child: badge),
                ],
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 5,
                  backgroundColor: _surfaceMuted,
                  valueColor: AlwaysStoppedAnimation(progressColor ?? _teal),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    footerLeft,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: _textMuted),
                  ),
                ),
                Text(
                  footerLinkLabel,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: footerColor ?? _teal,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVelocityBarCard({
    required String title,
    required String subtitle,
    required List<SeriesPoint> series,
    required String caption,
    required VoidCallback onFilterTap,
  }) {
    final pts = series.take(10).toList();
    final maxY = pts.isEmpty
        ? 10.0
        : pts.map((e) => e.value).reduce(math.max).clamp(5.0, double.infinity);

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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 11.5, color: _textMuted),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  _legendDot('Logged', _teal),
                  const SizedBox(width: 8),
                  _legendDot('Resolved', _indigo),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 165,
            child: pts.isEmpty
                ? const Center(
                    child: Text(
                      'No trend series available yet.',
                      style: TextStyle(fontSize: 12.5, color: _textMuted),
                    ),
                  )
                : BarChart(
                    BarChartData(
                      maxY: maxY * 1.15,
                      borderData: FlBorderData(show: false),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (_) =>
                            const FlLine(color: _border, strokeWidth: 0.7),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (v, _) {
                              final idx = v.toInt();
                              if (idx < 0 || idx >= pts.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  pts[idx].label.length > 5
                                      ? pts[idx].label.substring(pts[idx].label.length - 5)
                                      : pts[idx].label,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: _textMuted,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: [
                        for (int i = 0; i < pts.length; i++)
                          BarChartGroupData(
                            x: i,
                            barsSpace: 3,
                            barRods: [
                              BarChartRodData(
                                toY: pts[i].value,
                                color: _teal,
                                width: 8,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(3),
                                ),
                              ),
                              BarChartRodData(
                                toY: (pts[i].value * 0.86).clamp(0, maxY),
                                color: _indigo,
                                width: 8,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(3),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                caption,
                style: const TextStyle(fontSize: 11.5, color: _textMuted),
              ),
              TextButton(
                onPressed: onFilterTap,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Analytics →',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _teal,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSingleBarChartCard({
    required String title,
    required String subtitle,
    required String badge,
    required List<SeriesPoint> series,
    required Color barColor,
    required VoidCallback onTap,
  }) {
    final pts = series.take(8).toList();
    final maxY = pts.isEmpty
        ? 10.0
        : pts.map((e) => e.value).reduce(math.max).clamp(5.0, double.infinity);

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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 11.5, color: _textMuted),
                    ),
                  ],
                ),
              ),
              _pill(badge, _surfaceMuted, _textSecondary),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 195,
            child: pts.isEmpty
                ? const Center(
                    child: Text(
                      'No collection series available.',
                      style: TextStyle(fontSize: 12.5, color: _textMuted),
                    ),
                  )
                : BarChart(
                    BarChartData(
                      maxY: maxY * 1.15,
                      borderData: FlBorderData(show: false),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (_) =>
                            const FlLine(color: _border, strokeWidth: 0.7),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (v, _) {
                              final idx = v.toInt();
                              if (idx < 0 || idx >= pts.length) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  pts[idx].label,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: _textMuted,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: [
                        for (int i = 0; i < pts.length; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: pts[i].value,
                                color: i == pts.length - 1 ? _indigo : barColor,
                                width: 14,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onTap,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'Revenue Details →',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: _teal,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDonutCategoryCard({
    required String title,
    required String subtitle,
    required List<SeriesPoint> series,
    required String centerLabel,
    required String footerLinkText,
    required VoidCallback onFooterTap,
  }) {
    final total = series.fold<int>(0, (s, e) => s + e.value.round());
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 11.5, color: _textMuted),
                    ),
                  ],
                ),
              ),
              _pill('$total TOTAL', _surfaceMuted, _textSecondary),
            ],
          ),
          const SizedBox(height: 14),
          _buildDonutInnerContent(series: series, centerLabel: centerLabel),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onFooterTap,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                footerLinkText,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: _teal,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDonutInnerContent({
    required List<SeriesPoint> series,
    required String centerLabel,
  }) {
    const sliceColors = [_teal, Color(0xFF14B8A6), _indigo, _amber, Color(0xFF94A3B8)];
    final total = series.fold<double>(0, (s, e) => s + e.value);

    if (series.isEmpty || total == 0) {
      return const SizedBox(
        height: 165,
        child: Center(
          child: Text(
            'No distribution data recorded.',
            style: TextStyle(fontSize: 12.5, color: _textMuted),
          ),
        ),
      );
    }

    return SizedBox(
      height: 165,
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    centerSpaceRadius: 36,
                    sectionsSpace: 2,
                    sections: [
                      for (int i = 0; i < series.length; i++)
                        PieChartSectionData(
                          value: series[i].value,
                          color: sliceColors[i % sliceColors.length],
                          radius: 18,
                          showTitle: false,
                        ),
                    ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${total.round()}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    Text(
                      centerLabel,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: _textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: series.take(5).length,
              itemBuilder: (context, idx) {
                final s = series[idx];
                final pct = total == 0 ? 0 : ((s.value / total) * 100).round();
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: sliceColors[idx % sliceColors.length],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          s.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: _textSecondary,
                          ),
                        ),
                      ),
                      Text(
                        '${s.value.round()} ($pct%)',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _textPrimary,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSeriesBreakdownCard({
    required String title,
    required String subtitle,
    required List<SeriesPoint> series,
    required String footerLeft,
    required String footerRight,
    required VoidCallback onFooterTap,
  }) {
    const dotColors = [_teal, Color(0xFF14B8A6), _indigo, Color(0xFF94A3B8), _amber];
    final total = series.fold<double>(0, (s, e) => s + e.value);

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
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: _textMuted),
          ),
          const SizedBox(height: 18),
          if (series.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Text(
                'No breakdown entries yet.',
                style: TextStyle(fontSize: 12.5, color: _textMuted),
              ),
            )
          else
            ...series.take(5).toList().asMap().entries.map((e) {
              final pct =
                  total == 0 ? 0 : ((e.value.value / total) * 100).round();
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 8,
                      color: dotColors[e.key % dotColors.length],
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        e.value.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _textSecondary,
                        ),
                      ),
                    ),
                    Text(
                      '$pct%',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                  ],
                ),
              );
            }),
          const Divider(height: 16, color: _border),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                footerLeft,
                style: const TextStyle(fontSize: 11.5, color: _textMuted),
              ),
              InkWell(
                onTap: onFooterTap,
                child: Text(
                  footerRight,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _teal,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionStrip({
    required String title,
    required List<Widget> buttons,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.bolt_rounded, size: 17, color: _teal),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
            ],
          ),
          Wrap(spacing: 10, runSpacing: 8, children: buttons),
        ],
      ),
    );
  }

  Widget _dropdownPill({
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: _border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: _textMuted,
          ),
          items: items
              .map((s) => DropdownMenuItem(
                    value: s,
                    child: Text(s, overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  ButtonStyle _tealBtnStyle({bool compact = false}) => ElevatedButton.styleFrom(
        backgroundColor: _teal,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 14,
          vertical: compact ? 7 : 10,
        ),
        minimumSize: compact ? Size.zero : null,
        tapTargetSize:
            compact ? MaterialTapTargetSize.shrinkWrap : MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      );

  ButtonStyle _outlinedBtnStyle({bool compact = false}) => OutlinedButton.styleFrom(
        foregroundColor: _textPrimary,
        backgroundColor: _surface,
        side: const BorderSide(color: _border),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 7 : 10,
        ),
        minimumSize: compact ? Size.zero : null,
        tapTargetSize:
            compact ? MaterialTapTargetSize.shrinkWrap : MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      );

  Widget _pill(String label, Color bg, Color fg, {bool bordered = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: bordered ? Border.all(color: _border) : null,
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
        Icon(Icons.circle, size: 7, color: color),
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

  String _headerTitle(UserModel? u) {
    if (widget.previewRole != null) {
      return 'Previewing ${_pretty(widget.previewRole!)}';
    }
    switch (u?.role) {
      case 'super_admin':
        return 'Platform Operator — Super Admin';
      case 'block_development_officer':
        return 'Block Development Officer — ${u?.orgUnitName ?? 'Panchayat Union'}';
      case 'executive_officer':
        return 'Executive Officer — ${u?.orgUnitName ?? 'Town Panchayat'}';
      case 'panchayat_admin':
      case 'panchayat_secretary':
        return 'Panchayat Admin — ${u?.orgUnitName ?? 'Village Panchayat'}';
      default:
        final name = u?.email.split('@').first.replaceAll('.', ' ') ?? '';
        return name.isEmpty ? 'Executive Dashboard' : 'Welcome, $name';
    }
  }

  String _scopeBadge(UserModel? u) {
    if (u?.isPlatformAdmin == true) return 'Scope: All Tenants (__system__)';
    if (u?.orgUnitName != null && u!.orgUnitName!.isNotEmpty) {
      return 'Scope: ${u.orgUnitName}';
    }
    return 'Scope: Coimbatore District';
  }

  Widget _errorState() {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 80),
        const Icon(Icons.cloud_off_rounded, size: 44, color: _textMuted),
        const SizedBox(height: 14),
        const Text(
          'Could not load your dashboard',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _error!,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: _textMuted),
        ),
        const SizedBox(height: 18),
        Center(
          child: FilledButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try again'),
          ),
        ),
      ],
    );
  }

  Widget _emptyState() {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 80),
        const Icon(Icons.dashboard_customize_rounded,
            size: 44, color: _textMuted),
        const SizedBox(height: 14),
        Text(
          'No panels are configured for ${_pretty(_data.role)}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'A super admin can arrange this role\'s dashboard under Role management → Dashboards.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, height: 1.4, color: _textMuted),
        ),
      ],
    );
  }

  static String _pretty(String raw) {
    if (raw.isEmpty) return raw;
    final s = raw.replaceAll('_', ' ');
    return s[0].toUpperCase() + s.substring(1);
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

class _DashGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFCBD5E1).withValues(alpha: 0.45)
      ..strokeWidth = 1.0;
    const step = 30.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
