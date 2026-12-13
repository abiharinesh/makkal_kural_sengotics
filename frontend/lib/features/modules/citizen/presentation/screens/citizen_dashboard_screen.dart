import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:makkal_kural/core/models/pole_model.dart';
import 'package:makkal_kural/features/auth/bloc/auth_bloc.dart';
import 'package:makkal_kural/features/auth/bloc/auth_event.dart';
import 'package:makkal_kural/features/modules/admin/data/models/complaint_model.dart';
import 'package:makkal_kural/features/modules/citizen/bloc/citizen_bloc.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/widgets/voice_agent_audio_player.dart';

class CitizenDashboardScreen extends StatelessWidget {
  const CitizenDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => CitizenBloc()..add(LoadCitizenDashboard()),
      child: const _CitizenDashboardView(),
    );
  }
}

class _CitizenDashboardView extends StatefulWidget {
  const _CitizenDashboardView();

  @override
  State<_CitizenDashboardView> createState() => _CitizenDashboardViewState();
}

class _CitizenDashboardViewState extends State<_CitizenDashboardView> {
  // Stitch Teal & Slate Civic Design Tokens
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

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _feedbackController = TextEditingController();

  String _searchQuery = '';
  String _mapCategoryFilter = 'All';
  int _activeTab = 0; // 0: My Complaints, 1: AI Voice Agent Calls, 2: Feedback
  int? _selectedPoleId;
  int _feedbackRating = 4;
  String _feedbackCategory = 'Street Lights';

  @override
  void dispose() {
    _searchController.dispose();
    _feedbackController.dispose();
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
          ? 'Ward $wardNo • $area'
          : 'Ward $wardNo';
    }
    if (area != null && area.isNotEmpty) return area;
    return c.panchayat?.name ?? 'Ward 1';
  }

  bool _isPoleFaulty(PoleModel p) {
    final active = (p.complaintStatusCounts['pending'] ?? 0) +
        (p.complaintStatusCounts['assigned'] ?? 0) +
        (p.complaintStatusCounts['in_progress'] ?? 0) +
        (p.complaintStatusCounts['reassign_required'] ?? 0) +
        (p.complaintStatusCounts['manual_review'] ?? 0);
    if (active > 0) return true;
    return p.complaintsCount > 0 &&
        (p.complaintStatusCounts['resolved'] ?? 0) < p.complaintsCount;
  }

  PoleModel? _resolveSelectedPole(List<PoleModel> poles) {
    if (poles.isEmpty) return null;
    if (_selectedPoleId != null) {
      for (final p in poles) {
        if (p.id == _selectedPoleId) return p;
      }
    }
    for (final p in poles) {
      if (_isPoleFaulty(p)) return p;
    }
    return poles.first;
  }

  List<ComplaintModel> _filterComplaints(List<ComplaintModel> source) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return source;
    return source.where((c) {
      final hay = [
        _ticketCode(c),
        c.id.toString(),
        c.description ?? '',
        c.complaintType ?? '',
        c.pole?.poleNumber ?? '',
        _extractWardLabel(c),
        _extractCallerPhone(c),
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.read<AuthBloc>().currentUser;
    final orgName = user?.orgUnitName ?? 'Coimbatore Municipal Corporation';
    final email = user?.email ?? 'Citizen';
    final initials =
        email.isNotEmpty ? email.substring(0, 2).toUpperCase() : 'CT';

    return Scaffold(
      backgroundColor: _canvas,
      body: BlocListener<CitizenBloc, CitizenState>(
        listener: (context, state) {
          if (state is CitizenComplaintSubmitSuccess) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: _teal,
              ),
            );
          } else if (state is CitizenError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: _red,
              ),
            );
          }
        },
        child: BlocBuilder<CitizenBloc, CitizenState>(
          builder: (context, state) {
            final poles = state is CitizenDashboardLoaded
                ? state.poles
                : <PoleModel>[];
            final complaints = state is CitizenDashboardLoaded
                ? state.complaints
                : <ComplaintModel>[];
            final announcements = state is CitizenDashboardLoaded
                ? state.announcements
                : <Map<String, dynamic>>[];
            final voiceHistory = state is CitizenDashboardLoaded
                ? state.voiceHistory
                : const <String, dynamic>{};

            final filteredComplaints = _filterComplaints(complaints);
            final selectedPole = _resolveSelectedPole(poles);
            final helpline =
                voiceHistory['helpline']?.toString() ?? '+91 44 4761 4317';

            return Column(
              children: [
                _buildTopNavBar(
                  context: context,
                  orgName: orgName,
                  helpline: helpline,
                  initials: initials,
                  poles: poles,
                  selectedPole: selectedPole,
                ),
                Expanded(
                  child: state is CitizenLoading && poles.isEmpty
                      ? const Center(
                          child: CircularProgressIndicator(color: _teal),
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildKpiRow(
                                complaints: complaints,
                                poles: poles,
                                announcementsCount: announcements.length,
                              ),
                              const SizedBox(height: 16),
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final wide = constraints.maxWidth >= 960;
                                  final leftCol = Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildWardAssetMapCard(
                                        context: context,
                                        orgName: orgName,
                                        poles: poles,
                                        selectedPole: selectedPole,
                                      ),
                                      const SizedBox(height: 16),
                                      _buildAnnouncementsCard(announcements),
                                    ],
                                  );
                                  final rightCol = _buildRightColumn(
                                    context: context,
                                    complaints: filteredComplaints,
                                    voiceHistory: voiceHistory,
                                  );
                                  if (wide) {
                                    return Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(flex: 4, child: leftCol),
                                        const SizedBox(width: 16),
                                        Expanded(flex: 6, child: rightCol),
                                      ],
                                    );
                                  }
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      leftCol,
                                      const SizedBox(height: 16),
                                      rightCol,
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopNavBar({
    required BuildContext context,
    required String orgName,
    required String helpline,
    required String initials,
    required List<PoleModel> poles,
    required PoleModel? selectedPole,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: const BoxDecoration(
        color: _surface,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _teal,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.record_voice_over_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
              Text(
                orgName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _textPrimary,
                ),
              ),
              const Text('>', style: TextStyle(color: _textMuted)),
              const Text(
                'Citizen Portal',
                style: TextStyle(fontSize: 13.5, color: _textMuted),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _tealSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.circle, size: 7, color: _teal),
                    const SizedBox(width: 6),
                    Text(
                      'Helpline: $helpline',
                      style: const TextStyle(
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
                    hintText: 'Search pole, ward, or ticket #...',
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
              ElevatedButton.icon(
                onPressed: poles.isEmpty
                    ? null
                    : () => _openReportDialog(context, poles, selectedPole),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text(
                  'Report Civic Issue',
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
              PopupMenuButton<String>(
                onSelected: (val) {
                  if (val == 'refresh') {
                    context.read<CitizenBloc>().add(LoadCitizenDashboard());
                  } else if (val == 'logout') {
                    context.read<AuthBloc>().add(LogoutRequested());
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'refresh',
                    child: Text('Refresh Dashboard'),
                  ),
                  PopupMenuItem(
                    value: 'logout',
                    child: Text('Sign Out'),
                  ),
                ],
                child: CircleAvatar(
                  radius: 17,
                  backgroundColor: _indigoSoft,
                  child: Text(
                    initials,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _indigo,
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
    required List<ComplaintModel> complaints,
    required List<PoleModel> poles,
    required int announcementsCount,
  }) {
    final activeCount =
        complaints.where((c) => c.status != 'resolved' && c.status != 'rejected').length;
    final inProgressCount = complaints
        .where((c) => c.status == 'assigned' || c.status == 'in_progress')
        .length;
    final resolvedCount =
        complaints.where((c) => c.status == 'resolved').length;
    final faultyPoles = poles.where(_isPoleFaulty).length;
    final operationalPoles = poles.length - faultyPoles;

    final cards = [
      _kpiCard(
        label: 'MY ACTIVE REPORTS',
        value: '$activeCount',
        icon: Icons.assignment_outlined,
        iconColor: _indigo,
        trailing: _pill('$inProgressCount in progress', _indigoSoft, _indigo),
      ),
      _kpiCard(
        label: 'RESOLVED ISSUES',
        value: '$resolvedCount',
        icon: Icons.check_circle_outline_rounded,
        iconColor: _teal,
        trailing: _pill('Verified SLA', _tealSoft, _teal),
      ),
      _kpiCard(
        label: 'WARD INFRASTRUCTURE',
        value: '${poles.length}',
        icon: Icons.hub_outlined,
        iconColor: _teal,
        trailing: Text(
          '$operationalPoles operational • $faultyPoles faulty',
          style: TextStyle(
            fontSize: 12,
            color: faultyPoles > 0 ? _red : _textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      _kpiCard(
        label: 'MUNICIPAL NOTICES',
        value: '$announcementsCount',
        icon: Icons.campaign_outlined,
        iconColor: _textSecondary,
        trailing: const Text(
          'Water & Streetlight updates',
          style: TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
    ];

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
    required IconData icon,
    required Color iconColor,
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _textMuted,
                    letterSpacing: 0.4,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(icon, size: 17, color: iconColor),
            ],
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
                  height: 1.0,
                ),
              ),
              Flexible(child: trailing),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWardAssetMapCard({
    required BuildContext context,
    required String orgName,
    required List<PoleModel> poles,
    required PoleModel? selectedPole,
  }) {
    final visiblePoles = poles.take(6).toList();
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
                '${orgName.split(' ').first} Ward Asset Map',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              const Text(
                'Live GIS',
                style: TextStyle(fontSize: 12, color: _textMuted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _mapChip('All', 'All'),
              _mapChip('street_light', 'Street Lights'),
              _mapChip('water', 'Water'),
              _mapChip('garbage', 'Garbage'),
              _mapChip('drainage', 'Drainage'),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 280,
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
                    child: CustomPaint(painter: _WardGridPainter()),
                  ),
                  for (int i = 0; i < visiblePoles.length; i++)
                    _buildPolePin(visiblePoles[i], i, selectedPole?.id),
                  if (selectedPole != null)
                    Positioned(
                      left: 12,
                      bottom: 12,
                      right: 12,
                      child: Container(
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
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Pole ${selectedPole.poleNumber ?? '#${selectedPole.id}'}',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: _textPrimary,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _pill(
                                        'Selected Pole',
                                        _tealSoft,
                                        _teal,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Keypad ${selectedPole.keypadId ?? 'N/A'} • ${_isPoleFaulty(selectedPole) ? 'FAULTY' : 'ACTIVE'}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: _textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${(selectedPole.latitude ?? 11.0086).toStringAsFixed(4)}° N, ${(selectedPole.longitude ?? 76.9510).toStringAsFixed(4)}° E',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: _textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: () => _openReportDialog(
                                context,
                                poles,
                                selectedPole,
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _teal,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: const Text(
                                'Report Issue\nHere',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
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
          ),
        ],
      ),
    );
  }

  Widget _buildPolePin(PoleModel pole, int index, int? selectedId) {
    const offsets = [
      Offset(0.20, 0.24),
      Offset(0.56, 0.44),
      Offset(0.76, 0.20),
      Offset(0.38, 0.16),
      Offset(0.78, 0.56),
      Offset(0.24, 0.54),
    ];
    final pos = offsets[index % offsets.length];
    final isFaulty = _isPoleFaulty(pole);
    final isSelected = pole.id == selectedId;
    final color = isFaulty ? _red : _teal;

    return Align(
      alignment: Alignment(pos.dx * 2 - 1, pos.dy * 2 - 1),
      child: GestureDetector(
        onTap: () => setState(() => _selectedPoleId = pole.id),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(6),
                border: isSelected
                    ? Border.all(color: Colors.white, width: 2)
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.28),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                pole.poleNumber ?? '#${pole.id}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Container(
              width: isSelected ? 12 : 9,
              height: isSelected ? 12 : 9,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mapChip(String key, String label) {
    final active = _mapCategoryFilter == key;
    return InkWell(
      onTap: () => setState(() => _mapCategoryFilter = key),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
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

  Widget _buildAnnouncementsCard(List<Map<String, dynamic>> announcements) {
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
              const Text(
                'Municipal Announcements',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _surfaceMuted,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${announcements.length} Official',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (announcements.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _canvas,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: const Text(
                'No active municipal announcements for your ward right now.',
                style: TextStyle(fontSize: 12.5, color: _textMuted),
              ),
            )
          else
            ...announcements.map((a) {
              final title = a['title']?.toString() ?? 'Notice';
              final body = a['body']?.toString() ??
                  a['message']?.toString() ??
                  '';
              final cat = a['category']?.toString() ?? 'general';
              final isWater = cat.toLowerCase().contains('water');
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _canvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: isWater ? _indigoSoft : _tealSoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          isWater
                              ? Icons.water_drop_outlined
                              : Icons.lightbulb_outline_rounded,
                          size: 16,
                          color: isWater ? _indigo : _teal,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _textPrimary,
                                  ),
                                ),
                                _pill(
                                  cat,
                                  isWater ? _indigoSoft : _tealSoft,
                                  isWater ? _indigo : _teal,
                                ),
                              ],
                            ),
                            if (body.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                body,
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
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildRightColumn({
    required BuildContext context,
    required List<ComplaintModel> complaints,
    required Map<String, dynamic> voiceHistory,
  }) {
    final voiceCalls = complaints
        .where((c) => c.voiceCall != null || c.voiceCallId != null)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Segmented Tabs
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              _tabButton(0, 'My Complaints (${complaints.length})'),
              _tabButton(1, 'AI Voice Agent Calls (${voiceCalls.length})'),
              _tabButton(2, 'Submit Feedback'),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_activeTab == 0) ...[
          if (complaints.isEmpty)
            _emptyComplaintsCard()
          else
            ...complaints.map((c) => _buildComplaintCard(c)),
          const SizedBox(height: 4),
          _buildFeedbackCard(context),
        ] else if (_activeTab == 1) ...[
          if (voiceCalls.isEmpty)
            _emptyComplaintsCard(
                message: 'No AI Voice Agent calls linked to your complaints yet.')
          else
            ...voiceCalls.map((c) => _buildComplaintCard(c)),
        ] else ...[
          _buildFeedbackCard(context),
        ],
      ],
    );
  }

  Widget _tabButton(int index, String label) {
    final active = _activeTab == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _activeTab = index),
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: active ? _teal : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: active ? Colors.white : _textSecondary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  Widget _buildComplaintCard(ComplaintModel c) {
    final ticket = _ticketCode(c);
    final ward = _extractWardLabel(c);
    final phone = _extractCallerPhone(c);
    final hasVoice = c.voiceCall != null || c.voiceCallId != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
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
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      ticket,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    _urgencyPill(c.urgencyLevel),
                    _statusPillWithDot(c.status),
                  ],
                ),
                Text(
                  c.pole != null ? '$ward • Pole ${c.pole!.poleNumber}' : ward,
                  style: const TextStyle(fontSize: 12, color: _textMuted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              (c.description != null && c.description!.trim().isNotEmpty)
                  ? c.description!
                  : '${c.complaintType ?? 'Civic'} issue reported',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  hasVoice
                      ? Icons.record_voice_over_outlined
                      : Icons.smartphone_rounded,
                  size: 14,
                  color: _teal,
                ),
                const SizedBox(width: 6),
                Text(
                  hasVoice
                      ? 'Source: AI Voice Agent${phone.isNotEmpty ? ' ($phone)' : ''}'
                      : 'Source: Citizen Portal',
                  style:
                      const TextStyle(fontSize: 12, color: _textSecondary),
                ),
              ],
            ),
            if (hasVoice) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _canvas,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (c.voiceCall?.transcript != null &&
                        c.voiceCall!.transcript!.trim().isNotEmpty)
                      Text(
                        '"${c.voiceCall!.transcript!}"',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _textPrimary,
                          height: 1.4,
                        ),
                      ),
                    if (c.voiceCall?.transcriptEnglish != null &&
                        c.voiceCall!.transcriptEnglish!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '"${c.voiceCall!.transcriptEnglish!}"',
                        style: const TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: _textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    VoiceAudioPlayer(
                      audioUrl: c.voiceCall?.audioUrl ?? c.audioUrl ?? '',
                      voiceCallId: c.voiceCallId ?? c.voiceCall?.id,
                      title: 'Call Recording #$ticket',
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFeedbackCard(BuildContext context) {
    const categories = ['Street Lights', 'Water', 'Sanitation', 'AI Voice Agent'];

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Submit Citizen Feedback',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Rate municipal resolution quality or AI Voice Agent experience',
                      style: TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(5, (i) {
                  final star = i + 1;
                  return InkWell(
                    onTap: () => setState(() => _feedbackRating = star),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Icon(
                        star <= _feedbackRating
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: star <= _feedbackRating ? _teal : _textMuted,
                        size: 22,
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: categories.map((cat) {
              final active = _feedbackCategory == cat;
              return InkWell(
                onTap: () => setState(() => _feedbackCategory = cat),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: active ? _teal : _surfaceMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    cat,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : _textSecondary,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _feedbackController,
            maxLines: 3,
            style: const TextStyle(fontSize: 13, color: _textPrimary),
            decoration: InputDecoration(
              hintText: 'Share your feedback on civic services...',
              hintStyle: const TextStyle(fontSize: 12.5, color: _textMuted),
              filled: true,
              fillColor: _canvas,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _teal),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton(
              onPressed: () {
                context.read<CitizenBloc>().add(
                      SubmitCitizenFeedback(
                        rating: _feedbackRating,
                        entityType: _feedbackCategory,
                        comment: _feedbackController.text,
                      ),
                    );
                _feedbackController.clear();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              child: const Text(
                'Submit Feedback',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyComplaintsCard({String? message}) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Center(
        child: Text(
          message ?? 'No civic complaints found for your account.',
          style: const TextStyle(fontSize: 13, color: _textMuted),
        ),
      ),
    );
  }

  void _openReportDialog(
    BuildContext context,
    List<PoleModel> poles,
    PoleModel? initialPole,
  ) {
    PoleModel chosenPole = initialPole ?? poles.first;
    String complaintType = 'street_light';
    String urgency = 'medium';
    final descCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Report Civic Issue'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: chosenPole.id,
                  decoration: const InputDecoration(labelText: 'Ward Asset / Pole'),
                  items: poles
                      .map((p) => DropdownMenuItem(
                            value: p.id,
                            child: Text('Pole ${p.poleNumber ?? '#${p.id}'}'),
                          ))
                      .toList(),
                  onChanged: (id) {
                    if (id == null) return;
                    setDialogState(() {
                      chosenPole = poles.firstWhere((p) => p.id == id);
                    });
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: complaintType,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(
                        value: 'street_light', child: Text('Street Light')),
                    DropdownMenuItem(value: 'water', child: Text('Water Supply')),
                    DropdownMenuItem(value: 'garbage', child: Text('Garbage')),
                    DropdownMenuItem(value: 'drainage', child: Text('Drainage')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => complaintType = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: urgency,
                  decoration: const InputDecoration(labelText: 'Urgency'),
                  items: const [
                    DropdownMenuItem(value: 'low', child: Text('Low')),
                    DropdownMenuItem(value: 'medium', child: Text('Medium')),
                    DropdownMenuItem(value: 'high', child: Text('High')),
                    DropdownMenuItem(value: 'critical', child: Text('Critical')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => urgency = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'Describe the issue and nearby landmark...',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (descCtrl.text.trim().isEmpty) return;
                context.read<CitizenBloc>().add(
                      SubmitComplaint(
                        poleId: chosenPole.id,
                        complaintType: complaintType,
                        description: descCtrl.text.trim(),
                        urgencyLevel: urgency,
                      ),
                    );
                Navigator.of(dialogCtx).pop();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
              ),
              child: const Text('Submit Complaint'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _urgencyPill(String? urgency) {
    final u = (urgency ?? 'medium').toLowerCase();
    final label =
        u.isEmpty ? 'Medium' : '${u[0].toUpperCase()}${u.substring(1)}';
    if (u == 'critical' || u == 'high') return _pill(label, _redSoft, _red);
    if (u == 'low') return _pill(label, _surfaceMuted, _textSecondary);
    return _pill(label, _indigoSoft, _indigo);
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
}

class _WardGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0).withValues(alpha: 0.75)
      ..strokeWidth = 1.0;

    const step = 32.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final roadPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..strokeWidth = 6.0;
    canvas.drawLine(
      Offset(0, size.height * 0.36),
      Offset(size.width, size.height * 0.36),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.52, 0),
      Offset(size.width * 0.52, size.height),
      roadPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
