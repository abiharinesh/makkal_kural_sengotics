import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:makkal_kural/config/api_config.dart';
import 'package:makkal_kural/core/api/api_client.dart';
import 'package:makkal_kural/core/download/a4_qr_print.dart';
import 'package:makkal_kural/core/download/browser_download.dart';
import 'package:makkal_kural/core/models/pole_model.dart';
import 'package:makkal_kural/features/auth/bloc/auth_bloc.dart';
import 'package:makkal_kural/features/modules/document_templates/data/qr_sticker_template.dart';

class PolesConsoleView extends StatefulWidget {
  final List<PoleModel> poles;
  final String orgName;
  final bool isLoading;
  final String? errorMessage;
  final int initialView;
  final VoidCallback onRefresh;
  final VoidCallback? onAddPole;
  final ValueChanged<PoleModel>? onEditPole;
  final ValueChanged<PoleModel>? onDeletePole;
  final ValueChanged<PoleModel>? onGenerateQr;
  final ValueChanged<PoleModel>? onDispatchElectrician;

  const PolesConsoleView({
    super.key,
    required this.poles,
    this.orgName = 'Coimbatore Municipal Corporation',
    required this.isLoading,
    this.errorMessage,
    this.initialView = 0,
    required this.onRefresh,
    this.onAddPole,
    this.onEditPole,
    this.onDeletePole,
    this.onGenerateQr,
    this.onDispatchElectrician,
  });

  @override
  State<PolesConsoleView> createState() => _PolesConsoleViewState();
}

class _PolesConsoleViewState extends State<PolesConsoleView> {
  // Stitch Teal & Slate Civic Design Tokens
  static const _canvas = Color(0xFFF8FAFC);
  static const _surface = Color(0xFFFFFFFF);
  static const _border = Color(0xFFE2E8F0);
  static const _textPrimary = Color(0xFF0F172A);
  static const _textSecondary = Color(0xFF475569);
  static const _textMuted = Color(0xFF64748B);

  static const _teal = Color(0xFF0F766E);
  static const _tealSoft = Color(0xFFCCFBF1);
  static const _mintSoft = Color(0xFFD1FAE5);
  static const _mintRow = Color(0xFFECFDF5);
  static const _indigo = Color(0xFF4F46E5);
  static const _indigoSoft = Color(0xFFE0E7FF);
  static const _red = Color(0xFFDC2626);
  static const _redSoft = Color(0xFFFEE2E2);

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'All'; // All, Active, Faulty
  String _wardFilter = 'All Wards';
  int _rowsPerPage = 10;
  int _currentPage = 0;
  int? _selectedPoleId;
  late int _activeView; // 0: Pole Console, 1: GIS Pole Map, 2: Faulty, 3: QR Sheets
  bool _mapFullWidth = false;
  double _mapZoom = 1.0;
  final Set<int> _checkedPoleIds = {};

  void _applyViewPreset(int view) {
    _activeView = view.clamp(0, 3);
    _mapFullWidth = _activeView == 1;
    _statusFilter = _activeView == 2 ? 'Faulty' : 'All';
    _currentPage = 0;
    if (_activeView == 3 && _checkedPoleIds.isEmpty && widget.poles.isNotEmpty) {
      _checkedPoleIds.addAll(widget.poles.take(_rowsPerPage).map((p) => p.id));
    }
  }

  @override
  void initState() {
    super.initState();
    _applyViewPreset(widget.initialView);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isSuperAdmin =
          context.read<AuthBloc>().currentUser?.isPlatformAdmin ?? false;
      QrStickerTemplateStore.instance
          .refresh(isSuperAdmin: isSuperAdmin)
          .then((_) {
        if (mounted) setState(() {});
      });
    });
  }

  @override
  void didUpdateWidget(covariant PolesConsoleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialView != oldWidget.initialView) {
      setState(() => _applyViewPreset(widget.initialView));
    } else if (_activeView == 3 &&
        _checkedPoleIds.isEmpty &&
        widget.poles.isNotEmpty) {
      _checkedPoleIds.addAll(widget.poles.take(_rowsPerPage).map((p) => p.id));
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isFaulty(PoleModel p) {
    final active = (p.complaintStatusCounts['pending'] ?? 0) +
        (p.complaintStatusCounts['assigned'] ?? 0) +
        (p.complaintStatusCounts['in_progress'] ?? 0) +
        (p.complaintStatusCounts['reassign_required'] ?? 0) +
        (p.complaintStatusCounts['manual_review'] ?? 0);
    if (active > 0) return true;
    return p.complaintsCount > 0 &&
        (p.complaintStatusCounts['resolved'] ?? 0) < p.complaintsCount;
  }

  int _openComplaintsCount(PoleModel p) {
    final active = (p.complaintStatusCounts['pending'] ?? 0) +
        (p.complaintStatusCounts['assigned'] ?? 0) +
        (p.complaintStatusCounts['in_progress'] ?? 0) +
        (p.complaintStatusCounts['reassign_required'] ?? 0) +
        (p.complaintStatusCounts['manual_review'] ?? 0);
    if (active > 0) return active;
    final resolved = p.complaintStatusCounts['resolved'] ?? 0;
    return (p.complaintsCount - resolved).clamp(0, p.complaintsCount);
  }

  List<String> get _wardOptions {
    final set = <String>{};
    for (final p in widget.poles) {
      if (p.landmarks.isNotEmpty) {
        set.add(p.landmarks.first);
      }
    }
    final list = set.toList()..sort();
    return ['All Wards', ...list];
  }

  List<PoleModel> get _filteredPoles {
    final q = _searchQuery.trim().toLowerCase();
    return widget.poles.where((p) {
      final faulty = _isFaulty(p);
      if (_statusFilter == 'Active' && faulty) return false;
      if (_statusFilter == 'Faulty' && !faulty) return false;
      if (_wardFilter != 'All Wards' && !p.landmarks.contains(_wardFilter)) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay = [
          p.poleNumber ?? '',
          p.keypadId ?? '',
          p.landmarks.join(' '),
        ].join(' ').toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  PoleModel? _resolveSelected(List<PoleModel> filtered) {
    if (filtered.isEmpty) return null;
    if (_selectedPoleId != null) {
      for (final p in filtered) {
        if (p.id == _selectedPoleId) return p;
      }
    }
    for (final p in filtered) {
      if (_isFaulty(p)) return p;
    }
    return filtered.first;
  }

  void _openSingleQrPopup(PoleModel pole) {
    showDialog<void>(
      context: context,
      builder: (ctx) => _QrStickerPopupDialog(pole: pole),
    );
  }

  Future<void> _printA4Sheet(List<PoleModel> poles) async {
    if (poles.isEmpty) return;
    final tpl = QrStickerTemplateStore.instance.current;
    final accent = tpl.accentColorHex;
    final bg = tpl.backgroundColorHex;
    final cardsHtml = StringBuffer();

    for (final p in poles) {
      final url = 'https://makkalkural.sengotics.com/public/report/${p.id}';
      final painter = QrPainter(
        data: url,
        version: QrVersions.auto,
        gapless: true,
        eyeStyle: QrEyeStyle(
          eyeShape: tpl.eyeShape == 'circle'
              ? QrEyeShape.circle
              : QrEyeShape.square,
          color: const Color(0xFF0F172A),
        ),
        dataModuleStyle: QrDataModuleStyle(
          dataModuleShape: tpl.dataShape == 'circle'
              ? QrDataModuleShape.circle
              : QrDataModuleShape.square,
          color: const Color(0xFF0F172A),
        ),
      );
      final imgBytes = await painter.toImageData(240);
      final b64 = imgBytes != null
          ? base64Encode(imgBytes.buffer.asUint8List())
          : '';
      final poleNum = p.poleNumber ?? '#${p.id}';
      final badgeHtml = tpl.showPoleBadge
          ? '<div class="badge">POLE NUMBER: $poleNum</div>'
          : '';
      final helplineHtml =
          tpl.showHelpline ? '<div class="footer">${tpl.footerText}</div>' : '';
      cardsHtml.writeln('''
        <div class="cut-cell">
          <div class="sticker">
            <div class="hdr">${tpl.headerText}</div>
            <div class="sub">${tpl.subtextEn}</div>
            <div class="subta">${tpl.subtextTa}</div>
            <img class="qr" src="data:image/png;base64,$b64" />
            $badgeHtml
            $helplineHtml
          </div>
        </div>
      ''');
    }

    final isSingle = poles.length == 1;
    final gridCols = poles.length == 1
        ? 'minmax(0, 95mm)'
        : poles.length == 2
            ? 'repeat(2, minmax(0, 82mm))'
            : 'repeat(3, 1fr)';
    final qrSize = isSingle ? '52mm' : '34mm';
    final hdrSize = isSingle ? '14px' : '10.5px';
    final subSize = isSingle ? '12px' : '9.5px';
    final badgeSize = isSingle ? '12.5px' : '9.5px';

    final html = '''<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8" />
<title>Makkal Kural A4 QR Sticker Sheet</title>
<style>
  @page { size: A4 portrait; margin: 0; }
  * {
    box-sizing: border-box;
    -webkit-print-color-adjust: exact;
    print-color-adjust: exact;
  }
  body {
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Arial, sans-serif;
    margin: 0;
    padding: 0;
    background: #fff;
    color: #0F172A;
  }
  .a4-sheet {
    width: 210mm;
    min-height: 297mm;
    margin: 0 auto;
    padding: 12mm;
  }
  .sheet-bar {
    display: flex;
    justify-content: space-between;
    align-items: center;
    border-bottom: 1px solid #E2E8F0;
    padding-bottom: 4mm;
    margin-bottom: 6mm;
    font-size: 10px;
    color: #64748B;
  }
  .sheet-title { font-weight: 700; color: #0F172A; font-size: 11px; }
  .grid {
    display: grid;
    grid-template-columns: $gridCols;
    justify-content: center;
    gap: 5mm;
  }
  .cut-cell {
    border: 1px dashed #CBD5E1;
    border-radius: 6px;
    padding: 2.5mm;
    page-break-inside: avoid;
    break-inside: avoid;
  }
  .sticker {
    border: 2px solid $accent;
    border-radius: 10px;
    background: $bg;
    padding: ${isSingle ? '8mm 6mm' : '4mm 3mm'};
    text-align: center;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
  }
  .hdr { font-size: $hdrSize; font-weight: 800; color: $accent; letter-spacing: 0.4px; line-height: 1.2; }
  .sub { font-size: $subSize; color: #334155; margin-top: 3px; font-weight: 600; }
  .subta { font-size: $subSize; color: #64748B; margin-top: 2px; }
  .qr { width: $qrSize; height: $qrSize; margin: 4mm auto; display: block; }
  .badge {
    display: inline-block;
    background: #CCFBF1;
    color: $accent;
    font-size: $badgeSize;
    font-weight: 800;
    padding: 3px 10px;
    border-radius: 999px;
  }
  .footer { font-size: $subSize; color: #475569; margin-top: 5px; font-weight: 600; }
</style>
</head>
<body>
  <div class="a4-sheet">
    <div class="sheet-bar">
      <span class="sheet-title">${widget.orgName} — Street Light QR Stickers</span>
      <span>${poles.length} ${poles.length == 1 ? 'Pole' : 'Poles'} • A4 Print Sheet</span>
    </div>
    <div class="grid">${cardsHtml.toString()}</div>
  </div>
</body>
</html>''';

    await printHtmlDocument(html);
  }

  void _openQrSheetDialog(List<PoleModel> poles) {
    if (poles.isEmpty) return;
    final tpl = QrStickerTemplateStore.instance.current;
    final accent = tpl.accentColor;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('A4 QR Sticker Sheet (${poles.length} Poles)'),
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
        content: SizedBox(
          width: 680,
          height: 480,
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.78,
            ),
            itemCount: poles.length,
            itemBuilder: (_, i) {
              final p = poles[i];
              final url =
                  'https://makkalkural.sengotics.com/public/report/${p.id}';
              final poleNum = p.poleNumber ?? '#${p.id}';
              return Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: tpl.backgroundColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accent, width: 1.5),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      tpl.headerText,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tpl.subtextEn,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 8.5,
                        color: _textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    QrImageView(
                      data: url,
                      size: 96,
                      backgroundColor: tpl.backgroundColor,
                      eyeStyle: QrEyeStyle(
                        eyeShape: tpl.eyeShape == 'circle'
                            ? QrEyeShape.circle
                            : QrEyeShape.square,
                        color: const Color(0xFF0F172A),
                      ),
                      dataModuleStyle: QrDataModuleStyle(
                        dataModuleShape: tpl.dataShape == 'circle'
                            ? QrDataModuleShape.circle
                            : QrDataModuleShape.square,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    if (tpl.showPoleBadge) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'POLE: $poleNum',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ),
                    ],
                    if (tpl.showHelpline) ...[
                      const SizedBox(height: 4),
                      Text(
                        tpl.footerText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 8.5, color: _textMuted),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            onPressed: () => _printA4Sheet(poles),
            icon: const Icon(Icons.print_outlined, size: 16),
            label: const Text('Print A4 PDF'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _teal,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.poles;
    final filtered = _filteredPoles;
    final selected = _resolveSelected(filtered);

    final totalCount = all.length;
    final faultyCount = all.where(_isFaulty).length;
    final activeCount = totalCount - faultyCount;
    final uptimePct =
        totalCount == 0 ? 100 : ((activeCount / totalCount) * 100).round();
    final totalOpenComplaints =
        all.fold<int>(0, (sum, p) => sum + _openComplaintsCount(p));
    final gpsMapped =
        all.where((p) => p.latitude != null && p.longitude != null).length;
    final mappedPct =
        totalCount == 0 ? 0 : ((gpsMapped / totalCount) * 100).round();

    final totalFiltered = filtered.length;
    final totalPages =
        totalFiltered == 0 ? 1 : ((totalFiltered - 1) ~/ _rowsPerPage) + 1;
    final safePage = _currentPage.clamp(0, totalPages - 1);
    final startIdx = safePage * _rowsPerPage;
    final endIdx = (startIdx + _rowsPerPage).clamp(0, totalFiltered);
    final pageItems =
        totalFiltered == 0 ? <PoleModel>[] : filtered.sublist(startIdx, endIdx);

    return Container(
      color: _canvas,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(totalCount),
            const SizedBox(height: 12),
            _buildSubNavTabs(faultyCount),
            const SizedBox(height: 16),
            if (_activeView == 0) ...[
              _buildKpiRow(
                totalCount: totalCount,
                activeCount: activeCount,
                uptimePct: uptimePct,
                faultyCount: faultyCount,
                totalOpenComplaints: totalOpenComplaints,
                mappedPct: mappedPct,
              ),
            ],
            if (widget.errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _redSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  widget.errorMessage!,
                  style: const TextStyle(fontSize: 13, color: _red),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (widget.isLoading && all.isEmpty)
              const SizedBox(
                height: 260,
                child: Center(
                  child: CircularProgressIndicator(color: _teal),
                ),
              )
            else if (_activeView == 1)
              _buildGisMapOnlyView(
                all: all,
                filtered: filtered,
                selected: selected,
                activeCount: activeCount,
                faultyCount: faultyCount,
                gpsMapped: gpsMapped,
                mappedPct: mappedPct,
              )
            else if (_activeView == 2)
              _buildFaultyOutagesView(
                all: all,
                filtered: filtered,
                activeCount: activeCount,
                uptimePct: uptimePct,
                faultyCount: faultyCount,
                totalOpenComplaints: totalOpenComplaints,
              )
            else if (_activeView == 3)
              _buildQrSheetsView(filtered: filtered)
            else if (_mapFullWidth) ...[
              _buildRightColumn(
                filtered: filtered,
                selected: selected,
              ),
              const SizedBox(height: 16),
              _buildRegistryCard(
                filtered: filtered,
                pageItems: pageItems,
                startIdx: startIdx,
                endIdx: endIdx,
                totalFiltered: totalFiltered,
                safePage: safePage,
                totalPages: totalPages,
                totalCount: totalCount,
                selected: selected,
              ),
            ] else
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 980;
                  final leftCard = _buildRegistryCard(
                    filtered: filtered,
                    pageItems: pageItems,
                    startIdx: startIdx,
                    endIdx: endIdx,
                    totalFiltered: totalFiltered,
                    safePage: safePage,
                    totalPages: totalPages,
                    totalCount: totalCount,
                    selected: selected,
                  );
                  final rightCol = _buildRightColumn(
                    filtered: filtered,
                    selected: selected,
                  );
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: leftCard),
                        const SizedBox(width: 16),
                        Expanded(flex: 5, child: rightCol),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      leftCard,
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

  Widget _buildSubNavTabs(int faultyCount) {
    final tabs = <(int, String, String)>[
      (0, 'Pole Console', '/poles'),
      (1, 'GIS Pole Map', '/poles/gis-map'),
      (2, 'Faulty & Outages ($faultyCount)', '/poles/faulty'),
      (3, 'QR Sheets & Stickers', '/poles/qr-sheets'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: tabs.map((t) {
        final active = _activeView == t.$1;
        return InkWell(
          onTap: () {
            setState(() => _applyViewPreset(t.$1));
            context.go(t.$3);
          },
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: active ? _teal : _surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: active ? _teal : _border),
            ),
            child: Text(
              t.$2,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                color: active ? Colors.white : _textSecondary,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildHeader(int totalCount) {
    final wards = _wardOptions;
    final currentWard = wards.contains(_wardFilter) ? _wardFilter : 'All Wards';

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
              '${widget.orgName}  >  Public Works  >  Street Lights',
              style: const TextStyle(fontSize: 13, color: _textMuted),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                    '$totalCount Poles Monitored',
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
                onChanged: (v) => setState(() {
                  _searchQuery = v;
                  _currentPage = 0;
                }),
                style: const TextStyle(fontSize: 13, color: _textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search pole #, keypad ID, ward, or landmark...',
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
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: _border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: currentWard,
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 17,
                    color: _textMuted,
                  ),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary,
                  ),
                  items: wards
                      .map((w) => DropdownMenuItem(
                            value: w,
                            child: Text(w, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _wardFilter = v;
                        _currentPage = 0;
                      });
                    }
                  },
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: _border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: ['All', 'Active', 'Faulty'].map((f) {
                  final active = _statusFilter == f;
                  return InkWell(
                    onTap: () => setState(() {
                      _statusFilter = f;
                      _currentPage = 0;
                    }),
                    borderRadius: BorderRadius.circular(7),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: active ? _teal : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        f,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: active ? Colors.white : _textSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            InkWell(
              onTap: widget.onRefresh,
              borderRadius: BorderRadius.circular(9),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: _border),
                ),
                child: widget.isLoading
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
    required int totalCount,
    required int activeCount,
    required int uptimePct,
    required int faultyCount,
    required int totalOpenComplaints,
    required int mappedPct,
  }) {
    final cards = [
      _kpiCard(
        label: 'TOTAL STREET LIGHTS',
        value: '$totalCount',
        icon: Icons.lightbulb_outline_rounded,
        iconColor: _textSecondary,
        trailing: Text(
          widget.orgName.split(' ').first,
          style: const TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: 'OPERATIONAL',
        value: '$activeCount',
        icon: Icons.check_circle_outline_rounded,
        iconColor: _teal,
        trailing: _pill('$uptimePct% uptime', _mintSoft, _teal),
      ),
      _kpiCard(
        label: 'FAULTY / OUTAGES',
        value: '$faultyCount',
        icon: Icons.warning_amber_rounded,
        iconColor: _red,
        trailing: _pill(
          '$totalOpenComplaints Active complaint',
          _redSoft,
          _red,
        ),
      ),
      _kpiCard(
        label: 'QR TAGGED ASSETS',
        value: '$totalCount',
        icon: Icons.qr_code_2_rounded,
        iconColor: _indigo,
        trailing: Text(
          '$mappedPct% mapped',
          style: const TextStyle(fontSize: 12, color: _textMuted),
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
              const SizedBox(width: 8),
              Flexible(child: trailing),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRegistryCard({
    required List<PoleModel> filtered,
    required List<PoleModel> pageItems,
    required int startIdx,
    required int endIdx,
    required int totalFiltered,
    required int safePage,
    required int totalPages,
    required int totalCount,
    required PoleModel? selected,
  }) {
    final allPageChecked = pageItems.isNotEmpty &&
        pageItems.every((p) => _checkedPoleIds.contains(p.id));
    final selectedPolesForSheet =
        filtered.where((p) => _checkedPoleIds.contains(p.id)).toList();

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
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Street Light Pole Registry',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Click any pole row to inspect GIS location and linked citizen complaints • Showing ${pageItems.length} of $totalCount poles',
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
                if (widget.onAddPole != null)
                  ElevatedButton.icon(
                    onPressed: widget.onAddPole,
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text(
                      'Add Street Light Pole',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _teal,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_checkedPoleIds.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _mintRow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _teal.withValues(alpha: 0.25)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: true,
                        activeColor: _teal,
                        onChanged: (_) =>
                            setState(() => _checkedPoleIds.clear()),
                      ),
                      Text(
                        '${selectedPolesForSheet.length} Poles Selected',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _teal,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () =>
                            _openQrSheetDialog(selectedPolesForSheet),
                        icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                        label: Text(
                          'Generate QR Sheet (${selectedPolesForSheet.length})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _printA4Sheet(selectedPolesForSheet),
                        icon: const Icon(Icons.print_outlined, size: 15),
                        label: const Text(
                          'Print A4 Sheet',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _textPrimary,
                          backgroundColor: _surface,
                          side: const BorderSide(color: _border),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ],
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
                  'No poles match your current filter.',
                  style: TextStyle(fontSize: 13, color: _textMuted),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, tableBox) {
                Widget buildTableColumn() {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        color: _canvas,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 24,
                              child: Checkbox(
                                value: allPageChecked,
                                activeColor: _teal,
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                onChanged: (v) {
                                  setState(() {
                                    if (v == true) {
                                      for (final p in pageItems) {
                                        _checkedPoleIds.add(p.id);
                                      }
                                    } else {
                                      for (final p in pageItems) {
                                        _checkedPoleIds.remove(p.id);
                                      }
                                    }
                                  });
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              flex: 20,
                              child: _TableHead('POLE #'),
                            ),
                            const SizedBox(width: 6),
                            const Expanded(
                              flex: 19,
                              child: _TableHead('KEYPAD ID'),
                            ),
                            const SizedBox(width: 6),
                            const Expanded(
                              flex: 27,
                              child: _TableHead('WARD & LANDMARK'),
                            ),
                            const SizedBox(width: 6),
                            const Expanded(
                              flex: 16,
                              child: _TableHead('STATUS'),
                            ),
                            const SizedBox(width: 6),
                            const Expanded(
                              flex: 14,
                              child: _TableHead('ISSUES'),
                            ),
                            const SizedBox(width: 6),
                            const SizedBox(
                              width: 72,
                              child: _TableHead('ACTIONS'),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: _border),
                      ...pageItems.map((p) {
                        final isSelected = selected?.id == p.id;
                        final isChecked = _checkedPoleIds.contains(p.id);
                        final faulty = _isFaulty(p);
                        final openCount = _openComplaintsCount(p);
                        return InkWell(
                          onTap: () => setState(() => _selectedPoleId = p.id),
                          child: Stack(
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: isSelected ? _mintRow : _surface,
                                  border: const Border(
                                    bottom: BorderSide(
                                      color: _border,
                                      width: 0.7,
                                    ),
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 24,
                                      child: Checkbox(
                                        value: isChecked,
                                        activeColor: _teal,
                                        visualDensity: VisualDensity.compact,
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        onChanged: (v) {
                                          setState(() {
                                            if (v == true) {
                                              _checkedPoleIds.add(p.id);
                                            } else {
                                              _checkedPoleIds.remove(p.id);
                                            }
                                          });
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 20,
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            p.poleNumber ?? '#${p.id}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: _textPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      flex: 19,
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: _pill(
                                            'Keypad ${p.keypadId ?? 'N/A'}',
                                            _indigoSoft,
                                            _indigo,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      flex: 27,
                                      child: Text(
                                        p.landmarks.isNotEmpty
                                            ? p.landmarks.join(', ')
                                            : 'Ward Asset #${p.id}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: _textSecondary,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      flex: 16,
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: _statusPillWithDot(faulty),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      flex: 14,
                                      child: Text(
                                        openCount > 0
                                            ? '$openCount Open'
                                            : '${p.complaintsCount}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: openCount > 0
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: openCount > 0
                                              ? _red
                                              : _textSecondary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    SizedBox(
                                      width: 72,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          InkWell(
                                            onTap: () =>
                                                _openSingleQrPopup(p),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: Container(
                                              padding: const EdgeInsets.all(5),
                                              decoration: BoxDecoration(
                                                color: _mintSoft,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Icon(
                                                Icons.qr_code_2_rounded,
                                                size: 15,
                                                color: _teal,
                                              ),
                                            ),
                                          ),
                                          if (widget.onEditPole != null) ...[
                                            const SizedBox(width: 5),
                                            InkWell(
                                              onTap: () =>
                                                  widget.onEditPole!(p),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: _surface,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  border: Border.all(
                                                      color: _border),
                                                ),
                                                child: const Text(
                                                  'Edit',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: _textPrimary,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isSelected)
                                Positioned(
                                  left: 0,
                                  top: 0,
                                  bottom: 0,
                                  child: Container(width: 3, color: _teal),
                                ),
                            ],
                          ),
                        );
                      }),
                    ],
                  );
                }

                if (tableBox.maxWidth >= 460) {
                  return buildTableColumn();
                }
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(width: 520, child: buildTableColumn()),
                );
              },
            ),
          // Pagination footer
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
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
                            fontSize: 12,
                            color: _textPrimary,
                          ),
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
                    const SizedBox(width: 12),
                    Text(
                      totalFiltered == 0
                          ? 'Showing 0 of 0 poles'
                          : 'Showing ${startIdx + 1}–$endIdx of $totalFiltered poles',
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _pageButton(
                      icon: Icons.chevron_left_rounded,
                      enabled: safePage > 0,
                      onTap: () => setState(() => _currentPage = safePage - 1),
                    ),
                    for (int i = 0; i < totalPages && i < 5; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: InkWell(
                          onTap: () => setState(() => _currentPage = i),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: i == safePage ? _teal : _surface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: i == safePage ? _teal : _border,
                              ),
                            ),
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: i == safePage
                                    ? Colors.white
                                    : _textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    _pageButton(
                      icon: Icons.chevron_right_rounded,
                      enabled: safePage < totalPages - 1,
                      onTap: () => setState(() => _currentPage = safePage + 1),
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

  Widget _pageButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: _border),
        ),
        child: Icon(
          icon,
          size: 17,
          color: enabled ? _textPrimary : _textMuted.withValues(alpha: 0.4),
        ),
      ),
    );
  }

  Widget _buildRightColumn({
    required List<PoleModel> filtered,
    required PoleModel? selected,
  }) {
    final visiblePins = filtered.take(6).toList();
    final sel = selected ?? (visiblePins.isNotEmpty ? visiblePins.first : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildWardGisMapCard(
          visiblePins: visiblePins,
          sel: sel,
          mapHeight: _mapFullWidth ? 320 : 255,
          allowSplitToggle: true,
        ),
        if (sel != null) ...[
          const SizedBox(height: 16),
          _buildSelectedPoleDetailsCard(sel),
        ],
      ],
    );
  }

  Widget _buildWardGisMapCard({
    required List<PoleModel> visiblePins,
    required PoleModel? sel,
    required double mapHeight,
    required bool allowSplitToggle,
  }) {
    final selFaulty = sel != null ? _isFaulty(sel) : false;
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
              const Row(
                children: [
                  Icon(Icons.map_outlined, size: 17, color: _teal),
                  SizedBox(width: 7),
                  Text(
                    'Ward Pole GIS Map',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Text(
                    '${visiblePins.length} Nodes Plotted',
                    style: const TextStyle(fontSize: 12, color: _textMuted),
                  ),
                  if (allowSplitToggle) ...[
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () =>
                          setState(() => _mapFullWidth = !_mapFullWidth),
                      borderRadius: BorderRadius.circular(7),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _canvas,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: _border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _mapFullWidth
                                  ? Icons.close_fullscreen_rounded
                                  : Icons.open_in_full_rounded,
                              size: 13,
                              color: _textSecondary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _mapFullWidth ? 'Split View' : 'Full Width',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: mapHeight,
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
                    child: Transform.scale(
                      scale: _mapZoom,
                      child: CustomPaint(painter: _PoleGridPainter()),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _surface.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _border),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 7, color: _teal),
                          SizedBox(width: 5),
                          Text(
                            'Active',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _textPrimary,
                            ),
                          ),
                          SizedBox(width: 10),
                          Icon(Icons.circle, size: 7, color: _red),
                          SizedBox(width: 5),
                          Text(
                            'Faulty',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    right: 12,
                    top: 12,
                    child: Container(
                      decoration: BoxDecoration(
                        color: _surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _border),
                      ),
                      child: Column(
                        children: [
                          InkWell(
                            onTap: () => setState(
                              () =>
                                  _mapZoom = (_mapZoom + 0.15).clamp(0.85, 1.5),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(Icons.add, size: 15),
                            ),
                          ),
                          const Divider(height: 1, color: _border),
                          InkWell(
                            onTap: () => setState(
                              () =>
                                  _mapZoom = (_mapZoom - 0.15).clamp(0.85, 1.5),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(Icons.remove, size: 15),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  for (int i = 0; i < visiblePins.length; i++)
                    _buildMapMarker(visiblePins[i], i, sel?.id),
                  if (sel != null)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: _surface.withValues(alpha: 0.97),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _border),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'Pole ${sel.poleNumber ?? '#${sel.id}'}',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: _textPrimary,
                                        ),
                                      ),
                                      _pill(
                                        'Keypad ${sel.keypadId ?? 'N/A'}',
                                        _indigoSoft,
                                        _indigo,
                                      ),
                                      _statusPillWithDot(selFaulty),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.location_on_outlined,
                                        size: 13,
                                        color: _textMuted,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          '${(sel.latitude ?? 11.0086).toStringAsFixed(4)}° N, ${(sel.longitude ?? 76.9510).toStringAsFixed(4)}° E${sel.landmarks.isNotEmpty ? ' • ${sel.landmarks.first}' : ''}',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: _textMuted,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _openSingleQrPopup(sel),
                                  icon: const Icon(
                                    Icons.qr_code_2_rounded,
                                    size: 15,
                                  ),
                                  label: const Text(
                                    'View QR',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _teal,
                                    backgroundColor: _surface,
                                    side: const BorderSide(color: _border),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
                                if (widget.onDispatchElectrician != null) ...[
                                  const SizedBox(width: 8),
                                  ElevatedButton(
                                    onPressed: () =>
                                        widget.onDispatchElectrician!(sel),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _teal,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 9,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    child: const Text(
                                      'Dispatch Electrician',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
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
        ],
      ),
    );
  }

  Widget _buildSelectedPoleDetailsCard(PoleModel sel) {
    final selFaulty = _isFaulty(sel);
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
              const Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 17, color: _textSecondary),
                  SizedBox(width: 7),
                  Text(
                    'Selected Pole Details',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              _statusPillWithDot(selFaulty),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _detailBlock(
                  'POLE & KEYPAD',
                  '${sel.poleNumber ?? '#${sel.id}'} • Keypad ${sel.keypadId ?? 'N/A'}',
                ),
              ),
              Expanded(
                child: _detailBlock(
                  'GPS COORDINATES',
                  sel.latitude != null && sel.longitude != null
                      ? '${sel.latitude!.toStringAsFixed(4)}, ${sel.longitude!.toStringAsFixed(4)}'
                      : 'Not set',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _detailBlock(
            'LANDMARKS',
            sel.landmarks.isNotEmpty
                ? sel.landmarks.join(', ')
                : 'No landmarks tagged',
          ),
          const SizedBox(height: 12),
          _detailBlock(
            'LINKED COMPLAINTS',
            sel.complaintsCount > 0
                ? '${sel.complaintsCount} total (${_openComplaintsCount(sel)} open)'
                : '0 linked complaints',
            valueColor: _openComplaintsCount(sel) > 0 ? _red : null,
          ),
          if (widget.onEditPole != null || widget.onDeletePole != null) ...[
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (widget.onEditPole != null)
                  OutlinedButton.icon(
                    onPressed: () => widget.onEditPole!(sel),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('Edit Pole'),
                  ),
                if (widget.onDeletePole != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => widget.onDeletePole!(sel),
                    icon: const Icon(Icons.delete_outline,
                        size: 15, color: _red),
                    label: const Text(
                      'Delete',
                      style: TextStyle(color: _red),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── VIEW 1: DEDICATED GIS POLE MAP ────────────────────────────────────────
  Widget _buildGisMapOnlyView({
    required List<PoleModel> all,
    required List<PoleModel> filtered,
    required PoleModel? selected,
    required int activeCount,
    required int faultyCount,
    required int gpsMapped,
    required int mappedPct,
  }) {
    final visiblePins = filtered.take(12).toList();
    final sel = selected ?? (visiblePins.isNotEmpty ? visiblePins.first : null);
    final unmappedCount = (all.length - gpsMapped).clamp(0, all.length);

    final cards = [
      _kpiCard(
        label: 'GPS MAPPED POLES',
        value: '$gpsMapped',
        icon: Icons.my_location_rounded,
        iconColor: _teal,
        trailing: _pill('$mappedPct% coverage', _mintSoft, _teal),
      ),
      _kpiCard(
        label: 'ACTIVE GRID NODES',
        value: '$activeCount',
        icon: Icons.cell_tower_rounded,
        iconColor: _teal,
        trailing: const Text(
          'Online telemetry',
          style: TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: 'FAULTY GIS ALERTS',
        value: '$faultyCount',
        icon: Icons.location_off_outlined,
        iconColor: _red,
        trailing: _pill(
          faultyCount == 0 ? 'All clear' : '$faultyCount flagged',
          faultyCount == 0 ? _mintSoft : _redSoft,
          faultyCount == 0 ? _teal : _red,
        ),
      ),
      _kpiCard(
        label: 'MISSING GPS',
        value: '$unmappedCount',
        icon: Icons.edit_location_alt_outlined,
        iconColor: _indigo,
        trailing: Text(
          'Of ${all.length} total',
          style: const TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
    ];

    final locatorCard = Container(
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
                'GIS Ward Pole Locator',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              Text(
                '${filtered.length} poles',
                style: const TextStyle(fontSize: 12, color: _textMuted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No poles match the current filter.',
                style: TextStyle(fontSize: 13, color: _textMuted),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: filtered.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, color: _border),
                itemBuilder: (context, idx) {
                  final p = filtered[idx];
                  final isSel = sel?.id == p.id;
                  final faulty = _isFaulty(p);
                  return InkWell(
                    onTap: () => setState(() => _selectedPoleId = p.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      color: isSel ? _mintRow : Colors.transparent,
                      child: Row(
                        children: [
                          Icon(
                            Icons.location_on_rounded,
                            size: 16,
                            color: faulty ? _red : _teal,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.poleNumber ?? '#${p.id}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: _textPrimary,
                                  ),
                                ),
                                Text(
                                  p.landmarks.isNotEmpty
                                      ? p.landmarks.join(', ')
                                      : 'Coordinates: ${p.latitude?.toStringAsFixed(4) ?? '—'}, ${p.longitude?.toStringAsFixed(4) ?? '—'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: _textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          _statusPillWithDot(faulty),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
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
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 980;
            final mapCard = _buildWardGisMapCard(
              visiblePins: visiblePins,
              sel: sel,
              mapHeight: 470,
              allowSplitToggle: false,
            );
            final rightPane = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (sel != null) ...[
                  _buildSelectedPoleDetailsCard(sel),
                  const SizedBox(height: 16),
                ],
                locatorCard,
              ],
            );
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: mapCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 5, child: rightPane),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                mapCard,
                const SizedBox(height: 16),
                rightPane,
              ],
            );
          },
        ),
      ],
    );
  }

  // ── VIEW 2: FAULTY & OUTAGES DISPATCH QUEUE ───────────────────────────────
  Widget _buildFaultyOutagesView({
    required List<PoleModel> all,
    required List<PoleModel> filtered,
    required int activeCount,
    required int uptimePct,
    required int faultyCount,
    required int totalOpenComplaints,
  }) {
    final faultyList = filtered.where(_isFaulty).toList();
    final wardBuckets = <String, ({int total, int active, int faulty})>{};
    for (final p in all) {
      final ward = p.landmarks.isNotEmpty ? p.landmarks.first : 'Unassigned';
      final prev = wardBuckets[ward] ?? (total: 0, active: 0, faulty: 0);
      final f = _isFaulty(p);
      wardBuckets[ward] = (
        total: prev.total + 1,
        active: prev.active + (f ? 0 : 1),
        faulty: prev.faulty + (f ? 1 : 0),
      );
    }
    final wardEntries = wardBuckets.entries.toList()
      ..sort((a, b) => b.value.faulty.compareTo(a.value.faulty));

    final kpis = [
      _kpiCard(
        label: 'FAULTY POLES',
        value: '$faultyCount',
        icon: Icons.bolt_rounded,
        iconColor: _red,
        trailing: _pill(
          faultyCount == 0 ? 'Zero outages' : 'Dispatch required',
          faultyCount == 0 ? _mintSoft : _redSoft,
          faultyCount == 0 ? _teal : _red,
        ),
      ),
      _kpiCard(
        label: 'OPEN COMPLAINTS',
        value: '$totalOpenComplaints',
        icon: Icons.report_problem_outlined,
        iconColor: _red,
        trailing: const Text(
          'Linked to poles',
          style: TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
      _kpiCard(
        label: 'FLEET UPTIME',
        value: '$uptimePct%',
        icon: Icons.verified_outlined,
        iconColor: _teal,
        trailing: _pill('$activeCount active', _mintSoft, _teal),
      ),
      _kpiCard(
        label: 'WARDS MONITORED',
        value: '${wardEntries.length}',
        icon: Icons.apartment_rounded,
        iconColor: _indigo,
        trailing: Text(
          '${all.length} total poles',
          style: const TextStyle(fontSize: 12, color: _textMuted),
        ),
      ),
    ];

    final outageQueueCard = Container(
      padding: const EdgeInsets.all(18),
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
              const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 18, color: _red),
                  SizedBox(width: 8),
                  Text(
                    'Outage Dispatch Queue',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                ],
              ),
              _pill(
                '${faultyList.length} Faulty',
                faultyList.isEmpty ? _mintSoft : _redSoft,
                faultyList.isEmpty ? _teal : _red,
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Poles reporting active citizen faults or lamp outages requiring electrician dispatch.',
            style: TextStyle(fontSize: 12.5, color: _textMuted),
          ),
          const SizedBox(height: 16),
          if (faultyList.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              decoration: BoxDecoration(
                color: _mintRow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _tealSoft),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 38,
                    color: _teal,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'All Monitored Street Lights Operational',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${all.length} poles online at $uptimePct% uptime with 0 active outages.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12.5, color: _textSecondary),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => context.go('/poles'),
                        icon: const Icon(Icons.list_alt_rounded, size: 16),
                        label: const Text('Inspect Full Pole Console'),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => context.go('/complaints'),
                        icon: const Icon(Icons.support_agent_rounded, size: 16),
                        label: const Text('View Complaints Log'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _teal,
                          foregroundColor: Colors.white,
                          elevation: 0,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: faultyList.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, idx) {
                final p = faultyList[idx];
                final open = _openComplaintsCount(p);
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _canvas,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _redSoft),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  p.poleNumber ?? '#${p.id}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: _textPrimary,
                                  ),
                                ),
                                _pill(
                                  'Keypad ${p.keypadId ?? 'N/A'}',
                                  _indigoSoft,
                                  _indigo,
                                ),
                                _pill('$open Open Issue(s)', _redSoft, _red),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              p.landmarks.isNotEmpty
                                  ? p.landmarks.join(', ')
                                  : 'Location coordinates: ${p.latitude?.toStringAsFixed(4) ?? '—'}, ${p.longitude?.toStringAsFixed(4) ?? '—'}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: _textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        onPressed: () => _openSingleQrPopup(p),
                        icon: const Icon(Icons.qr_code_2_rounded, size: 15),
                        label: const Text('QR'),
                      ),
                      if (widget.onDispatchElectrician != null) ...[
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: () => widget.onDispatchElectrician!(p),
                          icon: const Icon(Icons.engineering_rounded, size: 15),
                          label: const Text('Dispatch'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _red,
                            foregroundColor: Colors.white,
                            elevation: 0,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );

    final wardHealthCard = Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ward-Wise Street Light Health',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Operational uptime and outage breakdown grouped by ward/area.',
            style: TextStyle(fontSize: 12, color: _textMuted),
          ),
          const SizedBox(height: 14),
          if (wardEntries.isEmpty)
            const Text(
              'No ward data available.',
              style: TextStyle(fontSize: 13, color: _textMuted),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: wardEntries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, idx) {
                final entry = wardEntries[idx];
                final s = entry.value;
                final pct = s.total == 0
                    ? 100
                    : ((s.active / s.total) * 100).round();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            entry.key,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          '${s.active}/${s.total} active • $pct%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: s.faulty > 0 ? _red : _teal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: s.total == 0 ? 1.0 : s.active / s.total,
                        minHeight: 7,
                        backgroundColor: _redSoft,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          s.faulty > 0 ? _red : _teal,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 900) {
              return Row(
                children: [
                  for (int i = 0; i < kpis.length; i++) ...[
                    Expanded(child: kpis[i]),
                    if (i < kpis.length - 1) const SizedBox(width: 12),
                  ],
                ],
              );
            }
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: kpis.map((c) => SizedBox(width: 240, child: c)).toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 980;
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: outageQueueCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 5, child: wardHealthCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                outageQueueCard,
                const SizedBox(height: 16),
                wardHealthCard,
              ],
            );
          },
        ),
      ],
    );
  }

  // ── VIEW 3: QR SHEETS & LIVE A4 STICKER STUDIO ───────────────────────────
  Widget _buildQrSheetsView({required List<PoleModel> filtered}) {
    final tpl = QrStickerTemplateStore.instance.current;
    final selectedPoles =
        filtered.where((p) => _checkedPoleIds.contains(p.id)).toList();

    final toolbar = Container(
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
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _pill(
                '${selectedPoles.length} of ${filtered.length} Poles Selected',
                _tealSoft,
                _teal,
              ),
              TextButton.icon(
                onPressed: () => setState(() {
                  _checkedPoleIds.addAll(filtered.map((p) => p.id));
                }),
                icon: const Icon(Icons.select_all_rounded, size: 16),
                label: const Text('Select All Filtered'),
              ),
              TextButton.icon(
                onPressed: () => setState(_checkedPoleIds.clear),
                icon: const Icon(Icons.deselect_rounded, size: 16),
                label: const Text('Clear'),
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => context.go('/settings/document-templates'),
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text('Customize Template'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _textPrimary,
                  side: const BorderSide(color: _border),
                ),
              ),
              OutlinedButton.icon(
                onPressed: selectedPoles.isEmpty
                    ? null
                    : () => _openQrSheetDialog(selectedPoles),
                icon: const Icon(Icons.preview_rounded, size: 16),
                label: const Text('Modal Preview'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _teal,
                  side: const BorderSide(color: _teal),
                ),
              ),
              ElevatedButton.icon(
                onPressed: selectedPoles.isEmpty
                    ? null
                    : () => _printA4Sheet(selectedPoles),
                icon: const Icon(Icons.print_rounded, size: 16),
                label: Text('Print A4 Sheet (${selectedPoles.length})'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  elevation: 0,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final selectorCard = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Batch Pole Selector',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Check poles to include on the printable A4 QR sticker sheet.',
            style: TextStyle(fontSize: 12, color: _textMuted),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No poles match the current filter.',
                style: TextStyle(fontSize: 13, color: _textMuted),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: _border),
              itemBuilder: (context, idx) {
                final p = filtered[idx];
                final checked = _checkedPoleIds.contains(p.id);
                return InkWell(
                  onTap: () => setState(() {
                    if (checked) {
                      _checkedPoleIds.remove(p.id);
                    } else {
                      _checkedPoleIds.add(p.id);
                    }
                  }),
                  child: Container(
                    color: checked ? _mintRow : Colors.transparent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Checkbox(
                          value: checked,
                          activeColor: _teal,
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _checkedPoleIds.add(p.id);
                            } else {
                              _checkedPoleIds.remove(p.id);
                            }
                          }),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    p.poleNumber ?? '#${p.id}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: _textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _pill(
                                    'Keypad ${p.keypadId ?? 'N/A'}',
                                    _indigoSoft,
                                    _indigo,
                                  ),
                                ],
                              ),
                              if (p.landmarks.isNotEmpty)
                                Text(
                                  p.landmarks.join(', '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: _textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Single Sticker & PNG Export',
                          onPressed: () => _openSingleQrPopup(p),
                          icon: const Icon(
                            Icons.qr_code_2_rounded,
                            size: 18,
                            color: _teal,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );

    final liveA4PreviewCard = Container(
      padding: const EdgeInsets.all(18),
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
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Live A4 Printable Sticker Sheet Preview',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Click any sticker below to export as high-resolution PNG.',
                    style: TextStyle(fontSize: 12, color: _textMuted),
                  ),
                ],
              ),
              _pill('${selectedPoles.length} Stickers', _indigoSoft, _indigo),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _border, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: selectedPoles.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Text(
                        'Select one or more poles on the left to preview A4 QR stickers.',
                        style: TextStyle(fontSize: 13, color: _textMuted),
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${widget.orgName} — Street Light QR Stickers',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary,
                            ),
                          ),
                          Text(
                            'A4 Sheet • ${selectedPoles.length} Stickers',
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: _textMuted,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 16, color: _border),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: selectedPoles.map((p) {
                          final poleNum = p.poleNumber ?? '#${p.id}';
                          final qrUrl =
                              'https://makkalkural.sengotics.com/public/report/${p.id}';
                          final accent = tpl.accentColor;
                          return InkWell(
                            onTap: () => _openSingleQrPopup(p),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              width: 168,
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: const Color(0xFFCBD5E1),
                                ),
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: tpl.backgroundColor,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: accent, width: 1.5),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      tpl.headerText,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: accent,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      tpl.subtextEn,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w600,
                                        color: _textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      tpl.subtextTa,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 8,
                                        color: _textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    QrImageView(
                                      data: qrUrl,
                                      size: 86,
                                      backgroundColor: tpl.backgroundColor,
                                      eyeStyle: QrEyeStyle(
                                        eyeShape: tpl.eyeShape == 'circle'
                                            ? QrEyeShape.circle
                                            : QrEyeShape.square,
                                        color: const Color(0xFF0F172A),
                                      ),
                                      dataModuleStyle: QrDataModuleStyle(
                                        dataModuleShape:
                                            tpl.dataShape == 'circle'
                                                ? QrDataModuleShape.circle
                                                : QrDataModuleShape.square,
                                        color: const Color(0xFF0F172A),
                                      ),
                                    ),
                                    if (tpl.showPoleBadge) ...[
                                      const SizedBox(height: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          'POLE NUMBER: $poleNum',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 8.5,
                                            fontWeight: FontWeight.w800,
                                            color: accent,
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (tpl.showHelpline) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        tpl.footerText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 8,
                                          color: _textMuted,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        toolbar,
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 980;
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: selectorCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 7, child: liveA4PreviewCard),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                selectorCard,
                const SizedBox(height: 16),
                liveA4PreviewCard,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildMapMarker(PoleModel p, int index, int? selectedId) {
    const offsets = [
      Offset(0.24, 0.22),
      Offset(0.50, 0.40),
      Offset(0.76, 0.20),
      Offset(0.70, 0.54),
      Offset(0.20, 0.50),
      Offset(0.45, 0.16),
      Offset(0.84, 0.38),
      Offset(0.35, 0.60),
      Offset(0.14, 0.34),
      Offset(0.62, 0.28),
      Offset(0.54, 0.58),
      Offset(0.82, 0.58),
    ];
    final pos = offsets[index % offsets.length];
    final faulty = _isFaulty(p);
    final isSelected = p.id == selectedId;
    final color = faulty ? _red : _teal;
    final label = faulty
        ? '${p.poleNumber ?? '#${p.id}'} • Faulty'
        : (p.poleNumber ?? '#${p.id}');

    return Align(
      alignment: Alignment(pos.dx * 2 - 1, pos.dy * 2 - 1),
      child: GestureDetector(
        onTap: () => setState(() => _selectedPoleId = p.id),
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
                label,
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

  Widget _detailBlock(String label, String value, {Color? valueColor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: _textMuted,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: valueColor ?? _textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _statusPillWithDot(bool faulty) {
    final bg = faulty ? _redSoft : _mintSoft;
    final fg = faulty ? _red : _teal;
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
            faulty ? 'Faulty' : 'Active',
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

class _TableHead extends StatelessWidget {
  final String text;
  const _TableHead(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: Color(0xFF64748B),
        letterSpacing: 0.3,
      ),
    );
  }
}

class _PoleGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0).withValues(alpha: 0.75)
      ..strokeWidth = 1.0;

    const step = 30.0;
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
      Offset(0, size.height * 0.45),
      Offset(size.width, size.height * 0.45),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.44, 0),
      Offset(size.width * 0.44, size.height),
      roadPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _QrStickerPopupDialog extends StatefulWidget {
  final PoleModel pole;

  const _QrStickerPopupDialog({required this.pole});

  @override
  State<_QrStickerPopupDialog> createState() => _QrStickerPopupDialogState();
}

class _QrStickerPopupDialogState extends State<_QrStickerPopupDialog> {
  static const _teal = Color(0xFF0F766E);
  static const _border = Color(0xFFE2E8F0);
  static const _textPrimary = Color(0xFF0F172A);
  static const _textSecondary = Color(0xFF475569);
  static const _textMuted = Color(0xFF64748B);

  final GlobalKey _stickerKey = GlobalKey();
  bool _exporting = false;
  late String _qrUrl;

  @override
  void initState() {
    super.initState();
    _qrUrl = 'https://makkalkural.sengotics.com/public/report/${widget.pole.id}';
    _loadQrUrl();
  }

  Future<void> _loadQrUrl() async {
    try {
      final res =
          await ApiClient.instance.get(ApiConfig.publicQrUrl(widget.pole.id));
      if (!mounted) return;
      if (res is Map && res['url'] != null) {
        setState(() {
          _qrUrl = res['url'].toString();
        });
      }
    } catch (_) {
      // Fallback URL already rendered instantly
    }
  }

  Future<void> _downloadPng() async {
    setState(() => _exporting = true);
    try {
      await Future.delayed(const Duration(milliseconds: 100));
      final boundary =
          _stickerKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw Exception('Sticker preview not ready');
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) throw Exception('Failed to encode PNG');
      final poleNum = widget.pole.poleNumber ?? 'pole-${widget.pole.id}';
      await saveBytes(
        bytes: byteData.buffer.asUint8List(),
        filename: 'sticker-$poleNum.png',
        contentType: 'image/png',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Downloaded sticker-$poleNum.png'),
            backgroundColor: _teal,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final poleNum = widget.pole.poleNumber ?? '#${widget.pole.id}';
    final tpl = QrStickerTemplateStore.instance.current;
    final accent = tpl.accentColor;

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'QR Sticker: Pole #$poleNum',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: _textMuted),
                    onPressed: () => Navigator.of(context).pop(),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              RepaintBoundary(
                key: _stickerKey,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 20,
                  ),
                  decoration: BoxDecoration(
                    color: tpl.backgroundColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: accent, width: 2),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tpl.headerText,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: accent,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tpl.subtextEn,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tpl.subtextTa,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11,
                          color: _textMuted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      QrImageView(
                        data: _qrUrl,
                        size: 145,
                        backgroundColor: tpl.backgroundColor,
                        eyeStyle: QrEyeStyle(
                          eyeShape: tpl.eyeShape == 'circle'
                              ? QrEyeShape.circle
                              : QrEyeShape.square,
                          color: const Color(0xFF0F172A),
                        ),
                        dataModuleStyle: QrDataModuleStyle(
                          dataModuleShape: tpl.dataShape == 'circle'
                              ? QrDataModuleShape.circle
                              : QrDataModuleShape.square,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      if (tpl.showPoleBadge) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'POLE NUMBER: $poleNum',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                      if (tpl.showHelpline) ...[
                        const SizedBox(height: 8),
                        Text(
                          tpl.footerText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _exporting ? null : _downloadPng,
                      icon: _exporting
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.download_rounded, size: 16),
                      label: const Text(
                        'Download PNG',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _teal,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 15),
                      label: const Text(
                        'Close',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _textPrimary,
                        side: const BorderSide(color: _border),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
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
}
