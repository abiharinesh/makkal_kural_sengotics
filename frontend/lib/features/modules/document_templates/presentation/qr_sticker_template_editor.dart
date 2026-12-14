import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:makkal_kural/features/modules/document_templates/data/qr_sticker_template.dart';

class QrStickerTemplateEditor extends StatefulWidget {
  final QrStickerTemplate initialTemplate;
  final ValueChanged<QrStickerTemplate> onChanged;
  final VoidCallback onSave;
  final bool saving;

  const QrStickerTemplateEditor({
    super.key,
    required this.initialTemplate,
    required this.onChanged,
    required this.onSave,
    required this.saving,
  });

  @override
  State<QrStickerTemplateEditor> createState() =>
      _QrStickerTemplateEditorState();
}

class _QrStickerTemplateEditorState extends State<QrStickerTemplateEditor> {
  static const _canvas = Color(0xFFF8FAFC);
  static const _surface = Color(0xFFFFFFFF);
  static const _border = Color(0xFFE2E8F0);
  static const _textPrimary = Color(0xFF0F172A);
  static const _textSecondary = Color(0xFF475569);
  static const _textMuted = Color(0xFF64748B);

  late QrStickerTemplate _tpl;
  late final TextEditingController _headerCtrl;
  late final TextEditingController _subEnCtrl;
  late final TextEditingController _subTaCtrl;
  late final TextEditingController _footerCtrl;

  static const _accentSwatches = [
    ('#0F766E', 'Civic Teal'),
    ('#4F46E5', 'Indigo'),
    ('#0F172A', 'Slate Dark'),
    ('#DC2626', 'Alert Red'),
  ];

  @override
  void initState() {
    super.initState();
    _tpl = widget.initialTemplate;
    _headerCtrl = TextEditingController(text: _tpl.headerText);
    _subEnCtrl = TextEditingController(text: _tpl.subtextEn);
    _subTaCtrl = TextEditingController(text: _tpl.subtextTa);
    _footerCtrl = TextEditingController(text: _tpl.footerText);
  }

  @override
  void dispose() {
    _headerCtrl.dispose();
    _subEnCtrl.dispose();
    _subTaCtrl.dispose();
    _footerCtrl.dispose();
    super.dispose();
  }

  void _update(QrStickerTemplate next) {
    setState(() => _tpl = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 820;
        final formPane = _buildFormPane();
        final previewPane = _buildPreviewPane();
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 5, child: formPane),
              const SizedBox(width: 16),
              Expanded(flex: 5, child: previewPane),
            ],
          );
        }
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              formPane,
              const SizedBox(height: 16),
              previewPane,
            ],
          ),
        );
      },
    );
  }

  Widget _buildFormPane() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'QR Sticker Template Settings',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Saved settings apply automatically to Street Lights QR popups and A4 printable sticker sheets.',
              style: TextStyle(fontSize: 12.5, color: _textMuted),
            ),
            const SizedBox(height: 16),
            _fieldLabel('Header Title'),
            TextField(
              controller: _headerCtrl,
              onChanged: (v) => _update(_tpl.copyWith(headerText: v)),
              decoration: _inputDeco('MAKKAL KURAL LOCAL BODY'),
            ),
            const SizedBox(height: 12),
            _fieldLabel('Scan Instruction (English)'),
            TextField(
              controller: _subEnCtrl,
              onChanged: (v) => _update(_tpl.copyWith(subtextEn: v)),
              decoration: _inputDeco('Scan to report street light fault'),
            ),
            const SizedBox(height: 12),
            _fieldLabel('Scan Instruction (Tamil)'),
            TextField(
              controller: _subTaCtrl,
              onChanged: (v) => _update(_tpl.copyWith(subtextTa: v)),
              decoration: _inputDeco('பழுதுபார்க்க ஸ்கேன் செய்யவும்'),
            ),
            const SizedBox(height: 12),
            _fieldLabel('Helpline / Footer Text'),
            TextField(
              controller: _footerCtrl,
              onChanged: (v) => _update(_tpl.copyWith(footerText: v)),
              decoration: _inputDeco('Helpline: +91 44 4761 4317'),
            ),
            const SizedBox(height: 16),
            _fieldLabel('Accent & Border Color'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _accentSwatches.map((pair) {
                final hex = pair.$1;
                final label = pair.$2;
                final active =
                    _tpl.accentColorHex.toUpperCase() == hex.toUpperCase();
                final c = Color(
                  int.parse('FF${hex.replaceAll('#', '')}', radix: 16),
                );
                return InkWell(
                  onTap: () => _update(_tpl.copyWith(accentColorHex: hex)),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: active ? c.withValues(alpha: 0.1) : _canvas,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: active ? c : _border,
                        width: active ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: active ? c : _textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel('QR Eye Style'),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'square', label: Text('Square')),
                          ButtonSegment(value: 'circle', label: Text('Circle')),
                        ],
                        selected: {_tpl.eyeShape},
                        onSelectionChanged: (s) =>
                            _update(_tpl.copyWith(eyeShape: s.first)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel('QR Dot Style'),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'square', label: Text('Square')),
                          ButtonSegment(value: 'circle', label: Text('Dots')),
                        ],
                        selected: {_tpl.dataShape},
                        onSelectionChanged: (s) =>
                            _update(_tpl.copyWith(dataShape: s.first)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Show Pole Number Badge',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              value: _tpl.showPoleBadge,
              activeTrackColor: _tpl.accentColor,
              onChanged: (v) => _update(_tpl.copyWith(showPoleBadge: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Show Helpline Footer',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              value: _tpl.showHelpline,
              activeTrackColor: _tpl.accentColor,
              onChanged: (v) => _update(_tpl.copyWith(showHelpline: v)),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: widget.saving ? null : widget.onSave,
                icon: widget.saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined, size: 18),
                label: const Text(
                  'Save QR Sticker Template',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _tpl.accentColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewPane() {
    final accent = _tpl.accentColor;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _canvas,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 310),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            decoration: BoxDecoration(
              color: _tpl.backgroundColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accent, width: 2.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _tpl.headerText.isEmpty
                      ? 'MAKKAL KURAL LOCAL BODY'
                      : _tpl.headerText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: accent,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _tpl.subtextEn,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _tpl.subtextTa,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11.5, color: _textMuted),
                ),
                const SizedBox(height: 16),
                QrImageView(
                  data: 'https://makkalkural.sengotics.com/public/report/sample',
                  size: 160,
                  backgroundColor: _tpl.backgroundColor,
                  eyeStyle: QrEyeStyle(
                    eyeShape: _tpl.eyeShape == 'circle'
                        ? QrEyeShape.circle
                        : QrEyeShape.square,
                    color: const Color(0xFF0F172A),
                  ),
                  dataModuleStyle: QrDataModuleStyle(
                    dataModuleShape: _tpl.dataShape == 'circle'
                        ? QrDataModuleShape.circle
                        : QrDataModuleShape.square,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                if (_tpl.showPoleBadge) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'POLE NUMBER: CBE-102',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                ],
                if (_tpl.showHelpline) ...[
                  const SizedBox(height: 8),
                  Text(
                    _tpl.footerText,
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
      ),
    );
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: _textSecondary,
        ),
      ),
    );
  }

  InputDecoration _inputDeco(String hint) {
    return InputDecoration(
      isDense: true,
      hintText: hint,
      filled: true,
      fillColor: _canvas,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _border),
      ),
    );
  }
}
