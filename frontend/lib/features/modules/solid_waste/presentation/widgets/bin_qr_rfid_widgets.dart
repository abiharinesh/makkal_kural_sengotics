import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:makkal_kural/core/download/a4_qr_print.dart';
import 'package:makkal_kural/features/modules/document_templates/data/qr_sticker_template.dart';
import 'package:makkal_kural/features/modules/solid_waste/data/models/solid_waste_models.dart';
import 'package:makkal_kural/features/modules/solid_waste/data/solid_waste_repository.dart';

const Color _kCanvas = Color(0xFFF8FAFC);
const Color _kBorder = Color(0xFFE2E8F0);
const Color _kTeal = Color(0xFF0F766E);
const Color _kTealSoft = Color(0xFFCCFBF1);
const Color _kIndigo = Color(0xFF4F46E5);
const Color _kIndigoSoft = Color(0xFFE0E7FF);
const Color _kInk = Color(0xFF0F172A);
const Color _kMuted = Color(0xFF64748B);
const Color _kRed = Color(0xFFDC2626);
const Color _kRedSoft = Color(0xFFFEE2E2);

/// Compact square QR icon button used on Solid Waste bin list items.
class BinQrIconButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String tooltip;

  const BinQrIconButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'View QR & RFID Tag',
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDFA),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF99F6E4)),
          ),
          child: const Icon(
            Icons.qr_code_2_rounded,
            size: 18,
            color: _kTeal,
          ),
        ),
      ),
    );
  }
}

/// Prints one or many Waste Bin QR + RFID stickers as a crisp A4 sheet.
Future<void> printBinQrRfidA4Sheet(
  List<WasteBin> bins, {
  String orgName = 'Coimbatore Municipal Corporation',
}) async {
  if (bins.isEmpty) return;
  final tpl = QrStickerTemplateStore.instance.current;
  final accentHex =
      '#${tpl.accentColor.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';
  final bgHex =
      '#${tpl.backgroundColor.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';

  final cardsHtml = StringBuffer();
  for (final b in bins) {
    final painter = QrPainter(
      data: b.qrPayloadUrl,
      version: QrVersions.auto,
      gapless: true,
      eyeStyle: QrEyeStyle(
        eyeShape:
            tpl.eyeShape == 'circle' ? QrEyeShape.circle : QrEyeShape.square,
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
    final b64 =
        imgBytes != null ? base64Encode(imgBytes.buffer.asUint8List()) : '';
    final rfidText = b.rfidTagUid?.isNotEmpty == true
        ? b.rfidTagUid!
        : 'UNPAIRED RFID';
    final place = b.placeLabel;

    cardsHtml.writeln('''
      <div class="cut-cell">
        <div class="sticker">
          <div class="hdr">${tpl.headerText} • SOLID WASTE</div>
          <div class="sub">Scan QR or Tap RFID at Clearance</div>
          <div class="subta">${b.binType.toUpperCase()} • ${b.capacityLitres}L</div>
          <img class="qr" src="data:image/png;base64,$b64" />
          <div class="badge">BIN: ${b.binCode}</div>
          <div class="rfid">RFID: $rfidText</div>
          <div class="footer">$place</div>
        </div>
      </div>
    ''');
  }

  final isSingle = bins.length == 1;
  final gridCols = bins.length == 1
      ? 'minmax(0, 95mm)'
      : bins.length == 2
          ? 'repeat(2, minmax(0, 82mm))'
          : 'repeat(3, 1fr)';

  final html = '''<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8" />
<title>Makkal Kural Waste Bin QR &amp; RFID Sticker Sheet</title>
<style>
  @page { size: A4 portrait; margin: 0; }
  * { box-sizing: border-box; -webkit-print-color-adjust: exact; print-color-adjust: exact; }
  body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Arial, sans-serif; margin: 0; padding: 0; background: #fff; color: #0F172A; }
  .a4-sheet { width: 210mm; min-height: 297mm; padding: 12mm; margin: 0 auto; }
  .sheet-bar { display: flex; justify-content: space-between; align-items: center; border-bottom: 1.5px solid #CBD5E1; padding-bottom: 6px; margin-bottom: 10mm; font-size: 11px; color: #475569; }
  .sheet-title { font-weight: 800; color: #0F172A; font-size: 13px; }
  .grid { display: grid; grid-template-columns: $gridCols; gap: 6mm; justify-content: center; }
  .cut-cell { border: 1px dashed #CBD5E1; border-radius: 6px; padding: 2.5mm; break-inside: avoid; }
  .sticker { border: 2px solid $accentHex; border-radius: 10px; background: $bgHex; padding: ${isSingle ? '8mm 6mm' : '4mm 3mm'}; text-align: center; display: flex; flex-direction: column; align-items: center; }
  .hdr { font-size: ${isSingle ? '13px' : '10px'}; font-weight: 800; color: $accentHex; letter-spacing: 0.4px; }
  .sub { font-size: ${isSingle ? '11.5px' : '9px'}; color: #334155; margin-top: 3px; font-weight: 600; }
  .subta { font-size: ${isSingle ? '10.5px' : '8.5px'}; color: #64748B; margin-top: 2px; }
  .qr { width: ${isSingle ? '50mm' : '32mm'}; height: ${isSingle ? '50mm' : '32mm'}; margin: 3.5mm auto; display: block; }
  .badge { display: inline-block; background: #CCFBF1; color: $accentHex; font-size: ${isSingle ? '12px' : '9.5px'}; font-weight: 800; padding: 3px 10px; border-radius: 999px; }
  .rfid { display: inline-block; background: #E0E7FF; color: #4F46E5; font-size: ${isSingle ? '10.5px' : '8.5px'}; font-weight: 700; padding: 2px 8px; border-radius: 999px; margin-top: 4px; font-family: monospace; }
  .footer { font-size: ${isSingle ? '11px' : '8.5px'}; color: #475569; margin-top: 5px; font-weight: 600; }
</style>
</head>
<body>
  <div class="a4-sheet">
    <div class="sheet-bar">
      <span class="sheet-title">$orgName — Smart Bin QR &amp; RFID Stickers</span>
      <span>${bins.length} ${bins.length == 1 ? 'Bin' : 'Bins'} • A4 Print Sheet</span>
    </div>
    <div class="grid">${cardsHtml.toString()}</div>
  </div>
</body>
</html>''';

  await printHtmlDocument(html);
}

/// Instant popup showing the scannable QR code sticker + paired RFID details,
/// with actions to edit the RFID transponder, record an RFID scan, or print A4.
Future<void> showBinQrRfidPopup(
  BuildContext context, {
  required WasteBin bin,
  required SolidWasteRepository repo,
  required VoidCallback onChanged,
}) async {
  final tpl = QrStickerTemplateStore.instance.current;
  final accent = tpl.accentColor;

  await showDialog<void>(
    context: context,
    builder: (ctx) => _BinQrRfidDialog(
      bin: bin,
      repo: repo,
      accent: accent,
      tpl: tpl,
      onChanged: onChanged,
    ),
  );
}

class _BinQrRfidDialog extends StatefulWidget {
  final WasteBin bin;
  final SolidWasteRepository repo;
  final Color accent;
  final QrStickerTemplate tpl;
  final VoidCallback onChanged;

  const _BinQrRfidDialog({
    required this.bin,
    required this.repo,
    required this.accent,
    required this.tpl,
    required this.onChanged,
  });

  @override
  State<_BinQrRfidDialog> createState() => _BinQrRfidDialogState();
}

class _BinQrRfidDialogState extends State<_BinQrRfidDialog> {
  late WasteBin _bin;
  bool _editingRfid = false;
  bool _busy = false;
  late TextEditingController _rfidCtrl;
  late TextEditingController _nfcCtrl;
  late String _protocol;

  @override
  void initState() {
    super.initState();
    _bin = widget.bin;
    _rfidCtrl = TextEditingController(text: _bin.rfidTagUid ?? '');
    _nfcCtrl = TextEditingController(text: _bin.nfcTagId ?? '');
    _protocol = _bin.tagProtocol ?? 'QR+RFID';
  }

  @override
  void dispose() {
    _rfidCtrl.dispose();
    _nfcCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveRfidTags() async {
    setState(() => _busy = true);
    try {
      final updated = await widget.repo.updateBin(_bin.id, {
        'rfid_tag_uid': _rfidCtrl.text.trim(),
        'nfc_tag_id': _nfcCtrl.text.trim(),
        'tag_protocol': _protocol,
      });
      if (!mounted) return;
      setState(() {
        _bin = updated;
        _editingRfid = false;
        _busy = false;
      });
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Updated QR & RFID transponder for ${_bin.binCode}.'),
          backgroundColor: _kTeal,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update RFID tag: $e'),
          backgroundColor: _kRed,
        ),
      );
    }
  }

  Future<void> _triggerRfidClearanceScan() async {
    final tagUid = (_bin.rfidTagUid?.isNotEmpty == true)
        ? _bin.rfidTagUid!
        : _bin.binCode;
    setState(() => _busy = true);
    try {
      await widget.repo.submitTagScan(
        tagUid: tagUid,
        scanMethod: _bin.hasRfidTag ? 'RFID' : 'QR',
        emptied: true,
        remarks: 'Verified via QR & RFID popup (${_bin.binCode})',
      );
      if (!mounted) return;
      widget.onChanged();
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'RFID scan logged for ${_bin.binCode} ($tagUid) • Marked Emptied (0%).',
          ),
          backgroundColor: _kTeal,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('RFID scan failed: $e'),
          backgroundColor: _kRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('dd MMM, hh:mm a');
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: _kTealSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.qr_code_2_rounded,
                        size: 18,
                        color: _kTeal,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_bin.binCode} • QR & RFID Sticker',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _kInk,
                            ),
                          ),
                          Text(
                            _bin.placeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: _kMuted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: _kMuted),
                      onPressed: () => Navigator.of(context).pop(),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 18,
                  ),
                  decoration: BoxDecoration(
                    color: widget.tpl.backgroundColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: widget.accent, width: 2),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${widget.tpl.headerText} • SOLID WASTE',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: widget.accent,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Scan QR or Tap UHF RFID for Clearance & Fill Log',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _kMuted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      QrImageView(
                        data: _bin.qrPayloadUrl,
                        size: 145,
                        backgroundColor: widget.tpl.backgroundColor,
                        eyeStyle: QrEyeStyle(
                          eyeShape: widget.tpl.eyeShape == 'circle'
                              ? QrEyeShape.circle
                              : QrEyeShape.square,
                          color: _kInk,
                        ),
                        dataModuleStyle: QrDataModuleStyle(
                          dataModuleShape: widget.tpl.dataShape == 'circle'
                              ? QrDataModuleShape.circle
                              : QrDataModuleShape.square,
                          color: _kInk,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: widget.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'BIN: ${_bin.binCode}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: widget.accent,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _kIndigoSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'RFID: ${_bin.rfidTagUid ?? 'Unpaired'}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _kIndigo,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _kCanvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _kBorder),
                  ),
                  child: _editingRfid
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _rfidCtrl,
                              decoration: const InputDecoration(
                                labelText: 'UHF RFID Transponder UID',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _nfcCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Optional NFC Chip UID',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              initialValue: const [
                                'QR+RFID',
                                'QR+NFC+UHF-RFID',
                                'UHF-RFID',
                                'HF-NFC',
                                'QR',
                              ].contains(_protocol)
                                  ? _protocol
                                  : 'QR+RFID',
                              decoration: const InputDecoration(
                                labelText: 'Tag Protocol',
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                              items: const [
                                'QR+RFID',
                                'QR+NFC+UHF-RFID',
                                'UHF-RFID',
                                'HF-NFC',
                                'QR',
                              ]
                                  .map(
                                    (p) => DropdownMenuItem(
                                      value: p,
                                      child: Text(p),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) setState(() => _protocol = v);
                              },
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => setState(() => _editingRfid = false),
                                  child: const Text('Cancel'),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  onPressed: _busy ? null : _saveRfidTags,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _kTeal,
                                    foregroundColor: Colors.white,
                                  ),
                                  child: const Text('Save RFID'),
                                ),
                              ],
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.nfc_rounded,
                                  size: 16,
                                  color: _kIndigo,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Protocol: ${_bin.tagProtocol ?? 'QR+RFID'} • Scans: ${_bin.rfidScanCount}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _kInk,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _editingRfid = true),
                                  child: const Text('Pair / Edit RFID'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'RFID UID: ${_bin.rfidTagUid ?? '—'}\n'
                                    'Last Scan: ${_bin.lastRfidScanAt != null ? df.format(_bin.lastRfidScanAt!.toLocal()) : 'Never'}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: _kMuted,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Copy QR URL & RFID UID',
                                  onPressed: () {
                                    Clipboard.setData(
                                      ClipboardData(
                                        text:
                                            '${_bin.binCode} | RFID: ${_bin.rfidTagUid ?? ''} | QR: ${_bin.qrPayloadUrl}',
                                      ),
                                    );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Copied QR & RFID identifiers.',
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 16,
                                    color: _kMuted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => printBinQrRfidA4Sheet([_bin]),
                        icon: const Icon(Icons.print_outlined, size: 16),
                        label: const Text('Print A4 Sticker'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _kInk,
                          side: const BorderSide(color: _kBorder),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _busy ? null : _triggerRfidClearanceScan,
                        icon: const Icon(Icons.sensors_rounded, size: 16),
                        label: Text(
                          _busy ? 'Scanning...' : 'Verify RFID Clear',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kTeal,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dedicated QR & RFID Tag Registry + Live Hopper/Handheld RFID Scan Console.
class BinQrRfidPanel extends StatefulWidget {
  final List<WasteBin> bins;
  final SolidWasteRepository repo;
  final VoidCallback onChanged;

  const BinQrRfidPanel({
    super.key,
    required this.bins,
    required this.repo,
    required this.onChanged,
  });

  @override
  State<BinQrRfidPanel> createState() => _BinQrRfidPanelState();
}

class _BinQrRfidPanelState extends State<BinQrRfidPanel> {
  final Set<int> _selectedIds = <int>{};
  final _scanTagCtrl = TextEditingController();
  final _fillCtrl = TextEditingController(text: '0');
  final _remarksCtrl = TextEditingController();
  String _scanMethod = 'RFID';
  bool _emptied = true;
  bool _scanning = false;
  WasteBinDetail? _inspectedDetail;

  @override
  void initState() {
    super.initState();
    if (widget.bins.isNotEmpty) {
      final first = widget.bins.first;
      _scanTagCtrl.text = first.rfidTagUid ?? first.binCode;
      _loadBinDetail(first.id);
    }
  }

  @override
  void dispose() {
    _scanTagCtrl.dispose();
    _fillCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBinDetail(int binId) async {
    try {
      final detail = await widget.repo.getBin(binId, forceRefresh: true);
      if (!mounted) return;
      setState(() => _inspectedDetail = detail);
    } catch (_) {}
  }

  Future<void> _lookupTag() async {
    final tag = _scanTagCtrl.text.trim();
    if (tag.isEmpty) return;
    setState(() => _scanning = true);
    try {
      final detail = await widget.repo.lookupByTag(tag);
      if (!mounted) return;
      setState(() {
        _inspectedDetail = detail;
        _scanning = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _scanning = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tag lookup failed: $e'), backgroundColor: _kRed),
      );
    }
  }

  Future<void> _submitScan() async {
    final tag = _scanTagCtrl.text.trim();
    if (tag.isEmpty) return;
    setState(() => _scanning = true);
    try {
      final res = await widget.repo.submitTagScan(
        tagUid: tag,
        scanMethod: _scanMethod,
        emptied: _emptied,
        fillPct: _emptied ? 0 : (int.tryParse(_fillCtrl.text.trim()) ?? 0),
        remarks: _remarksCtrl.text.trim(),
      );
      if (!mounted) return;
      final binMap = res['bin'];
      final binId = binMap is Map ? (binMap['id'] as num?)?.toInt() : null;
      setState(() => _scanning = false);
      widget.onChanged();
      if (binId != null) {
        _loadBinDetail(binId);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$_scanMethod scan recorded for tag "$tag".'),
          backgroundColor: _kTeal,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _scanning = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to record scan: $e'),
          backgroundColor: _kRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bins = widget.bins;
    final selectedBins = bins
        .where((b) => _selectedIds.contains(b.id))
        .toList();
    final df = DateFormat('dd MMM, hh:mm a');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 980;
          final registry = _buildTagRegistryCard(bins, selectedBins, df);
          final scanner = _buildRfidScannerCard(bins, df);

          if (!wide) {
            return Column(
              children: [
                registry,
                const SizedBox(height: 16),
                scanner,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: registry),
              const SizedBox(width: 16),
              Expanded(flex: 4, child: scanner),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTagRegistryCard(
    List<WasteBin> bins,
    List<WasteBin> selectedBins,
    DateFormat df,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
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
              spacing: 10,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'QR & RFID Smart Bin Registry',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                    Text(
                      '${bins.where((b) => b.hasRfidTag).length} of ${bins.length} bins paired with RFID & QR stickers',
                      style: const TextStyle(fontSize: 12, color: _kMuted),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: selectedBins.isEmpty
                      ? () => printBinQrRfidA4Sheet(bins)
                      : () => printBinQrRfidA4Sheet(selectedBins),
                  icon: const Icon(Icons.print_rounded, size: 16),
                  label: Text(
                    selectedBins.isEmpty
                        ? 'Print All A4 Stickers (${bins.length})'
                        : 'Print Selected A4 (${selectedBins.length})',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kTeal,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _kBorder),
          Container(
            color: _kCanvas,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Checkbox(
                    value: bins.isNotEmpty && _selectedIds.length == bins.length,
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedIds.addAll(bins.map((b) => b.id));
                        } else {
                          _selectedIds.clear();
                        }
                      });
                    },
                  ),
                ),
                const Expanded(
                  flex: 2,
                  child: Text(
                    'BIN & WARD',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: _kMuted,
                    ),
                  ),
                ),
                const Expanded(
                  flex: 2,
                  child: Text(
                    'RFID TAG UID',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: _kMuted,
                    ),
                  ),
                ),
                const Expanded(
                  flex: 2,
                  child: Text(
                    'SCAN STATS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: _kMuted,
                    ),
                  ),
                ),
                const SizedBox(
                  width: 112,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'QR / RFID',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: _kMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _kBorder),
          ...bins.map((b) {
            final checked = _selectedIds.contains(b.id);
            return InkWell(
              onTap: () {
                _scanTagCtrl.text = b.rfidTagUid ?? b.binCode;
                _loadBinDetail(b.id);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: _kBorder, width: 0.7),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 32,
                      child: Checkbox(
                        value: checked,
                        onChanged: (v) {
                          setState(() {
                            if (v == true) {
                              _selectedIds.add(b.id);
                            } else {
                              _selectedIds.remove(b.id);
                            }
                          });
                        },
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            b.binCode,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _kInk,
                            ),
                          ),
                          Text(
                            b.placeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: _kMuted),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: b.hasRfidTag ? _kIndigoSoft : _kRedSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          b.rfidTagUid ?? 'Unpaired',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: b.hasRfidTag ? _kIndigo : _kRed,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${b.rfidScanCount} scans',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _kInk,
                            ),
                          ),
                          Text(
                            b.lastRfidScanAt != null
                                ? df.format(b.lastRfidScanAt!.toLocal())
                                : 'No scans',
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: _kMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 112,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          BinQrIconButton(
                            onPressed: () => showBinQrRfidPopup(
                              context,
                              bin: b,
                              repo: widget.repo,
                              onChanged: () {
                                widget.onChanged();
                                _loadBinDetail(b.id);
                              },
                            ),
                          ),
                          const SizedBox(width: 6),
                          OutlinedButton(
                            onPressed: () {
                              _scanTagCtrl.text = b.rfidTagUid ?? b.binCode;
                              _loadBinDetail(b.id);
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _kTeal,
                              side: const BorderSide(color: _kBorder),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 5,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Scan',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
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

  Widget _buildRfidScannerCard(List<WasteBin> bins, DateFormat df) {
    final detail = _inspectedDetail;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: _kIndigoSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.sensors_rounded,
                  size: 18,
                  color: _kIndigo,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RFID & QR Field Verification Terminal',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _kInk,
                      ),
                    ),
                    Text(
                      'Scan UHF RFID UID, QR payload, or bin code to verify clearance',
                      style: TextStyle(fontSize: 11.5, color: _kMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _scanTagCtrl,
                  decoration: const InputDecoration(
                    labelText: 'RFID UID / QR Code / Bin Code',
                    hintText: 'e.g. RFID-CBE-000104',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _scanning ? null : _lookupTag,
                child: const Text('Lookup'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: bins.take(4).map((b) {
              final tag = b.rfidTagUid ?? b.binCode;
              return ActionChip(
                label: Text(
                  tag,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                ),
                onPressed: () {
                  _scanTagCtrl.text = tag;
                  _lookupTag();
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _scanMethod,
                  decoration: const InputDecoration(
                    labelText: 'Reader Mode',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'RFID', child: Text('UHF RFID')),
                    DropdownMenuItem(value: 'QR', child: Text('QR Camera')),
                    DropdownMenuItem(value: 'NFC', child: Text('NFC Tap')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _scanMethod = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _fillCtrl,
                  enabled: !_emptied,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Fill % (if not emptied)',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: _emptied,
            activeTrackColor: _kTeal,
            title: const Text(
              'Bin Cleared / Emptied on Scan (0%)',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            onChanged: (v) => setState(() {
              _emptied = v;
              if (v) _fillCtrl.text = '0';
            }),
          ),
          TextField(
            controller: _remarksCtrl,
            decoration: const InputDecoration(
              labelText: 'Vehicle / Operator Note (optional)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _scanning ? null : _submitScan,
              icon: const Icon(Icons.verified_rounded, size: 17),
              label: Text(
                _scanning ? 'Recording Scan...' : 'Record RFID / QR Scan',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kTeal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
              ),
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 16),
            const Divider(height: 1, color: _kBorder),
            const SizedBox(height: 12),
            Text(
              'RECENT SCAN LOG — ${detail.bin.binCode}',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: _kMuted,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 8),
            if (detail.readings.isEmpty)
              const Text(
                'No scan events logged yet.',
                style: TextStyle(fontSize: 12, color: _kMuted),
              )
            else
              ...detail.readings.take(5).map(
                (r) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: r.scanMethod == 'RFID'
                              ? _kIndigoSoft
                              : _kTealSoft,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          r.scanMethod,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: r.scanMethod == 'RFID' ? _kIndigo : _kTeal,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          r.emptied
                              ? 'Cleared (0%) ${r.scannedTagUid != null ? '• ${r.scannedTagUid}' : ''}'
                              : '${r.fillPct}% fill ${r.scannedTagUid != null ? '• ${r.scannedTagUid}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: _kInk),
                        ),
                      ),
                      Text(
                        r.recordedAt != null
                            ? df.format(r.recordedAt!.toLocal())
                            : '-',
                        style: const TextStyle(fontSize: 10.5, color: _kMuted),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
