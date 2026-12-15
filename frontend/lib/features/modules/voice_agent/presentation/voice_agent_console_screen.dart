import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:makkal_kural/config/api_config.dart';
import 'package:makkal_kural/config/app_theme.dart';
import 'package:makkal_kural/core/api/api_client.dart';
import 'package:makkal_kural/features/modules/voice_agent/data/voice_agent_repository.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/widgets/exotel_bot_routing_panel.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/widgets/voice_agent_audio_player.dart';

/// Unified AI Voice Agent console matching the Makkal Kural design system:
/// 1. 5 KPI cards (Total Calls, Complaints Raised, Containment, Transcribed, Avg Confidence)
/// 2. Voice Calls summary card for the active/selected call
/// 3. Split-pane Interactions table + Audio & Chat Transcript / Details inspector
/// 4. Exotel Webhooks & Analytics card + Raw Payload Preview
class VoiceAgentConsoleScreen extends StatefulWidget {
  final int initialIndex;

  const VoiceAgentConsoleScreen({super.key, this.initialIndex = 0});

  @override
  State<VoiceAgentConsoleScreen> createState() =>
      _VoiceAgentConsoleScreenState();
}

class _VoiceAgentConsoleScreenState extends State<VoiceAgentConsoleScreen> {
  final _voiceRepo = VoiceAgentRepository();
  final _searchCtrl = TextEditingController();

  bool _loading = true;
  String? _error;

  VoiceAgentSummary _summary = VoiceAgentSummary.empty;
  List<VoiceCallRecord> _voiceCalls = const [];
  Map<String, dynamic> _botSummary = const {};
  Map<String, dynamic> _botAnalytics = const {};
  List<Map<String, dynamic>> _interactions = const [];

  Map<String, dynamic>? _selected;
  String _agentFilter = 'all';
  String _outcomeFilter = 'all';
  String _dateFilter = '7d';
  int _rowsPerPage = 20;
  int _pageIndex = 0;
  int _detailTabIndex = 0; // 0 = Transcript, 1 = Details
  bool _showRouting = false;

  static const _indigo = Color(0xFF4F46E5);
  static const _indigoSoft = Color(0xFFEEF2FF);
  static const _emerald = Color(0xFF059669);
  static const _emeraldSoft = Color(0xFFECFDF5);
  static const _coral = Color(0xFFFB7185);
  static const _red = Color(0xFFDC2626);
  static const _redSoft = Color(0xFFFEF2F2);
  static const _border = Color(0xFFE2E8F0);
  static const _surface = Color(0xFFF8FAFC);

  @override
  void initState() {
    super.initState();
    _showRouting = widget.initialIndex == 2;
    _load();
  }

  @override
  void didUpdateWidget(covariant VoiceAgentConsoleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialIndex != oldWidget.initialIndex) {
      setState(() => _showRouting = widget.initialIndex == 2);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final params = <String, String>{'take': '100'};
      if (_outcomeFilter != 'all') params['status'] = _outcomeFilter;
      final q = _searchCtrl.text.trim();
      if (q.isNotEmpty) params['search'] = q;
      final botUri = Uri(path: '/api/bot/interactions', queryParameters: params);

      final results = await Future.wait([
        _voiceRepo.summary().catchError((_) => VoiceAgentSummary.empty),
        _voiceRepo.voiceCalls().catchError((_) => <VoiceCallRecord>[]),
        ApiClient.instance.get(botUri.toString(), forceRefresh: true),
      ]);

      final botMap = Map<String, dynamic>.from(results[2] as Map);
      final rawItems = (botMap['items'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      if (!mounted) return;
      setState(() {
        _summary = results[0] as VoiceAgentSummary;
        _voiceCalls = results[1] as List<VoiceCallRecord>;
        _botSummary = Map<String, dynamic>.from(botMap['summary'] as Map? ?? {});
        _botAnalytics =
            Map<String, dynamic>.from(botMap['analytics'] as Map? ?? {});
        _interactions = rawItems;
        _pageIndex = 0;
        if (_selected != null) {
          final match = rawItems.where((r) => r['id'] == _selected!['id']);
          _selected = match.isNotEmpty
              ? match.first
              : (rawItems.isNotEmpty ? rawItems.first : null);
        } else {
          _selected = rawItems.isNotEmpty ? rawItems.first : null;
        }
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

  List<String> get _agentNames {
    final s = <String>{};
    for (final it in _interactions) {
      final n = it['bot_name']?.toString().trim();
      if (n != null && n.isNotEmpty) s.add(n);
    }
    return s.toList()..sort();
  }

  List<Map<String, dynamic>> get _filtered {
    final now = DateTime.now();
    return _interactions.where((it) {
      if (_agentFilter != 'all' &&
          (it['bot_name']?.toString().trim() ?? '') != _agentFilter) {
        return false;
      }
      if (_dateFilter != 'all') {
        final dt = DateTime.tryParse(it['started_at']?.toString() ?? '');
        if (dt != null) {
          final diff = now.difference(dt.toLocal());
          if (_dateFilter == '24h' && diff.inHours > 24) return false;
          if (_dateFilter == '7d' && diff.inDays > 7) return false;
          if (_dateFilter == '30d' && diff.inDays > 30) return false;
        }
      }
      return true;
    }).toList();
  }

  VoiceCallRecord? get _activeVoiceCall {
    if (_voiceCalls.isEmpty) return null;
    final selSid = _selected?['call_sid']?.toString();
    if (selSid != null && selSid.isNotEmpty) {
      final match = _voiceCalls.where((v) => v.callSid == selSid);
      if (match.isNotEmpty) return match.first;
    }
    return _voiceCalls.first;
  }

  void _clearFilters() {
    _searchCtrl.clear();
    setState(() {
      _agentFilter = 'all';
      _outcomeFilter = 'all';
      _dateFilter = 'all';
      _pageIndex = 0;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 980;
    final filtered = _filtered;

    return Container(
      color: AppTheme.bgDark,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _pageHeader(),
            const SizedBox(height: 12),
            _modeTabStrip(),
            const SizedBox(height: 18),
            if (_showRouting)
              const ExotelBotRoutingPanel()
            else ...[
              _kpiRow(),
              const SizedBox(height: 16),
              _voiceCallsCard(),
              const SizedBox(height: 16),
              if (isWide)
                SizedBox(
                  height: 540,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 11, child: _interactionsTableCard(filtered)),
                      if (_selected != null) ...[
                        const SizedBox(width: 16),
                        Expanded(flex: 9, child: _inspectorCard(_selected!)),
                      ],
                    ],
                  ),
                )
              else ...[
                SizedBox(height: 420, child: _interactionsTableCard(filtered)),
                if (_selected != null) ...[
                  const SizedBox(height: 16),
                  SizedBox(height: 500, child: _inspectorCard(_selected!)),
                ],
              ],
              const SizedBox(height: 16),
              _webhooksAnalyticsCard(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pageHeader() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'AI Voice Agent',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Recorded citizen calls, Exotel voicebot interactions, and real-time transcripts',
                style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Refresh console',
        ),
      ],
    );
  }

  Widget _modeTabStrip() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _modeTabButton(
          label: 'Calls & Bot Transcripts',
          icon: Icons.record_voice_over_rounded,
          active: !_showRouting,
          onTap: () => setState(() => _showRouting = false),
        ),
        _modeTabButton(
          label: 'Exotel Bot & Applet Routing',
          icon: Icons.hub_outlined,
          active: _showRouting,
          onTap: () => setState(() => _showRouting = true),
        ),
      ],
    );
  }

  Widget _modeTabButton({
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? _indigo : Colors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: active ? _indigo : _border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: active ? Colors.white : _indigo),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiRow() {
    final avgConfStr = _summary.avgConfidence != null
        ? _summary.avgConfidence!.toStringAsFixed(2)
        : '—';
    return LayoutBuilder(
      builder: (context, constraints) {
        final cards = [
          _kpiCard(
            label: 'TOTAL CALLS',
            value: '${_summary.totalCalls}',
            trailing: Text(
              'Last 30 days: ${_summary.callsLast30Days}',
              style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
            ),
          ),
          _kpiCard(
            label: 'COMPLAINTS RAISED',
            value: '${_summary.complaintsRaised}',
            trailing: _pill('Tickets', _indigoSoft, _indigo),
          ),
          _kpiCard(
            label: 'CONTAINMENT',
            value: '${_summary.containmentPct}%',
            valueColor: _emerald,
            trailing: Text(
              'Resolved by AI',
              style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
            ),
          ),
          _kpiCard(
            label: 'TRANSCRIBED',
            value: '${_summary.transcribed}',
            trailing: Text(
              'Failed Processing: ${_summary.failedProcessing}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: _red,
              ),
            ),
          ),
          _kpiCard(
            label: 'AVG CONFIDENCE',
            value: avgConfStr,
            trailing: Text(
              'ASR Score',
              style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
            ),
          ),
        ];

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
    required Widget trailing,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: AppTheme.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: valueColor ?? AppTheme.textPrimary,
                ),
              ),
              Flexible(child: trailing),
            ],
          ),
        ],
      ),
    );
  }

  Widget _voiceCallsCard() {
    final vc = _activeVoiceCall;
    final selMeta = _selected?['metadata'] is Map
        ? _selected!['metadata'] as Map
        : const {};
    final selWm = selMeta['_webhook_meta'] is Map
        ? selMeta['_webhook_meta'] as Map
        : const {};
    final callSid = vc?.callSid ?? _selected?['call_sid']?.toString() ?? '—';
    final branch = selWm['branch_code']?.toString() ?? 'CBE-MC';
    final caller = vc?.callerNumber ??
        _selected?['customer_number']?.toString() ??
        'Unknown';
    final landing =
        vc?.callTo ?? selWm['landing_number']?.toString() ?? '04447614317';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Voice Calls',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  _pill(
                    vc != null
                        ? '● Call #${vc.id} • Exotel SIP'
                        : '● Exotel SIP Active',
                    _emeraldSoft,
                    _emerald,
                  ),
                ],
              ),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  _kvInline('Call SID:', callSid, mono: true),
                  _kvInline('Branch:', branch),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('SIP Trunk ',
                          style: TextStyle(
                              fontSize: 12, color: AppTheme.textMuted)),
                      const Text(
                        'Healthy',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _emerald,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _pill(
                          vc != null ? '#${vc.id}' : '#—',
                          Colors.white,
                          AppTheme.textPrimary,
                          border: _border,
                        ),
                        Text(
                          '$caller  →  $landing',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        _pill(
                          vc?.status ??
                              _selected?['status']?.toString() ??
                              'completed',
                          _emeraldSoft,
                          _emerald,
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 14,
                      children: [
                        _kvInline(
                            'Confidence:',
                            vc?.confidence != null
                                ? vc!.confidence!.toStringAsFixed(1)
                                : '1.0'),
                        _kvInline('Attempt:', '${vc?.attempt ?? 1}'),
                        _kvInline(
                            'Category:',
                            vc?.complaintCategory ??
                                selWm['intent']?.toString() ??
                                'general'),
                        _kvInline('Urgency:', vc?.urgency ?? 'medium'),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: _border),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, c) {
                    final cols = [
                      _contextBlock(
                        'CONTEXT',
                        [
                          if (vc?.wardNumber != null)
                            'Ward ${vc!.wardNumber}${vc.wardName != null ? " • ${vc.wardName}" : ""}',
                          vc?.orgUnitName ??
                              selWm['org_unit_name']?.toString() ??
                              'Coimbatore Municipal Corporation ($branch)',
                        ].join('\n'),
                      ),
                      _contextBlock(
                        vc?.complaintId != null
                            ? 'COMPLAINT #${vc!.complaintId}'
                            : 'COMPLAINT',
                        vc?.complaintDescription ??
                            'No ticket linked to this call yet.',
                        badge: vc?.complaintStatus?.toUpperCase(),
                      ),
                      _contextBlock(
                        'ENGLISH SUMMARY',
                        vc?.transcriptEnglish ??
                            'Real-time Tamil/Tanglish voicebot interaction captured via Exotel.',
                      ),
                    ];
                    if (c.maxWidth >= 700) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: cols[0]),
                          const SizedBox(width: 16),
                          Expanded(child: cols[1]),
                          const SizedBox(width: 16),
                          Expanded(child: cols[2]),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        cols[0],
                        const SizedBox(height: 10),
                        cols[1],
                        const SizedBox(height: 10),
                        cols[2],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _contextBlock(String title, String body, {String? badge}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: AppTheme.textMuted,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              _pill(badge, _indigoSoft, _indigo),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          body,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.4,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _interactionsTableCard(List<Map<String, dynamic>> filtered) {
    final total = filtered.length;
    final start =
        total == 0 ? 0 : (_pageIndex * _rowsPerPage).clamp(0, total - 1);
    final end = total == 0 ? 0 : (start + _rowsPerPage).clamp(0, total);
    final pageRows =
        total == 0 ? <Map<String, dynamic>>[] : filtered.sublist(start, end);

    return Container(
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Text(
                  'Interactions ($total)',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: 260,
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Search by Interaction ID or Customer Number',
                      hintStyle: const TextStyle(fontSize: 12),
                      prefixIcon: const Icon(Icons.search_rounded, size: 17),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 9),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: _border),
                      ),
                    ),
                    onSubmitted: (_) => _load(),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _dropdownPill(
                  value: _agentFilter,
                  items: [
                    const DropdownMenuItem(
                        value: 'all', child: Text('Agent Name')),
                    ..._agentNames.map(
                        (n) => DropdownMenuItem(value: n, child: Text(n))),
                  ],
                  onChanged: (v) => setState(() => _agentFilter = v ?? 'all'),
                ),
                _dropdownPill(
                  value: _outcomeFilter,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('Outcome')),
                    DropdownMenuItem(
                        value: 'completed', child: Text('Completed')),
                    DropdownMenuItem(
                        value: 'session_in_progress',
                        child: Text('In Progress')),
                    DropdownMenuItem(
                        value: 'pre_agent_transfer',
                        child: Text('Transferred')),
                  ],
                  onChanged: (v) {
                    setState(() => _outcomeFilter = v ?? 'all');
                    _load();
                  },
                ),
                _dropdownPill(
                  value: _dateFilter,
                  highlighted: _dateFilter != 'all',
                  items: const [
                    DropdownMenuItem(
                        value: '24h', child: Text('Last 24 hours')),
                    DropdownMenuItem(value: '7d', child: Text('Last 7 days')),
                    DropdownMenuItem(
                        value: '30d', child: Text('Last 30 days')),
                    DropdownMenuItem(value: 'all', child: Text('All time')),
                  ],
                  onChanged: (v) => setState(() => _dateFilter = v ?? '7d'),
                ),
                TextButton(
                  onPressed: _clearFilters,
                  child: const Text(
                    'Clear all',
                    style: TextStyle(
                        color: _red,
                        fontSize: 12,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  'Updated just now',
                  style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  onPressed: _load,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Text('Error: $_error',
                            style: const TextStyle(color: _red)),
                      )
                    : pageRows.isEmpty
                        ? Center(
                            child: Text('No interactions found.',
                                style: TextStyle(color: AppTheme.textMuted)),
                          )
                        : ListView.separated(
                            itemCount: pageRows.length + 1,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1, color: _border),
                            itemBuilder: (context, i) {
                              if (i == 0) return _tableHeader();
                              return _tableRow(pageRows[i - 1]);
                            },
                          ),
          ),
          const Divider(height: 1, color: _border),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('Rows per page:',
                    style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                const SizedBox(width: 6),
                DropdownButton<int>(
                  value: _rowsPerPage,
                  underline: const SizedBox.shrink(),
                  isDense: true,
                  items: const [10, 20, 50]
                      .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _rowsPerPage = v;
                        _pageIndex = 0;
                      });
                    }
                  },
                ),
                const SizedBox(width: 14),
                Text(
                  total == 0 ? '0 of 0' : '${start + 1}–$end of $total',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded, size: 18),
                  onPressed:
                      _pageIndex > 0 ? () => setState(() => _pageIndex--) : null,
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded, size: 18),
                  onPressed: end < total
                      ? () => setState(() => _pageIndex++)
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableHeader() {
    const style = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.3,
    );
    return Container(
      color: _surface,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: const Row(
        children: [
          SizedBox(width: 112, child: Text('CUSTOMER NUMBER', style: style)),
          Expanded(flex: 3, child: Text('AGENT NAME', style: style)),
          SizedBox(width: 58, child: Text('VERSION', style: style)),
          SizedBox(width: 122, child: Text('DATE & TIME', style: style)),
        ],
      ),
    );
  }

  Widget _tableRow(Map<String, dynamic> item) {
    final isSelected = _selected?['id'] == item['id'];
    final customer = item['customer_number']?.toString() ?? '—';
    final botName = item['bot_name']?.toString() ?? 'Coimbatore Helpline Bot';
    final version = item['bot_version']?.toString() ?? 'v2';
    final startedAt =
        DateTime.tryParse(item['started_at']?.toString() ?? '')?.toLocal();
    final dateStr = startedAt != null
        ? DateFormat('dd MMM, hh:mm a').format(startedAt)
        : '—';

    return InkWell(
      onTap: () => setState(() => _selected = item),
      child: Container(
        color: isSelected ? _indigoSoft.withValues(alpha: 0.7) : Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 112,
              child: Text(
                customer,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w500),
              ),
            ),
            Expanded(
              flex: 3,
              child: Row(
                children: [
                  _botBadge(),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      botName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 58,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _pill(version, _surface, AppTheme.textSecondary,
                    border: _border),
              ),
            ),
            SizedBox(
              width: 122,
              child: Text(
                dateStr,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inspectorCard(Map<String, dynamic> item) {
    final interactionId = item['interaction_id']?.toString() ?? '';
    final audioUrl = item['audio_url']?.toString();
    final meta = item['metadata'] is Map
        ? Map<String, dynamic>.from(item['metadata'] as Map)
        : <String, dynamic>{};
    final wm = meta['_webhook_meta'] is Map
        ? Map<String, dynamic>.from(meta['_webhook_meta'] as Map)
        : <String, dynamic>{};
    final turns = _parseTurns(item);
    final playbackUrl = (audioUrl != null && audioUrl.isNotEmpty)
        ? (audioUrl.contains('exotel.com') && interactionId.isNotEmpty
            ? '${ApiConfig.baseUrl}/api/voice-agent-operations/exotel-audio/${Uri.encodeComponent(interactionId)}'
            : audioUrl)
        : null;

    return Container(
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Interaction $interactionId',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  tooltip: 'Copy Interaction ID',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: interactionId));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Interaction ID copied')),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 19),
                  tooltip: 'Close',
                  onPressed: () => setState(() => _selected = null),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (playbackUrl != null)
                  VoiceAudioPlayer(audioUrl: playbackUrl)
                else
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.volume_off_rounded,
                            size: 18, color: AppTheme.textMuted),
                        const SizedBox(width: 8),
                        Text('No audio recording attached yet',
                            style: TextStyle(
                                fontSize: 12, color: AppTheme.textMuted)),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _legendDot(_indigo, 'Agent'),
                    const SizedBox(width: 14),
                    _legendDot(AppTheme.textMuted, 'Customer'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  _segTab('Transcript', 0),
                  _segTab('Details', 1),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Divider(height: 1, color: _border),
          Expanded(
            child: _detailTabIndex == 0
                ? _transcriptView(turns, item['transcript_text']?.toString() ?? '')
                : _detailsView(item, meta, wm),
          ),
        ],
      ),
    );
  }

  Widget _segTab(String label, int idx) {
    final active = _detailTabIndex == idx;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: () => setState(() => _detailTabIndex = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            boxShadow: active ? AppTheme.softShadow : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AppTheme.textPrimary : AppTheme.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _transcriptView(List<_ChatTurn> turns, String fallback) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 12, 4),
          child: Row(
            children: [
              Text(
                'CONVERSATION TIMELINE',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: AppTheme.textMuted,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  final text = turns.isNotEmpty
                      ? turns
                          .map((t) =>
                              '${t.isAgent ? "Assistant" : "User"}: ${t.text}')
                          .join('\n')
                      : fallback;
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Transcript copied')),
                  );
                },
                icon: const Icon(Icons.copy_all_rounded, size: 15),
                label: const Text('Copy all', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
        ),
        Expanded(
          child: turns.isEmpty
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: SelectableText(
                    fallback.isEmpty ? 'No transcript available.' : fallback,
                    style: const TextStyle(fontSize: 12.5, height: 1.5),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                  itemCount: turns.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _chatBubble(turns[i]),
                ),
        ),
      ],
    );
  }

  Widget _chatBubble(_ChatTurn turn) {
    final bg = turn.isAgent ? const Color(0xFFE8ECF8) : const Color(0xFFF3F4F6);
    final label =
        '${turn.isAgent ? "Assistant" : "User"}${turn.timeLabel != null ? " • ${turn.timeLabel}" : ""}';

    final content = Flexible(
      child: Column(
        crossAxisAlignment:
            turn.isAgent ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SelectableText(
              turn.text,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(label,
              style: TextStyle(fontSize: 10.5, color: AppTheme.textMuted)),
        ],
      ),
    );

    if (turn.isAgent) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(width: 24),
          content,
          const SizedBox(width: 8),
          _botBadge(),
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CircleAvatar(
          radius: 12,
          backgroundColor: _indigo,
          child: Text('U',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 8),
        content,
        const SizedBox(width: 24),
      ],
    );
  }

  Widget _detailsView(
    Map<String, dynamic> item,
    Map<String, dynamic> meta,
    Map<String, dynamic> wm,
  ) {
    final rows = <MapEntry<String, String>>[
      MapEntry('Interaction ID', '${item['interaction_id'] ?? '—'}'),
      MapEntry('Call SID', '${item['call_sid'] ?? '—'}'),
      MapEntry('Customer Number', '${item['customer_number'] ?? '—'}'),
      MapEntry('Landing Number', '${wm['landing_number'] ?? '—'}'),
      MapEntry('Municipality', '${wm['org_unit_name'] ?? '—'}'),
      MapEntry('Intent', '${wm['intent'] ?? meta['service_type'] ?? '—'}'),
      MapEntry('Query Status', '${wm['query_status'] ?? '—'}'),
      if (wm['unresolved_category'] != null)
        MapEntry('Unresolved Reason', '${wm['unresolved_category']}'),
      if (meta['ward_number'] != null)
        MapEntry('Ward', '${meta['ward_number']}'),
      if (meta['complaint_id'] != null)
        MapEntry('Complaint ID', '${meta['complaint_id']}'),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Wrap(
        spacing: 14,
        runSpacing: 10,
        children: rows
            .map(
              (e) => SizedBox(
                width: 170,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.key,
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textMuted)),
                    const SizedBox(height: 2),
                    SelectableText(e.value,
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _webhooksAnalyticsCard() {
    final total = _botSummary['total'] ?? _interactions.length;
    final completed = _botSummary['completed'] ?? 0;
    final inProg = _botSummary['in_progress'] ?? 0;
    final transferred = _botSummary['transferred'] ?? 0;
    final withRec = _botSummary['with_recording'] ?? 0;

    final resolved = (_botAnalytics['resolved_count'] as num?)?.toInt() ?? 0;
    final unresolved =
        (_botAnalytics['unresolved_count'] as num?)?.toInt() ?? 0;
    final breakdown = _botAnalytics['unresolved_breakdown'] is Map
        ? Map<String, dynamic>.from(
            _botAnalytics['unresolved_breakdown'] as Map)
        : <String, dynamic>{};
    final topIntents = (_botAnalytics['top_intents'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final sel = _selected;
    final meta = sel?['metadata'] is Map
        ? Map<String, dynamic>.from(sel!['metadata'] as Map)
        : <String, dynamic>{};
    final events = (meta['_events'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final prettyJson = const JsonEncoder.withIndent('  ').convert(meta);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Exotel Webhooks & Analytics',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  _pill('Total: $total', _surface, AppTheme.textSecondary,
                      border: _border),
                  _pill('Completed: $completed', _emeraldSoft, _emerald),
                  _pill('In Progress: $inProg', _indigoSoft, _indigo),
                  _pill('Transferred: $transferred', _surface,
                      AppTheme.textSecondary,
                      border: _border),
                  _pill('With Recording: $withRec', _surface,
                      AppTheme.textSecondary,
                      border: _border),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _pill('Resolved: $resolved', _emeraldSoft, _emerald),
                  _pill(
                    breakdown.isNotEmpty
                        ? 'Unresolved: $unresolved (${breakdown.entries.map((e) => "${e.key}: ${e.value}").join(", ")})'
                        : 'Unresolved: $unresolved',
                    _redSoft,
                    _red,
                  ),
                  ...topIntents.map((t) => _pill(
                      '${t['intent']} (${t['count']})',
                      _indigoSoft,
                      _indigo)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final eventTable = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: _surface,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: const Row(
                      children: [
                        SizedBox(
                            width: 110,
                            child: Text('EVENT',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700))),
                        SizedBox(
                            width: 110,
                            child: Text('TYPE / TRIGGER',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700))),
                        SizedBox(
                            width: 85,
                            child: Text('STATUS',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700))),
                        Expanded(
                            child: Text('INTERACTION ID',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700))),
                      ],
                    ),
                  ),
                  if (events.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text('No lifecycle events for this session.',
                          style: TextStyle(
                              fontSize: 12, color: AppTheme.textMuted)),
                    )
                  else
                    ...events.map(
                      (ev) => Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 9),
                        decoration: const BoxDecoration(
                          border:
                              Border(bottom: BorderSide(color: _border)),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 110,
                              child: Text(
                                '${ev['session_state'] ?? 'event'}',
                                style: const TextStyle(
                                    fontSize: 12, fontFamily: 'monospace'),
                              ),
                            ),
                            SizedBox(
                              width: 110,
                              child: Text(
                                '${ev['trigger_reason'] ?? '—'}',
                                style: TextStyle(
                                    fontSize: 12, color: AppTheme.textMuted),
                              ),
                            ),
                            SizedBox(
                              width: 85,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: _pill('HTTP 200', _emeraldSoft, _emerald),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                '${sel?['interaction_id'] ?? '—'}',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 11.5,
                                    fontFamily: 'monospace',
                                    color: AppTheme.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );

              final jsonBox = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'RAW PAYLOAD PREVIEW (METADATA)',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      const Spacer(),
                      _pill('POST /api/bot/webhook', _indigoSoft, _indigo),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 180,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _border),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        prettyJson,
                        style: const TextStyle(
                            fontFamily: 'monospace', fontSize: 11.5),
                      ),
                    ),
                  ),
                ],
              );

              if (c.maxWidth >= 860) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 11, child: eventTable),
                    const SizedBox(width: 16),
                    Expanded(flex: 9, child: jsonBox),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  eventTable,
                  const SizedBox(height: 14),
                  jsonBox,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardDeco() => BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
        boxShadow: AppTheme.softShadow,
      );

  Widget _pill(String text, Color bg, Color fg, {Color? border}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: border != null ? Border.all(color: border) : null,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }

  Widget _kvInline(String k, String v, {bool mono = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$k ', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
        Text(
          v,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            fontFamily: mono ? 'monospace' : null,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _dropdownPill({
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
    bool highlighted = false,
  }) {
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: highlighted ? _indigoSoft : _surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
            color: highlighted ? _indigo.withValues(alpha: 0.35) : _border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: highlighted ? _indigo : AppTheme.textPrimary,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _botBadge() => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: _coral.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Icon(Icons.smart_toy_outlined, size: 13, color: _coral),
      );

  Widget _legendDot(Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
        ],
      );

  List<_ChatTurn> _parseTurns(Map<String, dynamic> item) {
    final sessionStart =
        DateTime.tryParse(item['started_at']?.toString() ?? '');
    final json = item['transcript_json'];
    final meta = item['metadata'] is Map ? item['metadata'] as Map : null;

    List<dynamic>? extractEventData(dynamic container) {
      if (container is Map && container['events'] is List) {
        final out = <dynamic>[];
        for (final ev in container['events'] as List) {
          if (ev is Map && ev['event_data'] is List) {
            out.addAll(ev['event_data'] as List);
          }
        }
        if (out.isNotEmpty) return out;
      }
      return null;
    }

    final list = json is List
        ? json
        : (extractEventData(meta) ??
            extractEventData(json) ??
            (json is Map && json['messages'] is List
                ? json['messages'] as List
                : (json is Map && json['turns'] is List
                    ? json['turns'] as List
                    : null)));

    if (list != null && list.isNotEmpty) {
      final turns = <_ChatTurn>[];
      for (final raw in list) {
        if (raw is Map) {
          final role = (raw['role'] ?? raw['speaker'] ?? raw['sender'] ?? '')
              .toString()
              .toLowerCase();
          final text = (raw['content'] ??
                  raw['text'] ??
                  raw['message'] ??
                  raw['transcript'] ??
                  raw['utterance'] ??
                  '')
              .toString()
              .trim();
          if (text.isEmpty) continue;
          final isAgent = role.contains('bot') ||
              role.contains('agent') ||
              role.contains('assistant') ||
              raw['is_user'] == false;
          String? ts =
              raw['timestamp']?.toString() ?? raw['offset']?.toString();
          if (ts == null &&
              sessionStart != null &&
              raw['start_speech_timestamp'] != null) {
            final turnDt =
                DateTime.tryParse(raw['start_speech_timestamp'].toString());
            if (turnDt != null) {
              final sec =
                  turnDt.difference(sessionStart).inSeconds.clamp(0, 36000);
              ts = '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';
            }
          }
          turns.add(_ChatTurn(isAgent: isAgent, text: text, timeLabel: ts));
        }
      }
      if (turns.isNotEmpty) return turns;
    }

    final text = item['transcript_text']?.toString() ?? '';
    if (text.trim().isEmpty) return const [];
    final parsed = <_ChatTurn>[];
    for (final line in text.split('\n')) {
      final t = line.trim();
      final idx = t.indexOf(':');
      if (idx > 0 && idx < 24) {
        final spk = t.substring(0, idx).trim().toLowerCase();
        final body = t.substring(idx + 1).trim();
        if (body.isEmpty) continue;
        parsed.add(_ChatTurn(
          isAgent: spk.contains('bot') ||
              spk.contains('agent') ||
              spk.contains('assistant'),
          text: body,
        ));
      }
    }
    return parsed;
  }
}

class _ChatTurn {
  final bool isAgent;
  final String text;
  final String? timeLabel;
  const _ChatTurn({required this.isAgent, required this.text, this.timeLabel});
}
