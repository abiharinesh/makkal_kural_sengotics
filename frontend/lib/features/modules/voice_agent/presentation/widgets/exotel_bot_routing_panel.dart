import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:makkal_kural/features/modules/voice_agent/data/exotel_routing_repository.dart';

class ExotelBotRoutingPanel extends StatefulWidget {
  const ExotelBotRoutingPanel({super.key});

  @override
  State<ExotelBotRoutingPanel> createState() => _ExotelBotRoutingPanelState();
}

class _ExotelBotRoutingPanelState extends State<ExotelBotRoutingPanel> {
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

  final _repo = ExotelRoutingRepository();
  final _testAreaCtrl = TextEditingController(text: 'RS Puram');
  final _testWardCtrl = TextEditingController();
  final _testPhoneCtrl = TextEditingController(text: '09597769501');

  ExotelRoutingCatalog? _catalog;
  ExotelRoutingAssignment? _selectedAssignment;
  String _testTool = 'lookup-infra';
  Map<String, dynamic>? _testResult;
  bool _loading = true;
  bool _syncing = false;
  bool _testing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _testAreaCtrl.dispose();
    _testWardCtrl.dispose();
    _testPhoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cat = await _repo.fetchCatalog(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _catalog = cat;
        _loading = false;
        if (cat.assignments.isEmpty) {
          _selectedAssignment = null;
        } else if (_selectedAssignment == null ||
            !cat.assignments.any((a) => a.id == _selectedAssignment!.id)) {
          _selectedAssignment = cat.assignments.first;
        } else {
          _selectedAssignment = cat.assignments
              .firstWhere((a) => a.id == _selectedAssignment!.id);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _syncFromExotel() async {
    setState(() => _syncing = true);
    try {
      final cat = await _repo.syncFromExotel();
      if (!mounted) return;
      final sync = cat.syncResult ?? const {};
      final phones = (sync['phones'] as Map?)?['synced'] ?? 0;
      final applets = (sync['phones'] as Map?)?['applets_discovered'] ?? 0;
      final bots = (sync['bots'] as Map?)?['synced'] ?? 0;

      setState(() {
        _catalog = cat;
        _syncing = false;
        if (cat.assignments.isNotEmpty && _selectedAssignment == null) {
          _selectedAssignment = cat.assignments.first;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Synced $bots Voicebots, $phones ExoPhones, and $applets Flow/Applet IDs from Exotel.',
          ),
          backgroundColor: _teal,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _syncing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exotel sync failed: $e'),
          backgroundColor: _red,
        ),
      );
    }
  }

  Future<void> _runToolTest() async {
    final sel = _selectedAssignment;
    if (sel == null) return;
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final res = await _repo.testToolRouting(
        tool: _testTool,
        botKey: sel.botUuid,
        areaName: _testTool == 'lookup-infra' ? _testAreaCtrl.text.trim() : null,
        wardNumber:
            _testTool == 'lookup-infra' ? _testWardCtrl.text.trim() : null,
        callerPhone:
            _testTool == 'fetch-complaints' ? _testPhoneCtrl.text.trim() : null,
      );
      if (!mounted) return;
      setState(() {
        _testResult = res;
        _testing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _testing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tool test failed: $e'), backgroundColor: _red),
      );
    }
  }

  void _copy(String label, String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied $label to clipboard.'),
        backgroundColor: _teal,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _catalog == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(child: CircularProgressIndicator(color: _teal)),
      );
    }

    if (_error != null && _catalog == null) {
      return Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _redSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Row(
          children: [
            const Icon(Icons.lock_outline_rounded, color: _red),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Unable to load Exotel Bot & Applet Routing: $_error',
                style: const TextStyle(fontSize: 13, color: _red),
              ),
            ),
            TextButton(
              onPressed: () => _loadCatalog(forceRefresh: true),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final cat = _catalog!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopActionBanner(cat),
        const SizedBox(height: 16),
        _buildKpis(cat),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1020;
            final left = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildAssignmentsCard(cat),
                const SizedBox(height: 16),
                _buildExotelCatalogCard(cat),
              ],
            );
            final right = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildToolUrlsCard(),
                const SizedBox(height: 16),
                _buildLiveTestCard(),
              ],
            );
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
                Expanded(flex: 6, child: left),
                const SizedBox(width: 16),
                Expanded(flex: 4, child: right),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildTopActionBanner(ExotelRoutingCatalog cat) {
    final isDistrict = cat.scope == 'district_or_tenant';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Exotel Bot, Applet & Local Body Routing',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _indigoSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isDistrict ? 'District / Tenant Scope' : 'Branch Admin Scope',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _indigo,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              const Text(
                'Pull Voicebots & Flow IDs from Exotel, map each Bot + Applet to its Local Body, and isolate Tool API calls automatically.',
                style: TextStyle(fontSize: 12.5, color: _muted),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _openRegisterAppletDialog(cat),
                icon: const Icon(Icons.account_tree_outlined, size: 16),
                label: const Text('Register Flow / Applet'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _ink,
                  side: const BorderSide(color: _border),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _syncing ? null : _syncFromExotel,
                icon: _syncing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_sync_rounded, size: 16),
                label: Text(_syncing
                    ? 'Syncing Exotel...'
                    : 'Pull Bots & Flows from Exotel'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _indigo,
                  foregroundColor: Colors.white,
                ),
              ),
              FilledButton.icon(
                onPressed: () => _openAssignDialog(cat),
                icon: const Icon(Icons.add_link_rounded, size: 17),
                label: const Text('Assign Bot / Applet'),
                style: FilledButton.styleFrom(backgroundColor: _teal),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKpis(ExotelRoutingCatalog cat) {
    final cards = [
      _RoutingKpi(
        title: 'EXOTEL AI VOICEBOTS',
        value: '${cat.bots.length}',
        sub: 'Live v2 Voicebots',
        color: _indigo,
      ),
      _RoutingKpi(
        title: 'APP BAZAAR FLOW / APPLETS',
        value: '${cat.applets.length}',
        sub: 'Extracted Flow IDs',
        color: _teal,
      ),
      _RoutingKpi(
        title: 'EXOPHONES & SIP DIDS',
        value: '${cat.phones.length}',
        sub: 'Virtual Lines Mapped',
        color: _amber,
      ),
      _RoutingKpi(
        title: 'LOCAL BODY ASSIGNMENTS',
        value: '${cat.assignments.length}',
        sub: '${cat.orgUnits.length} Assignable Units',
        color: _tealText,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900 ? 4 : 2;
        final w = (constraints.maxWidth - 14 * (cols - 1)) / cols;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: cards.map((c) => SizedBox(width: w, child: c)).toList(),
        );
      },
    );
  }

  Widget _buildAssignmentsCard(ExotelRoutingCatalog cat) {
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
          const Text(
            'Active Bot + Applet Assignments by Local Body',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Click any assignment to inspect its Bot-Scoped Tool URLs and run a database isolation test.',
            style: TextStyle(fontSize: 12, color: _muted),
          ),
          const SizedBox(height: 12),
          if (cat.assignments.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: _canvas,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: const Text(
                'No Bot or Applet assignments yet. Pull bots from Exotel and assign one to your municipality.',
                style: TextStyle(fontSize: 13, color: _muted),
                textAlign: TextAlign.center,
              ),
            )
          else
            ...cat.assignments.map((a) {
              final selected = _selectedAssignment?.id == a.id;
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() {
                  _selectedAssignment = a;
                  _testResult = null;
                }),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: selected ? _tealSoft : _canvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: selected ? _teal : _border),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  a.orgUnitName,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                  ),
                                ),
                                if (a.branchCode != null)
                                  _badge(a.branchCode!, _indigoSoft, _indigo),
                                if (a.flowId != null)
                                  _badge(
                                    'Flow / Applet: ${a.flowId}',
                                    _amberSoft,
                                    _amber,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Bot: ${a.botName} (${a.botVersion ?? 'v1'}) • ID: ${a.botUuid}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: _ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (a.phoneNumber != null || a.sipDid != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Line: ${a.phoneNumber ?? '-'}'
                                '${a.sipDid != null ? ' • SIP DID: ${a.sipDid}' : ''}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: _muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove assignment',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: _red,
                        ),
                        onPressed: () async {
                          await _repo.removeAssignment(a.id);
                          _loadCatalog(forceRefresh: true);
                        },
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

  Widget _buildExotelCatalogCard(ExotelRoutingCatalog cat) {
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
          const Text(
            'Synced Exotel Server Resources',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'VOICEBOTS & ASSISTANTS',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: _muted,
            ),
          ),
          const SizedBox(height: 6),
          ...cat.bots.map(
            (b) => Container(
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
                      Expanded(
                        child: Text(
                          '${b.botName} (${b.botVersion ?? 'v1'})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                      ),
                      _badge(
                        b.isActive ? 'Active' : 'Inactive in Exotel',
                        b.isActive ? _tealSoft : _amberSoft,
                        b.isActive ? _tealText : _amber,
                      ),
                      const SizedBox(width: 6),
                      _badge(
                        b.supportedLanguages.isEmpty
                            ? 'ta'
                            : b.supportedLanguages.join(', '),
                        _tealSoft,
                        _tealText,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    'Bot ID: ${b.botId}'
                    '${b.assistantId != null ? ' • Assistant ID: ${b.assistantId}' : ''}',
                    style: const TextStyle(fontSize: 11.5, color: _muted),
                  ),
                  if (b.toolsSnapshot.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: b.toolsSnapshot
                          .map(
                            (t) => _badge(
                              'Tool: ${t['name'] ?? ''}',
                              _indigoSoft,
                              _indigo,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'EXOPHONES & APP BAZAAR FLOW IDS',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: _muted,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Note: Exotel auto-sync pulls Custom Apps attached to an ExoPhone. Unlinked flows with EXOPHONES: None (no Exotel list API) can be added via Register Flow / Applet.',
            style: TextStyle(fontSize: 11, color: _muted),
          ),
          const SizedBox(height: 6),
          ...cat.phones.map(
            (p) => ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: const Icon(Icons.phone_in_talk_rounded, size: 18, color: _teal),
              title: Text(
                '${p.phoneNumber}${p.flowId != null ? '  →  Flow ${p.flowId}' : ''}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              subtitle: Text(
                '${p.assignedOrgName ?? 'Unassigned'}${p.sipDid != null ? ' • SIP DID ${p.sipDid}' : ''}',
                style: const TextStyle(fontSize: 11.5, color: _muted),
              ),
            ),
          ),
          ...cat.applets.map(
            (ap) => ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              leading: const Icon(Icons.account_tree_rounded, size: 18, color: _indigo),
              title: Text(
                '${ap.appletName} (Flow ${ap.flowId})',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              subtitle: Text(
                '${ap.appletType} • Bot: ${ap.linkedBotName ?? 'Not linked'}',
                style: const TextStyle(fontSize: 11.5, color: _muted),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolUrlsCard() {
    final sel = _selectedAssignment;
    final urls = sel?.toolUrls;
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
          const Text(
            'Bot-Scoped Exotel Tool & Webhook URLs',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            sel == null
                ? 'Select an assignment on the left to generate scoped URLs.'
                : 'Paste these URLs in Exotel Studio Tools/Webhooks so calls strictly resolve to ${sel.orgUnitName}:',
            style: const TextStyle(fontSize: 12, color: _muted),
          ),
          if (urls != null) ...[
            const SizedBox(height: 12),
            _urlRow('1. lookup_infrastructure (GET)', urls.lookupInfraUrl),
            _urlRow('2. fetch_existing_complaints (GET)', urls.fetchComplaintsUrl),
            _urlRow('3. create_civic_complaint (POST)', urls.createComplaintUrl),
            _urlRow('4. Session & Transcript Webhook (POST)', urls.webhookUrl),
            if (urls.flowScopedLookupUrl != null)
              _urlRow(
                'Alt: Flow-Scoped Endpoint (Flow ${sel?.flowId})',
                urls.flowScopedLookupUrl!,
              ),
            if (urls.bearerHeader != null)
              _urlRow('Optional Auth Header (Secret)', urls.bearerHeader!),
          ],
        ],
      ),
    );
  }

  Widget _urlRow(String label, String url) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _canvas,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _indigo,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  url,
                  style: const TextStyle(fontSize: 11.5, color: _ink),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy',
            onPressed: () => _copy(label, url),
            icon: const Icon(Icons.copy_rounded, size: 16, color: _teal),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveTestCard() {
    final sel = _selectedAssignment;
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
          const Text(
            'Live Bot Routing & DB Scope Verifier',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sel == null
                ? 'Select an assignment to run a live tool routing test.'
                : 'Simulates an Exotel tool hit from Bot ${sel.botUuid} with zero hardcoded branch_code.',
            style: const TextStyle(fontSize: 12, color: _muted),
          ),
          if (sel != null) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _testTool,
              decoration: const InputDecoration(
                labelText: 'Tool Endpoint to Test',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'lookup-infra',
                  child: Text('lookup_infrastructure'),
                ),
                DropdownMenuItem(
                  value: 'fetch-complaints',
                  child: Text('fetch_existing_complaints'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _testTool = v);
              },
            ),
            const SizedBox(height: 10),
            if (_testTool == 'lookup-infra')
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _testAreaCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Area / Landmark',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _testWardCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Ward (optional)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              )
            else
              TextField(
                controller: _testPhoneCtrl,
                decoration: const InputDecoration(
                  labelText: 'Caller Phone',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _testing ? null : _runToolTest,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: Text(_testing ? 'Running Test...' : 'Test Tool Routing'),
                style: FilledButton.styleFrom(backgroundColor: _teal),
              ),
            ),
            if (_testResult != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _canvas,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Resolved Org: ${(_testResult!['resolved_org_unit'] as Map?)?['name'] ?? 'UNRESOLVED'} '
                      '(${_testResult!['resolved_by']})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _tealText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      const JsonEncoder.withIndent('  ')
                          .convert(_testResult!['tool_response']),
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _openRegisterAppletDialog(ExotelRoutingCatalog cat) async {
    final flowCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    int? selectedBotId = cat.bots.isNotEmpty ? cat.bots.first.id : null;
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('Register App Bazaar Flow / Voicebot Applet'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: flowCtrl,
                  decoration: const InputDecoration(
                    labelText: 'App Bazaar Flow / Applet ID (e.g. 1418686) *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Applet Name (e.g. Coimbatore Voicebot Applet) *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: selectedBotId,
                  decoration: const InputDecoration(
                    labelText: 'Connected AI Voicebot (optional)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('None / Standard IVR Flow'),
                    ),
                    ...cat.bots.map(
                      (b) => DropdownMenuItem<int?>(
                        value: b.id,
                        child: Text(b.botName),
                      ),
                    ),
                  ],
                  onChanged: (v) => setDlg(() => selectedBotId = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Description / Notes',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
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
                      if (flowCtrl.text.trim().isEmpty ||
                          nameCtrl.text.trim().isEmpty) {
                        return;
                      }
                      setDlg(() => saving = true);
                      try {
                        await _repo.registerApplet(
                          flowId: flowCtrl.text.trim(),
                          appletName: nameCtrl.text.trim(),
                          botId: selectedBotId,
                          description: descCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Save failed: $e')),
                          );
                        }
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Applet'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) _loadCatalog(forceRefresh: true);
  }

  Future<void> _openAssignDialog(ExotelRoutingCatalog cat) async {
    int? botId = cat.bots.isNotEmpty ? cat.bots.first.id : null;
    int? appletId = cat.applets.isNotEmpty ? cat.applets.first.id : null;
    int? phoneId = cat.phones.isNotEmpty ? cat.phones.first.id : null;
    int? orgId = cat.orgUnits.isNotEmpty ? cat.orgUnits.first.id : null;
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('Assign Exotel Bot & Applet to Local Body'),
          content: SizedBox(
            width: 470,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int?>(
                  initialValue: botId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Exotel AI Voicebot *',
                    border: OutlineInputBorder(),
                  ),
                  items: cat.bots
                      .map(
                        (b) => DropdownMenuItem<int?>(
                          value: b.id,
                          child: Text(
                            '${b.botName}${b.isActive ? '' : ' [Inactive]'} (${b.botId.substring(0, b.botId.length >= 8 ? 8 : b.botId.length)}...)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setDlg(() => botId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: orgId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Target Corporation / Municipality / Local Body *',
                    border: OutlineInputBorder(),
                  ),
                  items: cat.orgUnits
                      .map(
                        (o) => DropdownMenuItem<int?>(
                          value: o.id,
                          child: Text(
                            '${o.name}${o.branchCode != null ? ' (${o.branchCode})' : ''}',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setDlg(() => orgId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: appletId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'App Bazaar Flow / Applet ID (optional)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('None / Direct Bot Assignment'),
                    ),
                    ...cat.applets.map(
                      (a) => DropdownMenuItem<int?>(
                        value: a.id,
                        child: Text('Flow ${a.flowId} — ${a.appletName}'),
                      ),
                    ),
                  ],
                  onChanged: (v) => setDlg(() => appletId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: phoneId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Virtual ExoPhone Line (optional)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('None / Configure later'),
                    ),
                    ...cat.phones.map(
                      (p) => DropdownMenuItem<int?>(
                        value: p.id,
                        child: Text(
                          '${p.phoneNumber}${p.flowId != null ? ' (Flow ${p.flowId})' : ''}',
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) => setDlg(() => phoneId = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _teal),
              onPressed: saving || botId == null || orgId == null
                  ? null
                  : () async {
                      setDlg(() => saving = true);
                      try {
                        await _repo.assignBot(
                          botId: botId!,
                          orgUnitId: orgId!,
                          appletId: appletId,
                          phoneNumberId: phoneId,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlg(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Assignment failed: $e')),
                          );
                        }
                      }
                    },
              child: Text(saving ? 'Assigning...' : 'Save Assignment'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) _loadCatalog(forceRefresh: true);
  }

  Widget _badge(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _RoutingKpi extends StatelessWidget {
  final String title;
  final String value;
  final String sub;
  final Color color;

  const _RoutingKpi({
    required this.title,
    required this.value,
    required this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF64748B),
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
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
