import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:makkal_kural/core/api/api_client.dart';
import 'package:makkal_kural/features/auth/bloc/auth_bloc.dart';

class AnnouncementsSupportScreen extends StatefulWidget {
  const AnnouncementsSupportScreen({super.key});

  @override
  State<AnnouncementsSupportScreen> createState() =>
      _AnnouncementsSupportScreenState();
}

class _AnnouncementsSupportScreenState
    extends State<AnnouncementsSupportScreen> {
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

  final ApiClient _api = ApiClient.instance;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  final TextEditingController _bodyTaController = TextEditingController();

  bool _loading = true;
  bool _publishing = false;
  String? _error;
  String _searchQuery = '';
  String _selectedCategory = 'water';
  bool _showTamilField = false;
  bool _pinAndVoice = true;
  int _rightTab = 0; // 0: Support Tickets, 1: Citizen Feedback

  int? _activeOrgUnitId;
  String _orgName = 'Coimbatore Municipal Corporation';
  List<Map<String, dynamic>> _announcements = [];
  List<Map<String, dynamic>> _feedback = [];
  List<Map<String, dynamic>> _tickets = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _titleController.dispose();
    _bodyController.dispose();
    _bodyTaController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final user = context.read<AuthBloc>().currentUser;
      final isSuperAdmin = user?.isPlatformAdmin ?? false;
      int? orgUnitId = user?.orgUnitId;
      String orgName = user?.orgUnitName ?? 'Coimbatore Municipal Corporation';

      if (orgUnitId == null && (isSuperAdmin || user?.role == 'tenant_admin')) {
        try {
          final orgsRaw = await _api.get('/api/superadmin/panchayats');
          if (orgsRaw is List && orgsRaw.isNotEmpty) {
            final first = Map<String, dynamic>.from(orgsRaw.first as Map);
            orgUnitId = first['id'] as int?;
            orgName = first['name']?.toString() ?? orgName;
          }
        } catch (_) {}
      }

      List<Map<String, dynamic>> announcements = [];
      List<Map<String, dynamic>> feedback = [];
      List<Map<String, dynamic>> tickets = [];

      final querySuffix = orgUnitId != null ? '?orgUnitId=$orgUnitId' : '';
      if (orgUnitId != null || isSuperAdmin || user?.role == 'tenant_admin') {
        try {
          final aRaw = await _api.get(
            '/api/citizen/announcements$querySuffix',
            forceRefresh: true,
          );
          if (aRaw is List) {
            announcements =
                aRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          }
        } catch (_) {}

        try {
          final fRaw = await _api.get(
            '/api/citizen/feedback$querySuffix',
            forceRefresh: true,
          );
          if (fRaw is List) {
            feedback =
                fRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          }
        } catch (_) {}
      }

      try {
        final endpoint = isSuperAdmin
            ? '/api/superadmin/complaints'
            : '/api/admin/complaints';
        final cRaw = await _api.get(endpoint, forceRefresh: true);
        if (cRaw is List) {
          tickets =
              cRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _activeOrgUnitId = orgUnitId;
        _orgName = orgName;
        _announcements = announcements;
        _feedback = feedback;
        _tickets = tickets;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _publishAnnouncement() async {
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    if (title.isEmpty || body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter both an announcement title and message.'),
          backgroundColor: _red,
        ),
      );
      return;
    }

    setState(() => _publishing = true);
    try {
      await _api.post(
        '/api/citizen/announcements',
        data: {
          if (_activeOrgUnitId != null) 'orgUnitId': _activeOrgUnitId,
          'title': title,
          'body': body,
          if (_bodyTaController.text.trim().isNotEmpty)
            'bodyTa': _bodyTaController.text.trim(),
          'category': _selectedCategory,
          'isPinned': _pinAndVoice,
        },
      );
      _titleController.clear();
      _bodyController.clear();
      _bodyTaController.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Announcement published to Citizen Portal!'),
          backgroundColor: _teal,
        ),
      );
      await _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to publish: $e'),
          backgroundColor: _red,
        ),
      );
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  Future<void> _markTicketResolved(int id) async {
    final isSuperAdmin =
        context.read<AuthBloc>().currentUser?.isPlatformAdmin ?? false;
    final endpoint = isSuperAdmin
        ? '/api/superadmin/complaints/$id/status'
        : '/api/admin/complaints/$id/status';
    try {
      await _api.patch(endpoint, data: {'status': 'resolved'});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ticket #$id marked resolved'),
          backgroundColor: _teal,
        ),
      );
      await _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update status: $e'),
          backgroundColor: _red,
        ),
      );
    }
  }

  List<Map<String, dynamic>> get _filteredAnnouncements {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _announcements;
    return _announcements.where((a) {
      final hay = [
        a['title'] ?? '',
        a['body'] ?? '',
        a['body_ta'] ?? '',
        a['category'] ?? '',
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredTickets {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _tickets;
    return _tickets.where((t) {
      final hay = [
        t['id'] ?? '',
        t['description'] ?? '',
        t['complaint_type'] ?? '',
        t['status'] ?? '',
        t['urgency_level'] ?? '',
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  List<Map<String, dynamic>> get _filteredFeedback {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _feedback;
    return _feedback.where((f) {
      final hay = [
        f['comment'] ?? '',
        f['entity_type'] ?? '',
        f['rating'] ?? '',
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final pinnedCount =
        _announcements.where((a) => a['is_pinned'] == true).length;
    final openTickets = _tickets
        .where((t) =>
            t['status'] != 'resolved' && t['status'] != 'rejected')
        .length;
    final escalatedTickets = _tickets
        .where((t) =>
            (t['urgency_level'] == 'critical' ||
                t['urgency_level'] == 'high' ||
                t['status'] == 'manual_review') &&
            t['status'] != 'resolved')
        .length;

    double avgRating = 0;
    int lowRatings = 0;
    if (_feedback.isNotEmpty) {
      int sum = 0;
      for (final f in _feedback) {
        final r = (f['rating'] as num?)?.toInt() ?? 0;
        sum += r;
        if (r > 0 && r <= 2) lowRatings++;
      }
      avgRating = sum / _feedback.length;
    }
    final positivePct = _feedback.isEmpty
        ? 0
        : (((_feedback.length - lowRatings) / _feedback.length) * 100).round();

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
              announcementsCount: _announcements.length,
              pinnedCount: pinnedCount,
              openTickets: openTickets,
              escalatedTickets: escalatedTickets,
              avgRating: avgRating,
              positivePct: positivePct,
              lowRatings: lowRatings,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _redSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 13, color: _red),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (_loading && _announcements.isEmpty && _tickets.isEmpty)
              const SizedBox(
                height: 240,
                child: Center(
                  child: CircularProgressIndicator(color: _teal),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 960;
                  final leftCol = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildComposerCard(),
                      const SizedBox(height: 16),
                      _buildPublishedNoticesCard(_filteredAnnouncements),
                    ],
                  );
                  final rightCol = _buildSupportAndFeedbackPane(
                    tickets: _filteredTickets,
                    feedback: _filteredFeedback,
                  );
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: leftCol),
                        const SizedBox(width: 16),
                        Expanded(flex: 6, child: rightCol),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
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
    );
  }

  Widget _buildHeader() {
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
              '$_orgName > Citizen Services > Announcements & Support',
              style: const TextStyle(fontSize: 12.5, color: _textMuted),
            ),
            const SizedBox(height: 4),
            const Text(
              'Announcements & Support Hub',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
                letterSpacing: -0.4,
              ),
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
                    'Synced with Citizen Portal & AI Voice Agent',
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
                  hintText: 'Search notices, feedback, or ticket #...',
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
            InkWell(
              onTap: _loadAll,
              borderRadius: BorderRadius.circular(9),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: _border),
                ),
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(10),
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
          ],
        ),
      ],
    );
  }

  Widget _buildKpiRow({
    required int announcementsCount,
    required int pinnedCount,
    required int openTickets,
    required int escalatedTickets,
    required double avgRating,
    required int positivePct,
    required int lowRatings,
  }) {
    final cards = [
      _kpiCard(
        label: 'ACTIVE ANNOUNCEMENTS',
        value: '$announcementsCount',
        icon: Icons.campaign_outlined,
        iconColor: _textSecondary,
        trailing: Text(
          '$pinnedCount Pinned to Citizen Portal',
          style: const TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: 'OPEN SUPPORT TICKETS',
        value: '$openTickets',
        icon: Icons.confirmation_number_outlined,
        iconColor: _red,
        trailing: _pill(
          '$escalatedTickets Escalated • SLA Watch',
          _redSoft,
          _red,
        ),
      ),
      _kpiCard(
        label: 'CITIZEN CSAT RATING',
        value: avgRating == 0 ? '—' : avgRating.toStringAsFixed(1),
        icon: Icons.star_outline_rounded,
        iconColor: _teal,
        trailing: _pill(
          '$positivePct% Positive feedback',
          _mintSoft,
          _teal,
        ),
      ),
      _kpiCard(
        label: 'LOW-RATING ALERTS',
        value: '$lowRatings',
        valueColor: lowRatings > 0 ? _red : _textPrimary,
        icon: Icons.warning_amber_rounded,
        iconColor: _red,
        trailing: const Text(
          'Needs follow-up',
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
    Color? valueColor,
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
                style: TextStyle(
                  fontSize: 28,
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

  Widget _buildComposerCard() {
    const categories = [
      ('general', 'General'),
      ('water', 'Water'),
      ('street_light', 'Street Lights'),
      ('road', 'Road'),
      ('event', 'Event'),
    ];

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
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Municipal Announcements Publisher',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              Text(
                'Bilingual Broadcast',
                style: TextStyle(fontSize: 12, color: _textMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Announcement Title',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _titleController,
            style: const TextStyle(fontSize: 13, color: _textPrimary),
            decoration: _inputDeco('e.g., Ward 14 Water Pipeline Maintenance'),
          ),
          const SizedBox(height: 12),
          const Text(
            'Category',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: categories.map((pair) {
              final active = _selectedCategory == pair.$1;
              return InkWell(
                onTap: () => setState(() => _selectedCategory = pair.$1),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: active ? _teal : _surfaceMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    pair.$2,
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'English Message',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _textSecondary,
                ),
              ),
              TextButton.icon(
                onPressed: () =>
                    setState(() => _showTamilField = !_showTamilField),
                icon: const Icon(Icons.translate_rounded, size: 15),
                label: Text(
                  _showTamilField
                      ? 'Hide Tamil (தமிழ்) message'
                      : '+ Tamil (தமிழ்) message',
                  style: const TextStyle(fontSize: 12),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: _teal,
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _bodyController,
            maxLines: 3,
            style: const TextStyle(fontSize: 13, color: _textPrimary),
            decoration: _inputDeco(
              'Enter clear civic notice for Citizen Portal and AI Voice Agent...',
            ),
          ),
          if (_showTamilField) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _bodyTaController,
              maxLines: 2,
              style: const TextStyle(fontSize: 13, color: _textPrimary),
              decoration: _inputDeco('தமிழ் அறிவிப்பு (Optional)...'),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Switch(
                      value: _pinAndVoice,
                      activeTrackColor: _teal,
                      onChanged: (v) => setState(() => _pinAndVoice = v),
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Pin to top & announce on AI Voice Agent',
                        style: TextStyle(fontSize: 12, color: _textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _publishing ? null : _publishAnnouncement,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                child: _publishing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Publish Announcement',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPublishedNoticesCard(List<Map<String, dynamic>> notices) {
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
              Text(
                'Published Notices (${notices.length})',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              const Text(
                'Showing pinned & active',
                style: TextStyle(fontSize: 12, color: _textMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (notices.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No published notices yet. Use the composer above to broadcast one.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            ...notices.map((a) {
              final title = a['title']?.toString() ?? 'Announcement';
              final body = a['body']?.toString() ?? '';
              final bodyTa = a['body_ta']?.toString() ?? '';
              final cat = a['category']?.toString() ?? 'general';
              final pinned = a['is_pinned'] == true;
              final createdRaw = a['created_at']?.toString();
              final dateStr = createdRaw != null
                  ? DateFormat('dd MMM yyyy').format(
                      DateTime.tryParse(createdRaw)?.toLocal() ?? DateTime.now(),
                    )
                  : 'Active';

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _canvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (pinned) _pill('Pinned', _tealSoft, _teal),
                          _pill(cat, _indigoSoft, _indigo),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                        ),
                      ),
                      if (body.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          body,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (bodyTa.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _surfaceMuted,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            bodyTa,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _textPrimary,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Published: $dateStr',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: _textMuted,
                            ),
                          ),
                          const Text(
                            'Active on Portal',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _teal,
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

  Widget _buildSupportAndFeedbackPane({
    required List<Map<String, dynamic>> tickets,
    required List<Map<String, dynamic>> feedback,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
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
                  const Expanded(
                    child: Text(
                      'Support Tickets & Citizen Feedback',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _surfaceMuted,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _tabPill(0, 'Support Tickets (${tickets.length})'),
                        _tabPill(1, 'Citizen Feedback (${feedback.length})'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_rightTab == 0) ...[
                if (tickets.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        'No support or civic tickets found.',
                        style: TextStyle(fontSize: 13, color: _textMuted),
                      ),
                    ),
                  )
                else
                  ...tickets.take(6).map(_buildTicketCard),
              ] else ...[
                if (feedback.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        'No citizen feedback submitted yet.',
                        style: TextStyle(fontSize: 13, color: _textMuted),
                      ),
                    ),
                  )
                else
                  ...feedback.map(_buildFeedbackItemCard),
              ],
            ],
          ),
        ),
        if (_rightTab == 0 && feedback.isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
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
                    Text(
                      'Recent Citizen Feedback (${feedback.length})',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    const Text(
                      'Live CSAT Stream',
                      style: TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...feedback.take(4).map(_buildFeedbackItemCard),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _tabPill(int index, String label) {
    final active = _rightTab == index;
    return InkWell(
      onTap: () => setState(() => _rightTab = index),
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? _teal : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : _textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildTicketCard(Map<String, dynamic> t) {
    final id = t['id'] as int? ?? 0;
    final status = t['status']?.toString() ?? 'pending';
    final urgency = t['urgency_level']?.toString() ?? 'medium';
    final desc = t['description']?.toString() ?? 'Civic support request';
    final cat = t['complaint_type']?.toString() ?? 'general';
    final isUrgent = urgency == 'critical' || urgency == 'high';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _canvas,
          borderRadius: BorderRadius.circular(11),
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
                      'SUP-$id',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    _pill(
                      isUrgent ? 'Escalated' : urgency,
                      isUrgent ? _redSoft : _indigoSoft,
                      isUrgent ? _red : _indigo,
                    ),
                    _pill(
                      status,
                      status == 'resolved' ? _mintSoft : _tealSoft,
                      _teal,
                    ),
                  ],
                ),
                _pill(cat, _surfaceMuted, _textSecondary),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              desc,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),
            if (status != 'resolved')
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () => _markTicketResolved(id),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _teal,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Mark Resolved',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeedbackItemCard(Map<String, dynamic> f) {
    final rating = (f['rating'] as num?)?.toInt() ?? 5;
    final entityType = f['entity_type']?.toString() ?? 'General';
    final comment = f['comment']?.toString() ?? 'No comment provided.';
    final isLow = rating <= 2;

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
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _pill(
                  '$rating ★',
                  isLow ? _redSoft : _mintSoft,
                  isLow ? _red : _teal,
                ),
                _pill(entityType, _indigoSoft, _indigo),
                if (isLow) _pill('Needs Escalation', _redSoft, _red),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '"$comment"',
              style: const TextStyle(
                fontSize: 12.5,
                color: _textPrimary,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDeco(String hint) {
    return InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12.5, color: _textMuted),
      filled: true,
      fillColor: _canvas,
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
