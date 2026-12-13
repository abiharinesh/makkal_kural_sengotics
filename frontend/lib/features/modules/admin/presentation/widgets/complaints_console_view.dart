import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:makkal_kural/features/modules/admin/data/models/complaint_model.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/widgets/voice_agent_audio_player.dart';

class ComplaintsConsoleView extends StatefulWidget {
  final List<ComplaintModel> complaints;
  final bool isLoading;
  final String? errorMessage;
  final String initialQuery;
  final VoidCallback onRefresh;
  final VoidCallback onNewComplaint;
  final Future<void> Function(ComplaintModel complaint)? onAssignElectrician;
  final Future<void> Function(ComplaintModel complaint)? onAssignPlumber;
  final Future<void> Function(ComplaintModel complaint, String status)?
      onUpdateStatus;
  final Future<void> Function(ComplaintModel complaint)? onResolveWithPole;

  const ComplaintsConsoleView({
    super.key,
    required this.complaints,
    required this.isLoading,
    this.errorMessage,
    this.initialQuery = '',
    required this.onRefresh,
    required this.onNewComplaint,
    this.onAssignElectrician,
    this.onAssignPlumber,
    this.onUpdateStatus,
    this.onResolveWithPole,
  });

  @override
  State<ComplaintsConsoleView> createState() => _ComplaintsConsoleViewState();
}

class _ComplaintsConsoleViewState extends State<ComplaintsConsoleView> {
  // Civic Teal & Slate Design Tokens matching mockup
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
  static const _slateMarker = Color(0xFF334155);

  late final TextEditingController _searchController;
  String _searchQuery = '';
  String _statusFilter = 'All';
  String _categoryFilter = 'All';
  String _urgencyFilter = 'All';
  String _wardFilter = 'All';
  String _mapCategoryFilter = 'All';
  bool _sortBySla = true;
  int? _selectedId;

  @override
  void initState() {
    super.initState();
    _searchQuery = widget.initialQuery.trim();
    _searchController = TextEditingController(text: _searchQuery);
  }

  @override
  void didUpdateWidget(covariant ComplaintsConsoleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.initialQuery.trim();
    if (next != oldWidget.initialQuery.trim() && next != _searchQuery) {
      _searchQuery = next;
      _searchController.text = next;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _ticketCode(ComplaintModel c) {
    final orgName = (c.panchayat?.name ?? '').toLowerCase();
    if (orgName.contains('coimbatore')) return 'CBE-MC-${c.id}';
    return 'MK-${c.id}';
  }

  String _orgDisplayName(List<ComplaintModel> list) {
    for (final c in list) {
      final n = c.panchayat?.name.trim();
      if (n != null && n.isNotEmpty) return n;
    }
    return 'Coimbatore Municipal Corp';
  }

  String _extractCallerPhone(ComplaintModel c) {
    final extra = c.voiceCall?.aiExtractedJson;
    if (extra != null) {
      for (final key in ['caller_phone', 'customer_number', 'phone', 'from']) {
        final v = extra[key]?.toString().trim();
        if (v != null && v.isNotEmpty) return v;
      }
    }
    final desc = c.description ?? '';
    final match = RegExp(r'Caller:\s*([+\d-]{6,})', caseSensitive: false)
        .firstMatch(desc);
    if (match != null) return match.group(1) ?? '';
    return '';
  }

  String _extractWardLabel(ComplaintModel c) {
    final extra = c.voiceCall?.aiExtractedJson;
    final wardNo = extra?['ward_number']?.toString().trim();
    final area = extra?['area_name']?.toString().trim() ??
        extra?['ward_name']?.toString().trim();
    if (wardNo != null && wardNo.isNotEmpty) {
      return area != null && area.isNotEmpty
          ? 'Ward $wardNo $area'
          : 'Ward $wardNo';
    }
    if (area != null && area.isNotEmpty) return area;
    if (c.panchayat != null && c.panchayat!.name.isNotEmpty) {
      return c.panchayat!.name;
    }
    return 'Ward Unassigned';
  }

  String _extractAssetLabel(ComplaintModel c) {
    if (c.pole != null) {
      return 'Pole ${c.pole!.poleNumber ?? '#${c.pole!.id}'}';
    }
    if (c.pipeline != null) {
      return c.pipeline!.name ?? 'Mainline #${c.pipeline!.id}';
    }
    if (c.tank != null) {
      return c.tank!.name;
    }
    final t = (c.complaintType ?? '').toLowerCase();
    if (t.contains('water')) return 'Valve #${c.id}';
    if (t.contains('garbage')) return 'Bin #${c.id}';
    if (t.contains('drainage')) return 'Mainline #${c.id}';
    return 'Pole #${c.id}';
  }

  List<String> get _availableWards {
    final set = <String>{};
    for (final c in widget.complaints) {
      final w = _extractWardLabel(c);
      if (w.isNotEmpty) set.add(w);
    }
    final list = set.toList()..sort();
    return ['All', ...list];
  }

  int _urgencyRank(String? u) {
    switch ((u ?? 'medium').toLowerCase()) {
      case 'critical':
        return 0;
      case 'high':
        return 1;
      case 'medium':
        return 2;
      default:
        return 3;
    }
  }

  List<ComplaintModel> get _filteredComplaints {
    final q = _searchQuery.trim().toLowerCase();
    final list = widget.complaints.where((c) {
      if (_statusFilter != 'All' &&
          c.status.toLowerCase() != _statusFilter.toLowerCase()) {
        return false;
      }
      if (_categoryFilter != 'All' &&
          (c.complaintType ?? 'other').toLowerCase() !=
              _categoryFilter.toLowerCase()) {
        return false;
      }
      if (_urgencyFilter != 'All' &&
          (c.urgencyLevel ?? 'medium').toLowerCase() !=
              _urgencyFilter.toLowerCase()) {
        return false;
      }
      if (_wardFilter != 'All' && _extractWardLabel(c) != _wardFilter) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay = [
          _ticketCode(c),
          c.id.toString(),
          _extractCallerPhone(c),
          _extractWardLabel(c),
          _extractAssetLabel(c),
          c.description ?? '',
          c.complaintType ?? '',
          c.voiceCall?.transcript ?? '',
          c.voiceCall?.transcriptEnglish ?? '',
        ].join(' ').toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    if (_sortBySla) {
      list.sort((a, b) {
        final r =
            _urgencyRank(a.urgencyLevel).compareTo(_urgencyRank(b.urgencyLevel));
        if (r != 0) return r;
        return b.createdAt.compareTo(a.createdAt);
      });
    } else {
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return list;
  }

  ComplaintModel? _resolveSelected(List<ComplaintModel> filtered) {
    if (filtered.isEmpty) return null;
    if (_selectedId != null) {
      for (final c in filtered) {
        if (c.id == _selectedId) return c;
      }
    }
    return filtered.first;
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.complaints;
    final filtered = _filteredComplaints;
    final selected = _resolveSelected(filtered);

    final totalCount = all.length;
    final now = DateTime.now();
    final last30Count =
        all.where((c) => now.difference(c.createdAt).inDays <= 30).length;
    final pendingCount = all
        .where((c) => c.status == 'pending' || c.status == 'reassign_required')
        .length;
    final activeCount = all
        .where((c) => c.status == 'assigned' || c.status == 'in_progress')
        .length;
    final criticalCount = all
        .where((c) =>
            (c.urgencyLevel == 'critical' || c.urgencyLevel == 'high') &&
            c.status != 'resolved')
        .length;
    final resolvedCount = all.where((c) => c.status == 'resolved').length;
    final slaPct =
        totalCount == 0 ? 0 : ((resolvedCount / totalCount) * 100).round();

    return Container(
      color: _canvas,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopBar(_orgDisplayName(all)),
            const SizedBox(height: 16),
            _buildKpiRow(
              totalCount: totalCount,
              last30Count: last30Count,
              pendingCount: pendingCount,
              activeCount: activeCount,
              criticalCount: criticalCount,
              resolvedCount: resolvedCount,
              slaPct: slaPct,
            ),
            if (widget.errorMessage != null) ...[
              const SizedBox(height: 12),
              _buildErrorBanner(widget.errorMessage!),
            ],
            const SizedBox(height: 16),
            if (widget.isLoading && all.isEmpty)
              _buildLoadingCard()
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 980;
                  final queuePane = _buildQueuePane(filtered, selected);
                  final rightPane = _buildRightWorkspace(
                    filtered: filtered,
                    selected: selected,
                    orgName: _orgDisplayName(all),
                  );
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 4, child: queuePane),
                        const SizedBox(width: 16),
                        Expanded(flex: 6, child: rightPane),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      queuePane,
                      const SizedBox(height: 16),
                      rightPane,
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(String orgName) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                orgName,
                style: const TextStyle(fontSize: 13, color: _textMuted),
              ),
              const Text('>', style: TextStyle(color: _textMuted)),
              const Text(
                'Citizen Services',
                style: TextStyle(fontSize: 13, color: _textMuted),
              ),
              const Text('>', style: TextStyle(color: _textMuted)),
              const Text(
                'Complaints',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _textPrimary,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _tealSoft,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: _teal.withValues(alpha: 0.2)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: _teal),
                    SizedBox(width: 6),
                    Text(
                      'AI Dispatch: Live',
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
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: const TextStyle(fontSize: 13, color: _textPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search ticket, ward, or phone...',
                    hintStyle:
                        const TextStyle(fontSize: 12.5, color: _textMuted),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 17,
                      color: _textMuted,
                    ),
                    filled: true,
                    fillColor: _canvas,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 9),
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
                onPressed: () => context.go('/announcements'),
                icon: const Icon(Icons.campaign_outlined, size: 17),
                label: const Text(
                  'Notices & Support',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _teal,
                  side: const BorderSide(color: _border),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: widget.onNewComplaint,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text(
                  'New Complaint',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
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
              Tooltip(
                message: 'Refresh complaints',
                child: InkWell(
                  onTap: widget.onRefresh,
                  borderRadius: BorderRadius.circular(9),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: _border),
                    ),
                    child: widget.isLoading
                        ? const Padding(
                            padding: EdgeInsets.all(9),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _teal,
                            ),
                          )
                        : const Icon(
                            Icons.refresh_rounded,
                            size: 18,
                            color: _textSecondary,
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

  Widget _buildKpiRow({
    required int totalCount,
    required int last30Count,
    required int pendingCount,
    required int activeCount,
    required int criticalCount,
    required int resolvedCount,
    required int slaPct,
  }) {
    final cards = [
      _kpiCard(
        label: 'TOTAL COMPLAINTS',
        value: '$totalCount',
        valueColor: _textPrimary,
        subtitle: Text(
          'Last 30 days: $last30Count',
          style: const TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: 'PENDING',
        value: '$pendingCount',
        valueColor: _indigo,
        subtitle: const Text(
          'Awaiting assignment',
          style: TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: 'ACTIVE / IN PROGRESS',
        value: '$activeCount',
        valueColor: _teal,
        subtitle: const Text(
          'Field team active',
          style: TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: 'CRITICAL / SLA',
        value: '$criticalCount',
        valueColor: _red,
        borderColor: _redBorder,
        subtitle: Align(
          alignment: Alignment.centerLeft,
          child: _pill('Urgent', _redSoft, _red),
        ),
      ),
      _kpiCard(
        label: 'RESOLVED',
        value: '$resolvedCount',
        valueColor: _teal,
        subtitle: Text(
          '$slaPct% SLA met',
          style: const TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 960) {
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
          children: cards.map((c) => SizedBox(width: 210, child: c)).toList(),
        );
      },
    );
  }

  Widget _kpiCard({
    required String label,
    required String value,
    required Color valueColor,
    required Widget subtitle,
    Color? borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor ?? _border),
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
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: valueColor,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 8),
          subtitle,
        ],
      ),
    );
  }

  Widget _buildQueuePane(
    List<ComplaintModel> filtered,
    ComplaintModel? selected,
  ) {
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
              Expanded(
                child: Text(
                  'Active Complaints Queue (${filtered.length})',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
              ),
              InkWell(
                onTap: () => setState(() => _sortBySla = !_sortBySla),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _canvas,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sort_rounded,
                          size: 15, color: _textSecondary),
                      const SizedBox(width: 5),
                      Text(
                        _sortBySla ? 'Sort: SLA' : 'Sort: Latest',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _dropdownPill(
                prefix: 'Status',
                value: _statusFilter,
                items: const [
                  'All',
                  'pending',
                  'assigned',
                  'in_progress',
                  'resolved',
                  'manual_review',
                  'reassign_required',
                  'rejected',
                ],
                onChanged: (v) => setState(() => _statusFilter = v),
              ),
              _dropdownPill(
                prefix: 'Category',
                value: _categoryFilter,
                items: const [
                  'All',
                  'street_light',
                  'water',
                  'garbage',
                  'drainage',
                ],
                onChanged: (v) => setState(() => _categoryFilter = v),
              ),
              _dropdownPill(
                prefix: 'Urgency',
                value: _urgencyFilter,
                items: const ['All', 'critical', 'high', 'medium', 'low'],
                onChanged: (v) => setState(() => _urgencyFilter = v),
              ),
              _dropdownPill(
                prefix: 'Ward',
                value: _availableWards.contains(_wardFilter) ? _wardFilter : 'All',
                items: _availableWards,
                onChanged: (v) => setState(() => _wardFilter = v),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Text(
                  'No complaints match your filters.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            ...filtered.map((c) => _buildQueueCard(c, selected?.id == c.id)),
        ],
      ),
    );
  }

  Widget _buildQueueCard(ComplaintModel c, bool isSelected) {
    final ticket = _ticketCode(c);
    final ward = _extractWardLabel(c);
    final asset = _extractAssetLabel(c);
    final phone = _extractCallerPhone(c);
    final hasVoice = c.voiceCallId != null || c.voiceCall != null;
    final sourceLabel = hasVoice
        ? (phone.isNotEmpty ? 'AI Voice Agent ($phone)' : 'AI Voice Agent')
        : 'Citizen Portal';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => setState(() => _selectedId = c.id),
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isSelected ? _teal : _border,
              width: isSelected ? 1.6 : 1.0,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: _teal.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        ticket,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _urgencyPill(c.urgencyLevel),
                    ],
                  ),
                  _statusPillWithDot(c.status),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                (c.description != null && c.description!.trim().isNotEmpty)
                    ? c.description!
                    : '${c.complaintType ?? 'Civic'} issue reported',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _textPrimary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.location_on_outlined,
                          size: 13.5, color: _textMuted),
                      const SizedBox(width: 4),
                      Text(
                        ward,
                        style:
                            const TextStyle(fontSize: 12, color: _textMuted),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_categoryIcon(c.complaintType),
                          size: 13.5, color: _textMuted),
                      const SizedBox(width: 4),
                      Text(
                        asset,
                        style:
                            const TextStyle(fontSize: 12, color: _textMuted),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    hasVoice
                        ? Icons.phone_in_talk_outlined
                        : Icons.smartphone_rounded,
                    size: 13.5,
                    color: _textMuted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      sourceLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        color: _textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRightWorkspace({
    required List<ComplaintModel> filtered,
    required ComplaintModel? selected,
    required String orgName,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCivicAssetMapCard(
          filtered: filtered,
          selected: selected,
          orgName: orgName,
        ),
        if (selected != null) ...[
          const SizedBox(height: 16),
          _buildDispatchInspector(selected),
        ],
      ],
    );
  }

  Widget _buildCivicAssetMapCard({
    required List<ComplaintModel> filtered,
    required ComplaintModel? selected,
    required String orgName,
  }) {
    final mapItems = filtered.where((c) {
      if (_mapCategoryFilter == 'All') return true;
      return (c.complaintType ?? '').toLowerCase() == _mapCategoryFilter;
    }).toList();
    final visiblePins = mapItems.take(6).toList();
    final selectedItem = selected ?? (visiblePins.isNotEmpty ? visiblePins.first : null);

    final lat = selectedItem?.pole?.latitude ??
        selectedItem?.tank?.latitude ??
        11.0086;
    final lng = selectedItem?.pole?.longitude ??
        selectedItem?.tank?.longitude ??
        76.9510;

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
            children: [
              const Icon(Icons.map_outlined, size: 18, color: _teal),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${orgName.split(' ').first} Civic Asset Map',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _mapFilterChip('All', 'All Assets'),
              _mapFilterChip('street_light', 'Street Lights'),
              _mapFilterChip('water', 'Water'),
              _mapFilterChip('garbage', 'Garbage'),
              _mapFilterChip('drainage', 'Drainage'),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 250,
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
                    child: CustomPaint(painter: _CivicGridPainter()),
                  ),
                  for (int i = 0; i < visiblePins.length; i++)
                    _buildMapPin(visiblePins[i], i, selectedItem?.id),
                  if (selectedItem != null)
                    Positioned(
                      left: 14,
                      bottom: 14,
                      child: Container(
                        width: 245,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _surface,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: _border),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    _extractAssetLabel(selectedItem),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: _textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                _pill('Selected Asset', _tealSoft, _teal),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _extractWardLabel(selectedItem),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: _textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${lat.toStringAsFixed(4)}° N, ${lng.toStringAsFixed(4)}° E',
                              style: const TextStyle(
                                fontSize: 11,
                                color: _textMuted,
                              ),
                            ),
                          ],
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

  Widget _buildMapPin(ComplaintModel c, int index, int? selectedId) {
    // Spread pins cleanly across the map canvas
    const offsets = [
      Offset(0.18, 0.22),
      Offset(0.54, 0.14),
      Offset(0.75, 0.36),
      Offset(0.62, 0.64),
      Offset(0.32, 0.42),
      Offset(0.78, 0.72),
    ];
    final pos = offsets[index % offsets.length];
    final isSelected = c.id == selectedId;
    final t = (c.complaintType ?? '').toLowerCase();
    Color badgeColor = _teal;
    if (t.contains('water')) badgeColor = _red;
    if (t.contains('garbage')) badgeColor = _slateMarker;
    if (t.contains('drainage')) badgeColor = _indigo;

    return Align(
      alignment: Alignment(pos.dx * 2 - 1, pos.dy * 2 - 1),
      child: GestureDetector(
        onTap: () => setState(() => _selectedId = c.id),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(6),
                border: isSelected
                    ? Border.all(color: Colors.white, width: 2)
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: badgeColor.withValues(alpha: 0.28),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                _extractAssetLabel(c),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: isSelected ? 14 : 10,
              height: isSelected ? 14 : 10,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mapFilterChip(String key, String label) {
    final active = _mapCategoryFilter == key;
    return InkWell(
      onTap: () => setState(() => _mapCategoryFilter = key),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? _teal : _surfaceMuted,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : _textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildDispatchInspector(ComplaintModel c) {
    final ticket = _ticketCode(c);
    final ward = _extractWardLabel(c);
    final asset = _extractAssetLabel(c);
    final callerPhone = _extractCallerPhone(c);
    final hasVoiceCall =
        c.voiceCall != null || c.voiceCallId != null || c.audioUrl != null;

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
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Ticket #$ticket Dispatch Inspector',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _textPrimary,
                          ),
                        ),
                        _statusPill(c.status),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$ward • $asset',
                      style:
                          const TextStyle(fontSize: 12.5, color: _textMuted),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copy ticket #',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_rounded,
                    size: 16, color: _textMuted),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: ticket));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Copied $ticket')),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.onAssignElectrician != null ||
                  widget.onAssignPlumber != null)
                _buildAssignButton(c),
              if (widget.onUpdateStatus != null) _buildUpdateStatusButton(c),
              if (widget.onUpdateStatus != null && c.status != 'resolved')
                ElevatedButton(
                  onPressed: () => widget.onUpdateStatus!(c, 'resolved'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _teal,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Mark Resolved',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              if (widget.onResolveWithPole != null &&
                  c.status == 'manual_review')
                OutlinedButton(
                  onPressed: () => widget.onResolveWithPole!(c),
                  child: const Text('Assign Pole & Resolve'),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _surfaceMuted.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ISSUE SUMMARY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _textMuted,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  (c.description != null && c.description!.trim().isNotEmpty)
                      ? c.description!
                      : 'No description provided.',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: _textPrimary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          if (hasVoiceCall) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(10),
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
                          Icon(Icons.record_voice_over_outlined,
                              size: 16, color: _teal),
                          SizedBox(width: 6),
                          Text(
                            'Linked AI Voice Agent Call',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary,
                            ),
                          ),
                        ],
                      ),
                      if (callerPhone.isNotEmpty)
                        Text(
                          'Caller: $callerPhone',
                          style: const TextStyle(
                              fontSize: 12, color: _textMuted),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  VoiceAudioPlayer(
                    audioUrl: c.voiceCall?.audioUrl ?? c.audioUrl ?? '',
                    voiceCallId: c.voiceCallId ?? c.voiceCall?.id,
                    title: 'Call Recording #$ticket',
                  ),
                  if (c.voiceCall?.transcript != null &&
                      c.voiceCall!.transcript!.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'AI Agent (TA): "${c.voiceCall!.transcript!}"',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _textPrimary,
                        height: 1.4,
                      ),
                    ),
                  ],
                  if (c.voiceCall?.transcriptEnglish != null &&
                      c.voiceCall!.transcriptEnglish!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Translation (EN): "${c.voiceCall!.transcriptEnglish!}"',
                      style: const TextStyle(
                        fontSize: 12,
                        color: _textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAssignButton(ComplaintModel c) {
    if (widget.onAssignElectrician != null && widget.onAssignPlumber != null) {
      return PopupMenuButton<String>(
        onSelected: (val) {
          if (val == 'electrician') widget.onAssignElectrician!(c);
          if (val == 'plumber') widget.onAssignPlumber!(c);
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'electrician',
            child: Text('Assign Electrician'),
          ),
          PopupMenuItem(
            value: 'plumber',
            child: Text('Assign Plumber'),
          ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _border),
          ),
          child: const Text(
            'Assign Crew',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _textPrimary,
            ),
          ),
        ),
      );
    }
    return OutlinedButton(
      onPressed: () => widget.onAssignElectrician?.call(c),
      style: OutlinedButton.styleFrom(
        foregroundColor: _textPrimary,
        side: const BorderSide(color: _border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: const Text(
        'Assign Crew',
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _buildUpdateStatusButton(ComplaintModel c) {
    return PopupMenuButton<String>(
      onSelected: (status) => widget.onUpdateStatus!(c, status),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'pending', child: Text('Pending')),
        PopupMenuItem(value: 'in_progress', child: Text('In Progress')),
        PopupMenuItem(value: 'resolved', child: Text('Resolved')),
        PopupMenuItem(value: 'manual_review', child: Text('Manual Review')),
        PopupMenuItem(value: 'rejected', child: Text('Rejected')),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _border),
        ),
        child: const Text(
          'Update Status',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: _textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _dropdownPill({
    required String prefix,
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: _textMuted,
          ),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
          items: items
              .map(
                (item) => DropdownMenuItem<String>(
                  value: item,
                  child: Text(
                    item == 'All' ? '$prefix: All' : item,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  IconData _categoryIcon(String? type) {
    final t = (type ?? '').toLowerCase();
    if (t.contains('light')) return Icons.lightbulb_outline_rounded;
    if (t.contains('water')) return Icons.water_drop_outlined;
    if (t.contains('garbage')) return Icons.delete_outline_rounded;
    if (t.contains('drainage')) return Icons.waves_rounded;
    return Icons.build_outlined;
  }

  Widget _urgencyPill(String? urgency) {
    final u = (urgency ?? 'medium').toLowerCase();
    final label = u.isEmpty ? 'Medium' : '${u[0].toUpperCase()}${u.substring(1)}';
    if (u == 'critical' || u == 'high') {
      return _pill(label, _redSoft, _red);
    }
    if (u == 'low') {
      return _pill(label, _surfaceMuted, _textSecondary);
    }
    return _pill(label, _indigoSoft, _indigo);
  }

  Widget _statusPill(String status) {
    final label = status.isEmpty
        ? 'Pending'
        : '${status[0].toUpperCase()}${status.substring(1)}';
    switch (status.toLowerCase()) {
      case 'resolved':
        return _pill(label, _mintSoft, _teal);
      case 'assigned':
      case 'in_progress':
        return _pill(label, _indigoSoft, _indigo);
      case 'manual_review':
      case 'reassign_required':
      case 'rejected':
        return _pill(label, _redSoft, _red);
      default:
        return _pill(label, _indigoSoft, _indigo);
    }
  }

  Widget _statusPillWithDot(String status) {
    final label = status.isEmpty
        ? 'Pending'
        : '${status[0].toUpperCase()}${status.substring(1)}';
    Color bg = _indigoSoft;
    Color fg = _indigo;
    if (status == 'resolved') {
      bg = _mintSoft;
      fg = _teal;
    } else if (status == 'assigned' || status == 'in_progress') {
      bg = _tealSoft;
      fg = _teal;
    } else if (status == 'manual_review' ||
        status == 'reassign_required' ||
        status == 'rejected') {
      bg = _redSoft;
      fg = _red;
    }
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

  Widget _buildErrorBanner(String msg) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _redSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _redBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, size: 18, color: _red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              msg,
              style: const TextStyle(fontSize: 13, color: _red),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingCard() {
    return Container(
      height: 280,
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: const Center(
        child: CircularProgressIndicator(color: _teal),
      ),
    );
  }
}

class _CivicGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0).withValues(alpha: 0.75)
      ..strokeWidth = 1.0;

    const step = 36.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Subtle civic road avenues
    final roadPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 6.0;
    canvas.drawLine(
      Offset(0, size.height * 0.42),
      Offset(size.width, size.height * 0.42),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.48, 0),
      Offset(size.width * 0.48, size.height),
      roadPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
