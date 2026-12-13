import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:makkal_kural/config/app_theme.dart';
import 'package:makkal_kural/core/api/api_client.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/widgets/voice_agent_audio_player.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/widgets/voice_agent_shared.dart';
import 'package:makkal_kural/features/modules/voice_agent/presentation/widgets/voice_agent_transcript_viewer.dart';

/// Visualizes Exotel AI Voicebot webhook lifecycle data (`session_start`,
/// `transcript_events`, `pre_agent_transfer`, `session_end`) inside the
/// AI Voice Agent hub.
class ExotelWebhookTab extends StatefulWidget {
  const ExotelWebhookTab({super.key});

  @override
  State<ExotelWebhookTab> createState() => _ExotelWebhookTabState();
}

class _ExotelWebhookTabState extends State<ExotelWebhookTab> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  String _statusFilter = 'all';
  int? _expandedId;
  final Set<int> _showRawJsonIds = {};

  Map<String, dynamic> _summary = const {};
  Map<String, dynamic> _analytics = const {};
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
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
      final params = <String, String>{'take': '50'};
      if (_statusFilter != 'all') params['status'] = _statusFilter;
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
        _summary = Map<String, dynamic>.from(map['summary'] as Map? ?? {});
        _analytics = Map<String, dynamic>.from(map['analytics'] as Map? ?? {});
        _items = rawItems;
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

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _metrics(),
        _analyticsBar(),
        _controls(),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _metrics() {
    final total = _summary['total'] ?? 0;
    final inProgress = _summary['in_progress'] ?? 0;
    final completed = _summary['completed'] ?? 0;
    final transferred = _summary['transferred'] ?? 0;
    final withRecording = _summary['with_recording'] ?? 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          VoiceMetric(
            label: 'WEBHOOK SESSIONS',
            value: '$total',
            icon: Icons.webhook_rounded,
            caption: 'Exotel bot sessions',
          ),
          VoiceMetric(
            label: 'IN PROGRESS',
            value: '$inProgress',
            icon: Icons.podcasts_rounded,
            tone: (inProgress as num) > 0 ? MetricTone.warn : MetricTone.neutral,
            caption: 'active / turn events',
          ),
          VoiceMetric(
            label: 'COMPLETED',
            value: '$completed',
            icon: Icons.check_circle_outline_rounded,
            tone: MetricTone.good,
            caption: 'session_end received',
          ),
          VoiceMetric(
            label: 'AGENT TRANSFERS',
            value: '$transferred',
            icon: Icons.phone_forwarded_rounded,
            tone: (transferred as num) > 0 ? MetricTone.warn : MetricTone.neutral,
            caption: 'pre_agent_transfer',
          ),
          VoiceMetric(
            label: 'WITH RECORDING',
            value: '$withRecording',
            icon: Icons.graphic_eq_rounded,
            tone: MetricTone.good,
            caption: 'audio linked',
          ),
        ],
      ),
    );
  }

  Widget _analyticsBar() {
    final resolved = (_analytics['resolved_count'] as num?)?.toInt() ?? 0;
    final unresolved = (_analytics['unresolved_count'] as num?)?.toInt() ?? 0;
    final breakdown = _analytics['unresolved_breakdown'] is Map
        ? Map<String, dynamic>.from(_analytics['unresolved_breakdown'] as Map)
        : <String, dynamic>{};
    final topIntents = (_analytics['top_intents'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    if (resolved == 0 && unresolved == 0 && topIntents.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.bgCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.stroke),
        ),
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (resolved > 0 || unresolved > 0) ...[
              Text(
                'Query Outcomes:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textMuted,
                ),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text('Resolved: $resolved',
                    style: const TextStyle(fontSize: 11)),
                backgroundColor: AppTheme.accent.withValues(alpha: 0.12),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text('Unresolved: $unresolved',
                    style: const TextStyle(fontSize: 11)),
                backgroundColor: AppTheme.warning.withValues(alpha: 0.14),
              ),
              ...breakdown.entries.map(
                (e) => Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text('${e.key}: ${e.value}',
                      style: const TextStyle(fontSize: 11)),
                ),
              ),
            ],
            if (topIntents.isNotEmpty) ...[
              Text(
                'Top Intents:',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textMuted,
                ),
              ),
              ...topIntents.map(
                (t) => Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.label_outline_rounded, size: 14),
                  label: Text('${t['intent']} (${t['count']})',
                      style: const TextStyle(fontSize: 11)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _controls() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 260,
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search session ID, phone, transcript...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onSubmitted: (_) => _load(),
            ),
          ),
          _filterChip('all', 'All'),
          _filterChip('session_in_progress', 'In Progress'),
          _filterChip('completed', 'Completed'),
          _filterChip('pre_agent_transfer', 'Transfers'),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh webhook events',
            onPressed: _load,
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String value, String label) {
    final selected = _statusFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) {
        setState(() => _statusFilter = value);
        _load();
      },
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Failed to load webhook data: $_error',
                  style: const TextStyle(color: AppTheme.error)),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No Exotel webhook events recorded yet.\nConfigure Exotel Session Start / End webhooks to /api/bot/webhook and /api/bot/session-end.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textMuted),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: _items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _interactionCard(_items[index]),
    );
  }

  Widget _interactionCard(Map<String, dynamic> item) {
    final id = (item['id'] as num?)?.toInt() ?? 0;
    final expanded = _expandedId == id;
    final status = item['status']?.toString() ?? 'unknown';
    final caller = item['customer_number']?.toString() ?? 'Unknown caller';
    final botName = item['bot_name']?.toString() ?? 'Exotel Voicebot';
    final callSid = item['call_sid']?.toString() ?? '';
    final interactionId = item['interaction_id']?.toString() ?? '';
    final duration = item['duration_seconds'];
    final audioUrl = item['audio_url']?.toString();
    final transcript = item['transcript_text']?.toString() ?? '';
    final startedAtRaw = item['started_at']?.toString();
    final startedAt =
        startedAtRaw != null ? DateTime.tryParse(startedAtRaw)?.toLocal() : null;
    final meta = item['metadata'] is Map
        ? Map<String, dynamic>.from(item['metadata'] as Map)
        : <String, dynamic>{};
    final webhookMeta = meta['_webhook_meta'] is Map
        ? Map<String, dynamic>.from(meta['_webhook_meta'] as Map)
        : <String, dynamic>{};
    final events = (meta['_events'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    final badgeColor = switch (status) {
      'completed' || 'session_end' || 'session_ended' => AppTheme.accent,
      'pre_agent_transfer' => AppTheme.warning,
      'session_start' || 'session_in_progress' => AppTheme.primary,
      _ => AppTheme.textMuted,
    };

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
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _expandedId = expanded ? null : id),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: badgeColor.withValues(alpha: 0.12),
                    child: Icon(Icons.smart_toy_outlined,
                        size: 18, color: badgeColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              caller,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: badgeColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                status,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: badgeColor,
                                ),
                              ),
                            ),
                            if (webhookMeta['trigger_reason'] != null) ...[
                              const SizedBox(width: 6),
                              Text(
                                '(${webhookMeta['trigger_reason']})',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            botName,
                            if (callSid.isNotEmpty) 'SID: $callSid',
                            if (duration != null) '${duration}s',
                            if (startedAt != null)
                              DateFormat('dd MMM, hh:mm a').format(startedAt),
                          ].join(' • '),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (audioUrl != null && audioUrl.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(Icons.graphic_eq_rounded,
                          size: 18, color: AppTheme.accent),
                    ),
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppTheme.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _metaGrid(
                    interactionId: interactionId,
                    callSid: callSid,
                    webhookMeta: webhookMeta,
                    meta: meta,
                  ),
                  if (events.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Webhook Lifecycle Events',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: events.map((ev) {
                        final st = ev['session_state']?.toString() ?? 'event';
                        final tr = ev['trigger_reason']?.toString();
                        final label = tr != null ? '$st ($tr)' : st;
                        return Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.bolt_rounded, size: 14),
                          label: Text(label, style: const TextStyle(fontSize: 11)),
                        );
                      }).toList(),
                    ),
                  ],
                  if (audioUrl != null && audioUrl.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    VoiceAudioPlayer(audioUrl: audioUrl),
                  ],
                  if (transcript.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    VoiceTranscriptViewer(transcriptTamil: transcript),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            if (_showRawJsonIds.contains(id)) {
                              _showRawJsonIds.remove(id);
                            } else {
                              _showRawJsonIds.add(id);
                            }
                          });
                        },
                        icon: const Icon(Icons.data_object_rounded, size: 16),
                        label: Text(_showRawJsonIds.contains(id)
                            ? 'Hide Raw Webhook JSON'
                            : 'View Raw Webhook JSON'),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () {
                          final pretty =
                              const JsonEncoder.withIndent('  ').convert(meta);
                          Clipboard.setData(ClipboardData(text: pretty));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Webhook JSON copied')),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copy JSON'),
                      ),
                    ],
                  ),
                  if (_showRawJsonIds.contains(id))
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: SelectableText(
                        const JsonEncoder.withIndent('  ').convert(meta),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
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
  }

  Widget _metaGrid({
    required String interactionId,
    required String callSid,
    required Map<String, dynamic> webhookMeta,
    required Map<String, dynamic> meta,
  }) {
    final entries = <MapEntry<String, String>>[
      if (interactionId.isNotEmpty) MapEntry('Session / Interaction ID', interactionId),
      if (webhookMeta['conversation_id'] != null)
        MapEntry('Conversation ID', '${webhookMeta['conversation_id']}'),
      if (callSid.isNotEmpty) MapEntry('Call SID (external_id)', callSid),
      if (webhookMeta['landing_number'] != null)
        MapEntry('Landing Number', '${webhookMeta['landing_number']}'),
      if (webhookMeta['contact_uri'] != null)
        MapEntry('Caller (contact_uri)', '${webhookMeta['contact_uri']}'),
      if (webhookMeta['intent'] != null || meta['service_type'] != null)
        MapEntry('Detected Intent',
            '${webhookMeta['intent'] ?? meta['service_type']}'),
      if (webhookMeta['org_unit_name'] != null)
        MapEntry('Municipality', '${webhookMeta['org_unit_name']}'),
      if (webhookMeta['query_status'] != null)
        MapEntry('Query Status', '${webhookMeta['query_status']}'),
      if (webhookMeta['unresolved_category'] != null)
        MapEntry('Unresolved Reason', '${webhookMeta['unresolved_category']}'),
      if (webhookMeta['open_complaint_id'] != null)
        MapEntry('Open Ticket on Start', '${webhookMeta['open_complaint_id']}'),
      if (meta['ward_number'] != null)
        MapEntry('Ward', '${meta['ward_number']}'),
      if (meta['complaint_id'] != null)
        MapEntry('Complaint ID', '${meta['complaint_id']}'),
    ];

    if (entries.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: entries
          .map(
            (e) => SizedBox(
              width: 220,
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
    );
  }
}
