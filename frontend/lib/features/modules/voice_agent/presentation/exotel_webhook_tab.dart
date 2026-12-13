import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:makkal_kural/config/api_config.dart';
import 'package:makkal_kural/config/app_theme.dart';
import 'package:makkal_kural/core/api/api_client.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/widgets/voice_agent_audio_player.dart';

/// Exotel-style split-pane Interactions & Transcript viewer inside the
/// AI Voice Agent hub (`/api/bot/interactions`).
class ExotelWebhookTab extends StatefulWidget {
  const ExotelWebhookTab({super.key});

  @override
  State<ExotelWebhookTab> createState() => _ExotelWebhookTabState();
}

class _ExotelWebhookTabState extends State<ExotelWebhookTab> {
  final _searchCtrl = TextEditingController();
  final _horizontalScrollCtrl = ScrollController();

  bool _loading = true;
  String? _error;
  String _agentFilter = 'all';
  String _outcomeFilter = 'all';
  String _dateRangeFilter = '7d';
  int _rowsPerPage = 20;
  int _pageIndex = 0;
  int _detailTabIndex = 0; // 0 = Transcript, 1 = Details
  bool _showRawJson = false;

  List<Map<String, dynamic>> _items = const [];
  Map<String, dynamic>? _selected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _horizontalScrollCtrl.dispose();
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

      final uri = Uri(path: '/api/bot/interactions', queryParameters: params);
      final res = await ApiClient.instance.get(
        uri.toString(),
        forceRefresh: true,
      );
      final map = Map<String, dynamic>.from(res as Map);
      final rawItems = (map['items'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      if (!mounted) return;
      setState(() {
        _items = rawItems;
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
    final set = <String>{};
    for (final item in _items) {
      final name = item['bot_name']?.toString().trim();
      if (name != null && name.isNotEmpty) set.add(name);
    }
    return set.toList()..sort();
  }

  List<Map<String, dynamic>> get _filteredItems {
    final now = DateTime.now();
    return _items.where((item) {
      if (_agentFilter != 'all') {
        final name = item['bot_name']?.toString().trim() ?? '';
        if (name != _agentFilter) return false;
      }
      if (_dateRangeFilter != 'all') {
        final startedRaw = item['started_at']?.toString();
        final dt = startedRaw != null ? DateTime.tryParse(startedRaw) : null;
        if (dt != null) {
          final diff = now.difference(dt.toLocal());
          if (_dateRangeFilter == '24h' && diff.inHours > 24) return false;
          if (_dateRangeFilter == '7d' && diff.inDays > 7) return false;
          if (_dateRangeFilter == '30d' && diff.inDays > 30) return false;
        }
      }
      return true;
    }).toList();
  }

  void _clearFilters() {
    _searchCtrl.clear();
    setState(() {
      _agentFilter = 'all';
      _outcomeFilter = 'all';
      _dateRangeFilter = 'all';
      _pageIndex = 0;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 960;
    final filtered = _filteredItems;

    if (!isWide && _selected != null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: _detailPane(_selected!, isMobile: true),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 12,
            child: _tableCard(filtered),
          ),
          if (isWide && _selected != null) ...[
            const SizedBox(width: 14),
            Expanded(
              flex: 8,
              child: _detailPane(_selected!, isMobile: false),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tableCard(List<Map<String, dynamic>> filtered) {
    final total = filtered.length;
    final start = total == 0 ? 0 : (_pageIndex * _rowsPerPage).clamp(0, total - 1);
    final end = total == 0 ? 0 : (start + _rowsPerPage).clamp(0, total);
    final pageRows = total == 0 ? <Map<String, dynamic>>[] : filtered.sublist(start, end);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.stroke),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top header + search
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Interactions ($total)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                SizedBox(
                  width: 340,
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Search by Interaction ID or Customer Number',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: AppTheme.stroke),
                      ),
                    ),
                    onSubmitted: (_) => _load(),
                  ),
                ),
              ],
            ),
          ),

          // Filter bar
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
                    const DropdownMenuItem(value: 'all', child: Text('Agent Name')),
                    ..._agentNames.map(
                      (n) => DropdownMenuItem(value: n, child: Text(n)),
                    ),
                  ],
                  onChanged: (v) => setState(() => _agentFilter = v ?? 'all'),
                ),
                _dropdownPill(
                  value: _outcomeFilter,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('Outcome')),
                    DropdownMenuItem(value: 'completed', child: Text('Completed')),
                    DropdownMenuItem(
                        value: 'session_in_progress', child: Text('In Progress')),
                    DropdownMenuItem(
                        value: 'pre_agent_transfer', child: Text('Transferred')),
                  ],
                  onChanged: (v) {
                    setState(() => _outcomeFilter = v ?? 'all');
                    _load();
                  },
                ),
                _dropdownPill(
                  value: _dateRangeFilter,
                  highlighted: _dateRangeFilter != 'all',
                  items: const [
                    DropdownMenuItem(value: '24h', child: Text('Last 24 hours')),
                    DropdownMenuItem(value: '7d', child: Text('Last 7 days')),
                    DropdownMenuItem(value: '30d', child: Text('Last 30 days')),
                    DropdownMenuItem(value: 'all', child: Text('All time')),
                  ],
                  onChanged: (v) =>
                      setState(() => _dateRangeFilter = v ?? '7d'),
                ),
                TextButton(
                  onPressed: _clearFilters,
                  child: const Text(
                    'Clear all',
                    style: TextStyle(
                      color: AppTheme.error,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Updated just now',
                  style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  tooltip: 'Refresh',
                  onPressed: _load,
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Table body
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Text(
                          'Failed to load interactions: $_error',
                          style: const TextStyle(color: AppTheme.error),
                        ),
                      )
                    : pageRows.isEmpty
                        ? Center(
                            child: Text(
                              'No interactions match your filters.',
                              style: TextStyle(color: AppTheme.textMuted),
                            ),
                          )
                        : Scrollbar(
                            controller: _horizontalScrollCtrl,
                            thumbVisibility: true,
                            child: SingleChildScrollView(
                              controller: _horizontalScrollCtrl,
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: 920,
                                child: ListView.separated(
                                  itemCount: pageRows.length + 1,
                                  separatorBuilder: (_, __) =>
                                      Divider(height: 1, color: AppTheme.stroke),
                                  itemBuilder: (context, index) {
                                    if (index == 0) return _tableHeader();
                                    return _tableRow(pageRows[index - 1]);
                                  },
                                ),
                              ),
                            ),
                          ),
          ),

          const Divider(height: 1),

          // Pagination footer
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  'Rows per page:',
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                ),
                const SizedBox(width: 8),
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
                const SizedBox(width: 16),
                Text(
                  total == 0 ? '0 of 0' : '${start + 1}-$end of $total',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded, size: 20),
                  onPressed: _pageIndex > 0
                      ? () => setState(() => _pageIndex--)
                      : null,
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded, size: 20),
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

  Widget _dropdownPill({
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
    bool highlighted = false,
  }) {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: highlighted
            ? AppTheme.primary.withValues(alpha: 0.08)
            : AppTheme.bgSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: highlighted
              ? AppTheme.primary.withValues(alpha: 0.35)
              : AppTheme.stroke,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: highlighted ? AppTheme.primary : AppTheme.textPrimary,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _tableHeader() {
    const style = TextStyle(fontSize: 12, fontWeight: FontWeight.w700);
    return Container(
      color: AppTheme.bgSurface.withValues(alpha: 0.6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: const Row(
        children: [
          SizedBox(width: 115, child: Text('Customer Number', style: style)),
          SizedBox(width: 175, child: Text('Agent Name', style: style)),
          SizedBox(width: 65, child: Text('Version', style: style)),
          SizedBox(width: 140, child: Text('Date & Time', style: style)),
          SizedBox(width: 70, child: Text('Duration', style: style)),
          SizedBox(width: 135, child: Text('Completion Source', style: style)),
          SizedBox(width: 120, child: Text('Intents', style: style)),
          Expanded(child: Text('Interaction ID', style: style)),
        ],
      ),
    );
  }

  Widget _tableRow(Map<String, dynamic> item) {
    final isSelected = _selected?['id'] == item['id'];
    final customer = item['customer_number']?.toString() ?? '—';
    final botName = item['bot_name']?.toString() ?? 'Coimbatore Helpline Bot';
    final version = item['bot_version']?.toString() ?? 'v1';
    final startedRaw = item['started_at']?.toString();
    final startedAt =
        startedRaw != null ? DateTime.tryParse(startedRaw)?.toLocal() : null;
    final dateStr =
        startedAt != null ? DateFormat('dd MMM yyyy, HH:mm').format(startedAt) : '—';
    final dur = _formatDuration(item);
    final meta = item['metadata'] is Map
        ? Map<String, dynamic>.from(item['metadata'] as Map)
        : <String, dynamic>{};
    final wm = meta['_webhook_meta'] is Map
        ? Map<String, dynamic>.from(meta['_webhook_meta'] as Map)
        : <String, dynamic>{};
    final completionSource = _completionSourceLabel(item['status']?.toString(), meta);
    final intent = (wm['intent'] ?? meta['service_type'] ?? '—').toString();
    final interactionId = item['interaction_id']?.toString() ?? '—';

    return InkWell(
      onTap: () => setState(() {
        _selected = item;
        _showRawJson = false;
      }),
      child: Container(
        color: isSelected
            ? AppTheme.primary.withValues(alpha: 0.08)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            SizedBox(
              width: 115,
              child: Text(
                customer,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            SizedBox(
              width: 175,
              child: Row(
                children: [
                  _botBadge(),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      botName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 65,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.bgSurface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppTheme.stroke),
                  ),
                  child: Text(
                    version,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 140,
              child: Text(
                dateStr,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            SizedBox(
              width: 70,
              child: Text(dur, style: const TextStyle(fontSize: 12.5)),
            ),
            SizedBox(
              width: 135,
              child: Text(
                completionSource,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            SizedBox(
              width: 120,
              child: Text(
                intent.toUpperCase(),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            Expanded(
              child: Text(
                interactionId,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailPane(Map<String, dynamic> item, {required bool isMobile}) {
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
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.stroke),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Inspector header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Interaction $interactionId',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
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

          // Audio player + Agent/Customer legend
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (playbackUrl != null)
                  VoiceAudioPlayer(audioUrl: playbackUrl)
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.bgSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.stroke),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.volume_off_rounded,
                            size: 18, color: AppTheme.textMuted),
                        const SizedBox(width: 8),
                        Text(
                          'No audio recording attached yet',
                          style: TextStyle(
                              fontSize: 12.5, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _legendDot(AppTheme.primary, 'Agent'),
                    const SizedBox(width: 14),
                    _legendDot(AppTheme.textMuted, 'Customer'),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Transcript | Details segmented tabs
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppTheme.bgSurface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  _tabButton('Transcript', 0),
                  _tabButton('Details', 1),
                ],
              ),
            ),
          ),

          const SizedBox(height: 8),
          const Divider(height: 1),

          // Tab content
          Expanded(
            child: _detailTabIndex == 0
                ? _transcriptChatView(turns, item['transcript_text']?.toString() ?? '')
                : _detailsView(item, meta, wm),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index) {
    final active = _detailTabIndex == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _detailTabIndex = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? AppTheme.bgCard : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: active ? AppTheme.softShadow : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AppTheme.primary : AppTheme.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _transcriptChatView(
      List<_ChatTurn> turns, String fallbackTranscript) {
    if (turns.isEmpty && fallbackTranscript.trim().isEmpty) {
      return Center(
        child: Text(
          'No transcript recorded for this interaction.',
          style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 10, 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                icon: const Icon(Icons.copy_all_rounded, size: 17),
                tooltip: 'Copy full transcript',
                onPressed: () {
                  final text = turns.isNotEmpty
                      ? turns
                          .map((t) => '${t.isAgent ? "Agent" : "Customer"}: ${t.text}')
                          .join('\n')
                      : fallbackTranscript;
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Transcript copied')),
                  );
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: turns.isEmpty
              ? SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                  child: SelectableText(
                    fallbackTranscript,
                    style: const TextStyle(fontSize: 13, height: 1.5),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
                  itemCount: turns.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) => _chatBubble(turns[i]),
                ),
        ),
      ],
    );
  }

  Widget _chatBubble(_ChatTurn turn) {
    final bubbleColor = turn.isAgent
        ? const Color(0xFFE8ECF8)
        : const Color(0xFFF3F4F6);
    final header = turn.timeLabel != null
        ? '${turn.isAgent ? "Agent" : "Customer"} ${turn.timeLabel}'
        : (turn.isAgent ? 'Agent' : 'Customer');

    final bubble = Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              header,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: turn.isAgent ? AppTheme.primary : AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 4),
            SelectableText(
              turn.text,
              style: const TextStyle(
                fontSize: 13,
                height: 1.45,
                color: Color(0xFF0F172A),
              ),
            ),
          ],
        ),
      ),
    );

    if (turn.isAgent) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(width: 28),
          bubble,
          const SizedBox(width: 8),
          _botBadge(),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: AppTheme.primary,
          child: const Text(
            'C',
            style: TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 8),
        bubble,
        const SizedBox(width: 28),
      ],
    );
  }

  Widget _detailsView(
    Map<String, dynamic> item,
    Map<String, dynamic> meta,
    Map<String, dynamic> wm,
  ) {
    final events = (meta['_events'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final rows = <MapEntry<String, String>>[
      MapEntry('Interaction ID', '${item['interaction_id'] ?? '—'}'),
      MapEntry('Call SID', '${item['call_sid'] ?? '—'}'),
      MapEntry('Customer Number', '${item['customer_number'] ?? '—'}'),
      MapEntry('Agent Name', '${item['bot_name'] ?? '—'}'),
      MapEntry('Version', '${item['bot_version'] ?? '—'}'),
      MapEntry('Status', '${item['status'] ?? '—'}'),
      if (wm['landing_number'] != null)
        MapEntry('Landing Number', '${wm['landing_number']}'),
      if (wm['org_unit_name'] != null)
        MapEntry('Municipality', '${wm['org_unit_name']}'),
      if (wm['intent'] != null || meta['service_type'] != null)
        MapEntry('Intent', '${wm['intent'] ?? meta['service_type']}'),
      if (wm['query_status'] != null)
        MapEntry('Query Outcome', '${wm['query_status']}'),
      if (wm['unresolved_category'] != null)
        MapEntry('Unresolved Reason', '${wm['unresolved_category']}'),
      if (wm['open_complaint_id'] != null)
        MapEntry('Open Ticket on Start', '${wm['open_complaint_id']}'),
      if (meta['ward_number'] != null)
        MapEntry('Ward', '${meta['ward_number']}'),
      if (meta['complaint_id'] != null)
        MapEntry('Complaint ID', '${meta['complaint_id']}'),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 10,
            children: rows
                .map(
                  (e) => SizedBox(
                    width: 190,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.key,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        SelectableText(
                          e.value,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          if (events.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Webhook Lifecycle Events',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: events.map((ev) {
                final st = ev['session_state']?.toString() ?? 'event';
                final tr = ev['trigger_reason']?.toString();
                return Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    tr != null ? '$st ($tr)' : st,
                    style: const TextStyle(fontSize: 11),
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => setState(() => _showRawJson = !_showRawJson),
                icon: const Icon(Icons.data_object_rounded, size: 16),
                label: Text(_showRawJson ? 'Hide Raw JSON' : 'View Raw JSON'),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  final pretty =
                      const JsonEncoder.withIndent('  ').convert(meta);
                  Clipboard.setData(ClipboardData(text: pretty));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Webhook JSON copied')),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Copy JSON'),
              ),
            ],
          ),
          if (_showRawJson)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                const JsonEncoder.withIndent('  ').convert(meta),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  Widget _botBadge() {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: const Color(0xFFFB7185),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Icon(
        Icons.smart_toy_outlined,
        size: 13,
        color: Colors.white,
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
        ),
      ],
    );
  }

  String _formatDuration(Map<String, dynamic> item) {
    var sec = (item['duration_seconds'] as num?)?.toInt();
    if (sec == null) {
      final s = DateTime.tryParse(item['started_at']?.toString() ?? '');
      final e = DateTime.tryParse(item['ended_at']?.toString() ?? '');
      if (s != null && e != null) {
        sec = e.difference(s).inSeconds;
      }
    }
    if (sec == null || sec < 0) return '—';
    final m = sec ~/ 60;
    final rem = sec % 60;
    return '$m:${rem.toString().padLeft(2, '0')}';
  }

  String _completionSourceLabel(String? status, Map<String, dynamic> meta) {
    if (meta['completion_source'] != null) {
      return meta['completion_source'].toString();
    }
    return switch (status) {
      'completed' || 'session_end' || 'session_ended' => 'Completed by User',
      'pre_agent_transfer' => 'Transferred to Agent',
      'session_start' || 'session_in_progress' => 'In Progress',
      _ => '—',
    };
  }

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
        } else if (raw is String && raw.trim().isNotEmpty) {
          turns.add(_ChatTurn(isAgent: false, text: raw.trim()));
        }
      }
      if (turns.isNotEmpty) return turns;
    }

    final text = item['transcript_text']?.toString() ?? '';
    if (text.trim().isEmpty) return const [];
    final parsed = <_ChatTurn>[];
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final idx = trimmed.indexOf(':');
      if (idx > 0 && idx < 24) {
        final speaker = trimmed.substring(0, idx).trim().toLowerCase();
        final body = trimmed.substring(idx + 1).trim();
        if (body.isEmpty) continue;
        final isAgent = speaker.contains('bot') ||
            speaker.contains('agent') ||
            speaker.contains('assistant') ||
            speaker == 'ai';
        parsed.add(_ChatTurn(isAgent: isAgent, text: body));
      }
    }
    return parsed;
  }
}

class _ChatTurn {
  final bool isAgent;
  final String text;
  final String? timeLabel;

  const _ChatTurn({
    required this.isAgent,
    required this.text,
    this.timeLabel,
  });
}
