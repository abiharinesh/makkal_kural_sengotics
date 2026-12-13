import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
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
  // Stitch design tokens
  static const _canvas = Color(0xFFF8FAFC);
  static const _surface = Color(0xFFFFFFFF);
  static const _border = Color(0xFFE2E8F0);
  static const _textPrimary = Color(0xFF0F172A);
  static const _textSecondary = Color(0xFF475569);
  static const _textMuted = Color(0xFF64748B);
  static const _indigo = Color(0xFF4F46E5);
  static const _indigoSoft = Color(0xFFEEF2FF);
  static const _emerald = Color(0xFF059669);
  static const _emeraldSoft = Color(0xFFECFDF5);
  static const _red = Color(0xFFDC2626);
  static const _redSoft = Color(0xFFFEF2F2);
  static const _amber = Color(0xFFD97706);
  static const _amberSoft = Color(0xFFFFFBEB);

  late final TextEditingController _searchController;
  String _searchQuery = '';
  String _statusFilter = 'All';
  String _categoryFilter = 'All';
  String _urgencyFilter = 'All';
  String _wardFilter = 'All';
  int _rowsPerPage = 20;
  int _currentPage = 0;
  int? _selectedId;
  bool _inspectorClosed = false;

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
      _currentPage = 0;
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
    if (match != null) return match.group(1) ?? '—';
    return '—';
  }

  String _extractWardLabel(ComplaintModel c) {
    final extra = c.voiceCall?.aiExtractedJson;
    final wardNo = extra?['ward_number']?.toString().trim();
    final area = extra?['area_name']?.toString().trim() ??
        extra?['ward_name']?.toString().trim();
    if (wardNo != null && wardNo.isNotEmpty) {
      return area != null && area.isNotEmpty
          ? 'Ward $wardNo • $area'
          : 'Ward $wardNo';
    }
    if (area != null && area.isNotEmpty) return area;
    if (c.panchayat != null && c.panchayat!.name.isNotEmpty) {
      return c.panchayat!.name;
    }
    return 'Unassigned Ward';
  }

  String _extractAssetLabel(ComplaintModel c) {
    if (c.pole != null) {
      final num = c.pole!.poleNumber ?? '#${c.pole!.id}';
      final kp = c.pole!.keypadId;
      return kp != null && kp.isNotEmpty ? 'Pole $num • Keypad $kp' : 'Pole $num';
    }
    if (c.pipeline != null) {
      return 'Line ${c.pipeline!.name ?? '#${c.pipeline!.id}'}';
    }
    if (c.tank != null) {
      return 'Tank ${c.tank!.name}';
    }
    return 'No asset linked';
  }

  String _extractShortAsset(ComplaintModel c) {
    if (c.pole != null) return 'Pole ${c.pole!.poleNumber ?? '#${c.pole!.id}'}';
    if (c.pipeline != null) return c.pipeline!.name ?? 'Pipeline #${c.pipeline!.id}';
    if (c.tank != null) return c.tank!.name;
    return '—';
  }

  String? _extractConfidence(ComplaintModel c) {
    final raw = c.voiceCall?.aiExtractedJson?['confidence'];
    if (raw == null) return null;
    if (raw is num) return raw.toStringAsFixed(raw % 1 == 0 ? 1 : 2);
    return raw.toString();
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

  List<ComplaintModel> get _filteredComplaints {
    final q = _searchQuery.trim().toLowerCase();
    return widget.complaints.where((c) {
      if (_statusFilter != 'All') {
        if (c.status.toLowerCase() != _statusFilter.toLowerCase()) {
          return false;
        }
      }
      if (_categoryFilter != 'All') {
        final cat = (c.complaintType ?? 'other').toLowerCase();
        if (cat != _categoryFilter.toLowerCase()) return false;
      }
      if (_urgencyFilter != 'All') {
        final urg = (c.urgencyLevel ?? 'medium').toLowerCase();
        if (urg != _urgencyFilter.toLowerCase()) return false;
      }
      if (_wardFilter != 'All') {
        if (_extractWardLabel(c) != _wardFilter) return false;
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
  }

  ComplaintModel? _resolveSelected(List<ComplaintModel> filtered) {
    if (_inspectorClosed || filtered.isEmpty) return null;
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
    final pendingCount =
        all.where((c) => c.status == 'pending' || c.status == 'reassign_required').length;
    final activeCount =
        all.where((c) => c.status == 'assigned' || c.status == 'in_progress').length;
    final criticalCount = all
        .where((c) =>
            (c.urgencyLevel == 'critical' || c.urgencyLevel == 'high') &&
            c.status != 'resolved')
        .length;
    final resolvedCount = all.where((c) => c.status == 'resolved').length;
    final slaPct =
        totalCount == 0 ? 0 : ((resolvedCount / totalCount) * 100).round();

    final totalFiltered = filtered.length;
    final totalPages =
        totalFiltered == 0 ? 1 : ((totalFiltered - 1) ~/ _rowsPerPage) + 1;
    final safePage = _currentPage.clamp(0, totalPages - 1);
    final startIdx = safePage * _rowsPerPage;
    final endIdx = (startIdx + _rowsPerPage).clamp(0, totalFiltered);
    final pageItems =
        totalFiltered == 0 ? <ComplaintModel>[] : filtered.sublist(startIdx, endIdx);

    return Container(
      color: _canvas,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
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
            const SizedBox(height: 16),
            _buildFilterBar(),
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
                  final tableCard = _buildTableCard(
                    filtered: filtered,
                    pageItems: pageItems,
                    startIdx: startIdx,
                    endIdx: endIdx,
                    totalFiltered: totalFiltered,
                    safePage: safePage,
                    totalPages: totalPages,
                    selected: selected,
                  );
                  if (selected == null) return tableCard;
                  final inspectorCard = _buildInspectorCard(selected);
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: tableCard),
                        const SizedBox(width: 16),
                        SizedBox(width: 410, child: inspectorCard),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      tableCard,
                      const SizedBox(height: 16),
                      inspectorCard,
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Complaints',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
                letterSpacing: -0.5,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'Track, assign, and resolve citizen civic complaints across wards and utilities',
              style: TextStyle(fontSize: 13, color: _textMuted),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: 'Refresh complaints',
              child: InkWell(
                onTap: widget.onRefresh,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border),
                  ),
                  child: widget.isLoading
                      ? const Padding(
                          padding: EdgeInsets.all(10),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _indigo,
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
            const SizedBox(width: 10),
            ElevatedButton.icon(
              onPressed: widget.onNewComplaint,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text(
                'New Complaint',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _indigo,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ],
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
        trailing: Text(
          'Last 30 days: $last30Count',
          style: const TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: 'PENDING',
        value: '$pendingCount',
        valueColor: _textPrimary,
        trailing: const Text(
          'Awaiting assignment',
          style: TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: 'ASSIGNED / IN PROGRESS',
        value: '$activeCount',
        valueColor: _indigo,
        trailing: const Text(
          'Field team active',
          style: TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: 'CRITICAL / SLA',
        value: '$criticalCount',
        valueColor: _red,
        trailing: _pill('Urgent', _redSoft, _red),
      ),
      _kpiCard(
        label: 'RESOLVED',
        value: '$resolvedCount',
        valueColor: _emerald,
        trailing: Text(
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
          children: cards
              .map((c) => SizedBox(width: 210, child: c))
              .toList(),
        );
      },
    );
  }

  Widget _kpiCard({
    required String label,
    required String value,
    required Color valueColor,
    required Widget trailing,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: valueColor,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: trailing,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 310,
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() {
                _searchQuery = v;
                _currentPage = 0;
              }),
              style: const TextStyle(fontSize: 13, color: _textPrimary),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search by ticket #, phone, pole, or description...',
                hintStyle: const TextStyle(fontSize: 13, color: _textMuted),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: _textMuted,
                ),
                filled: true,
                fillColor: _canvas,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                  borderSide: const BorderSide(color: _indigo),
                ),
              ),
            ),
          ),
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
            onChanged: (v) => setState(() {
              _statusFilter = v;
              _currentPage = 0;
            }),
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
            onChanged: (v) => setState(() {
              _categoryFilter = v;
              _currentPage = 0;
            }),
          ),
          _dropdownPill(
            prefix: 'Urgency',
            value: _urgencyFilter,
            items: const ['All', 'critical', 'high', 'medium', 'low'],
            onChanged: (v) => setState(() {
              _urgencyFilter = v;
              _currentPage = 0;
            }),
          ),
          _dropdownPill(
            prefix: 'Ward / Local Body',
            value: _availableWards.contains(_wardFilter) ? _wardFilter : 'All',
            items: _availableWards,
            onChanged: (v) => setState(() {
              _wardFilter = v;
              _currentPage = 0;
            }),
          ),
          TextButton(
            onPressed: () => setState(() {
              _searchQuery = '';
              _searchController.clear();
              _statusFilter = 'All';
              _categoryFilter = 'All';
              _urgencyFilter = 'All';
              _wardFilter = 'All';
              _currentPage = 0;
            }),
            child: const Text(
              'Clear all',
              style: TextStyle(
                color: _red,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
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
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: _textMuted,
          ),
          style: const TextStyle(
            fontSize: 12.5,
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

  Widget _buildTableCard({
    required List<ComplaintModel> filtered,
    required List<ComplaintModel> pageItems,
    required int startIdx,
    required int endIdx,
    required int totalFiltered,
    required int safePage,
    required int totalPages,
    required ComplaintModel? selected,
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Complaints List ($totalFiltered)',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                  ),
                ),
                const Text(
                  'Sorted by: Latest',
                  style: TextStyle(fontSize: 12, color: _textMuted),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          if (pageItems.isEmpty)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(
                child: Text(
                  'No complaints match your current filters.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 660),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      color: _canvas,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      child: const Row(
                        children: [
                          SizedBox(width: 96, child: _TableHeader('TICKET #')),
                          SizedBox(width: 112, child: _TableHeader('CATEGORY')),
                          SizedBox(
                              width: 150,
                              child: _TableHeader('LOCATION / WARD')),
                          SizedBox(width: 122, child: _TableHeader('CALLER')),
                          SizedBox(width: 86, child: _TableHeader('URGENCY')),
                          SizedBox(width: 100, child: _TableHeader('STATUS')),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: _border),
                    ...pageItems.map((c) {
                      final isSelected = selected?.id == c.id;
                      return InkWell(
                        onTap: () => setState(() {
                          _selectedId = c.id;
                          _inspectorClosed = false;
                        }),
                        child: Container(
                          decoration: BoxDecoration(
                            color: isSelected ? _indigoSoft : _surface,
                            border: const Border(
                              bottom: BorderSide(color: _border, width: 0.7),
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 96,
                                child: Text(
                                  _ticketCode(c),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: _indigo,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 112,
                                child: _categoryBadge(c.complaintType),
                              ),
                              SizedBox(
                                width: 150,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _extractWardLabel(c),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: _textPrimary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      _extractShortAsset(c),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: _textMuted,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 122,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _extractCallerPhone(c),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: _textPrimary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (c.voiceCallId != null ||
                                        c.voiceCall != null) ...[
                                      const SizedBox(height: 3),
                                      _pill('AI Voice Agent', _indigoSoft,
                                          _indigo),
                                    ],
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 86,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: _urgencyPill(c.urgencyLevel),
                                ),
                              ),
                              SizedBox(
                                width: 100,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: _statusPill(c.status),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Text(
                      'Rows per page:',
                      style: TextStyle(fontSize: 12, color: _textMuted),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        border: Border.all(color: _border),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: _rowsPerPage,
                          isDense: true,
                          style: const TextStyle(
                              fontSize: 12, color: _textPrimary),
                          items: const [10, 20, 50]
                              .map(
                                (n) => DropdownMenuItem(
                                  value: n,
                                  child: Text('$n'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() {
                                _rowsPerPage = v;
                                _currentPage = 0;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Text(
                      totalFiltered == 0
                          ? '0 of 0'
                          : '${startIdx + 1}–$endIdx of $totalFiltered',
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded, size: 18),
                      onPressed: safePage > 0
                          ? () => setState(() => _currentPage = safePage - 1)
                          : null,
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded, size: 18),
                      onPressed: safePage < totalPages - 1
                          ? () => setState(() => _currentPage = safePage + 1)
                          : null,
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectorCard(ComplaintModel c) {
    final ticket = _ticketCode(c);
    final callerPhone = _extractCallerPhone(c);
    final ward = _extractWardLabel(c);
    final asset = _extractAssetLabel(c);
    final confidence = _extractConfidence(c);
    final hasVoiceCall =
        c.voiceCall != null || c.voiceCallId != null || c.audioUrl != null;
    final assignedWorker =
        c.assignedElectrician?.email ?? c.assignedPlumber?.email ?? 'Unassigned';
    final lat = c.pole?.latitude ?? c.tank?.latitude;
    final lng = c.pole?.longitude ?? c.tank?.longitude;
    final coords = (lat != null && lng != null)
        ? '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}'
        : 'Pending geo-tag';
    final createdStr =
        DateFormat('dd MMM yyyy, hh:mm a').format(c.createdAt.toLocal());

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
          // Header
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Complaint #$ticket',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    _statusPill(c.status),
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
              IconButton(
                tooltip: 'Close inspector',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded,
                    size: 18, color: _textMuted),
                onPressed: () => setState(() => _inspectorClosed = true),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Quick Action Bar
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (widget.onAssignElectrician != null ||
                  widget.onAssignPlumber != null)
                _buildAssignButton(c),
              if (widget.onUpdateStatus != null) _buildUpdateStatusButton(c),
              if (widget.onUpdateStatus != null && c.status != 'resolved')
                ElevatedButton.icon(
                  onPressed: () => widget.onUpdateStatus!(c, 'resolved'),
                  icon: const Icon(Icons.check_circle_outline_rounded,
                      size: 16),
                  label: const Text(
                    'Mark Resolved',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _emerald,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          // Issue Summary Box
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _canvas,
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
                    fontWeight: FontWeight.w500,
                    color: _textPrimary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _metaPair('Category', c.complaintType ?? 'other'),
                    ),
                    Expanded(
                      child: _metaPair('Urgency', c.urgencyLevel ?? 'medium'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _metaPair('Ward', ward)),
                    Expanded(child: _metaPair('Pole / Asset', asset)),
                  ],
                ),
                const SizedBox(height: 10),
                _metaPair('Caller Phone', callerPhone),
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
                    children: [
                      const Icon(Icons.record_voice_over_rounded,
                          size: 16, color: _indigo),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'Linked AI Voice Agent Call',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _textPrimary,
                          ),
                        ),
                      ),
                      if (confidence != null)
                        _pill('Confidence: $confidence', _emeraldSoft, _emerald),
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
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _canvas,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '"${c.voiceCall!.transcript!}"',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: _textPrimary,
                              height: 1.4,
                            ),
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (c.voiceCall?.transcriptEnglish != null &&
                              c.voiceCall!.transcriptEnglish!
                                  .trim()
                                  .isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              '"${c.voiceCall!.transcriptEnglish!}"',
                              style: const TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                color: _textMuted,
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          // Resolution & Field Verification
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _canvas,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'RESOLUTION & FIELD VERIFICATION',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _textMuted,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 10),
                _verificationRow(
                  icon: Icons.engineering_outlined,
                  label: 'Assigned Worker',
                  value: assignedWorker,
                ),
                const SizedBox(height: 8),
                _verificationRow(
                  icon: Icons.schedule_rounded,
                  label: 'Logged At',
                  value: createdStr,
                ),
                const SizedBox(height: 8),
                _verificationRow(
                  icon: Icons.location_on_outlined,
                  label: 'Geotagged Coordinates',
                  value: coords,
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.photo_camera_outlined,
                            size: 15, color: _textMuted),
                        SizedBox(width: 6),
                        Text(
                          'Field Photo Status',
                          style:
                              TextStyle(fontSize: 12.5, color: _textSecondary),
                        ),
                      ],
                    ),
                    c.status == 'resolved'
                        ? _pill('Verified', _emeraldSoft, _emerald)
                        : _pill('Awaiting upload', _indigoSoft, _indigo),
                  ],
                ),
                if (widget.onResolveWithPole != null &&
                    c.status == 'manual_review') ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => widget.onResolveWithPole!(c),
                      icon: const Icon(Icons.pin_drop_outlined, size: 16),
                      label: const Text('Assign Pole & Resolve'),
                    ),
                  ),
                ],
              ],
            ),
          ),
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _border),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.person_add_alt_1_outlined,
                  size: 15, color: _textPrimary),
              SizedBox(width: 6),
              Text(
                'Assign Electrician / Plumber',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _textPrimary,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return OutlinedButton.icon(
      onPressed: () => widget.onAssignElectrician?.call(c),
      icon: const Icon(Icons.person_add_alt_1_outlined, size: 15),
      label: const Text(
        'Assign Electrician / Plumber',
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: _textPrimary,
        side: const BorderSide(color: _border),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _border),
        ),
        child: const Text(
          'Update Status',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: _textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _metaPair(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: _textMuted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: _textPrimary,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _verificationRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: _textMuted),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: _textSecondary),
            ),
          ],
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _textPrimary,
            ),
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _categoryBadge(String? type) {
    final t = (type ?? 'other').toLowerCase();
    IconData icon = Icons.report_problem_outlined;
    if (t.contains('light')) icon = Icons.lightbulb_outline_rounded;
    if (t.contains('water')) icon = Icons.water_drop_outlined;
    if (t.contains('garbage')) icon = Icons.delete_outline_rounded;
    if (t.contains('drainage')) icon = Icons.waves_rounded;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: _textSecondary),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            t,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _urgencyPill(String? urgency) {
    final u = (urgency ?? 'medium').toLowerCase();
    if (u == 'critical' || u == 'high') {
      return _pill(u, _redSoft, _red);
    }
    if (u == 'low') {
      return _pill(u, _canvas, _textSecondary);
    }
    return _pill(u, _indigoSoft, _indigo);
  }

  Widget _statusPill(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
        return _pill('resolved', _emeraldSoft, _emerald);
      case 'assigned':
      case 'in_progress':
        return _pill(status, _indigoSoft, _indigo);
      case 'manual_review':
      case 'reassign_required':
      case 'rejected':
        return _pill(status, _redSoft, _red);
      default:
        return _pill(status, _amberSoft, _amber);
    }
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
        border: Border.all(color: _red.withValues(alpha: 0.3)),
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
        child: CircularProgressIndicator(color: _indigo),
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  final String text;
  const _TableHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: Color(0xFF64748B),
        letterSpacing: 0.4,
      ),
    );
  }
}
