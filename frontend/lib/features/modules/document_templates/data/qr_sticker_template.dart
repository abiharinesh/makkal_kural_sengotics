import 'package:flutter/material.dart';
import 'package:makkal_kural/config/api_config.dart';
import 'package:makkal_kural/core/api/api_client.dart';

class QrStickerTemplate {
  final String headerText;
  final String subtextEn;
  final String subtextTa;
  final String footerText;
  final String accentColorHex;
  final String backgroundColorHex;
  final String eyeShape; // 'square' | 'circle'
  final String dataShape; // 'square' | 'circle'
  final bool showPoleBadge;
  final bool showHelpline;

  const QrStickerTemplate({
    this.headerText = 'MAKKAL KURAL LOCAL BODY',
    this.subtextEn = 'Scan to report street light fault',
    this.subtextTa = 'பழுதுபார்க்க ஸ்கேன் செய்யவும்',
    this.footerText = 'Helpline: +91 44 4761 4317',
    this.accentColorHex = '#0F766E',
    this.backgroundColorHex = '#FFFFFF',
    this.eyeShape = 'square',
    this.dataShape = 'square',
    this.showPoleBadge = true,
    this.showHelpline = true,
  });

  Color get accentColor => _parseHex(accentColorHex, const Color(0xFF0F766E));
  Color get backgroundColor =>
      _parseHex(backgroundColorHex, const Color(0xFFFFFFFF));

  static Color _parseHex(String hex, Color fallback) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final val = int.tryParse('FF$cleaned', radix: 16);
      if (val != null) return Color(val);
    }
    return fallback;
  }

  factory QrStickerTemplate.fromJson(Map<String, dynamic> json) {
    return QrStickerTemplate(
      headerText: json['header_text']?.toString() ?? 'MAKKAL KURAL LOCAL BODY',
      subtextEn:
          json['subtext_en']?.toString() ?? 'Scan to report street light fault',
      subtextTa:
          json['subtext_ta']?.toString() ?? 'பழுதுபார்க்க ஸ்கேன் செய்யவும்',
      footerText:
          json['footer_text']?.toString() ?? 'Helpline: +91 44 4761 4317',
      accentColorHex: json['accent_color']?.toString() ?? '#0F766E',
      backgroundColorHex: json['background_color']?.toString() ?? '#FFFFFF',
      eyeShape: json['eye_shape']?.toString() ?? 'square',
      dataShape: json['data_shape']?.toString() ?? 'square',
      showPoleBadge: json['show_pole_badge'] as bool? ?? true,
      showHelpline: json['show_helpline'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'header_text': headerText,
        'subtext_en': subtextEn,
        'subtext_ta': subtextTa,
        'footer_text': footerText,
        'accent_color': accentColorHex,
        'background_color': backgroundColorHex,
        'eye_shape': eyeShape,
        'data_shape': dataShape,
        'show_pole_badge': showPoleBadge,
        'show_helpline': showHelpline,
      };

  QrStickerTemplate copyWith({
    String? headerText,
    String? subtextEn,
    String? subtextTa,
    String? footerText,
    String? accentColorHex,
    String? backgroundColorHex,
    String? eyeShape,
    String? dataShape,
    bool? showPoleBadge,
    bool? showHelpline,
  }) {
    return QrStickerTemplate(
      headerText: headerText ?? this.headerText,
      subtextEn: subtextEn ?? this.subtextEn,
      subtextTa: subtextTa ?? this.subtextTa,
      footerText: footerText ?? this.footerText,
      accentColorHex: accentColorHex ?? this.accentColorHex,
      backgroundColorHex: backgroundColorHex ?? this.backgroundColorHex,
      eyeShape: eyeShape ?? this.eyeShape,
      dataShape: dataShape ?? this.dataShape,
      showPoleBadge: showPoleBadge ?? this.showPoleBadge,
      showHelpline: showHelpline ?? this.showHelpline,
    );
  }
}

class QrStickerTemplateStore {
  QrStickerTemplateStore._();
  static final QrStickerTemplateStore instance = QrStickerTemplateStore._();

  QrStickerTemplate _current = const QrStickerTemplate();
  QrStickerTemplate get current => _current;

  String _endpoint(bool isSuperAdmin) => isSuperAdmin
      ? '${ApiConfig.saDocumentTemplates}/qr-sticker'
      : '${ApiConfig.paDocumentTemplates}/qr-sticker';

  Future<QrStickerTemplate> refresh({required bool isSuperAdmin}) async {
    try {
      final data = await ApiClient.instance.get(
        _endpoint(isSuperAdmin),
        forceRefresh: true,
      );
      if (data is Map) {
        _current = QrStickerTemplate.fromJson(Map<String, dynamic>.from(data));
      }
    } catch (_) {
      // Keep current cached/default template on error
    }
    return _current;
  }

  Future<QrStickerTemplate> save(
    QrStickerTemplate template, {
    required bool isSuperAdmin,
  }) async {
    _current = template;
    final data = await ApiClient.instance.put(
      _endpoint(isSuperAdmin),
      data: template.toJson(),
    );
    if (data is Map) {
      _current = QrStickerTemplate.fromJson(Map<String, dynamic>.from(data));
    }
    return _current;
  }
}
