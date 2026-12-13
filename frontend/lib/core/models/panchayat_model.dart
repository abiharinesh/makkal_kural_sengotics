import 'package:equatable/equatable.dart';

class PanchayatModel extends Equatable {
  final int id;
  final String name;
  final String? branchCode;
  final double? centerLat;
  final double? centerLng;
  final String? voiceAgentNumber;
  final int polesCount;
  final int complaintsCount;
  final int usersCount;

  // Branding & Details fields
  final String? branchType;
  final String? district;
  final String? contactPhone;
  final String? contactEmail;
  final String? address;
  final String? softwareNameTa;
  final String? softwareNameEn;
  final String? softwareTaglineTa;
  final String? softwareTaglineEn;
  final String? logoUrl;
  final String? secondaryLogoUrl;
  final String? faviconUrl;
  final String? primaryColor;
  final String? secondaryColor;
  final String? welcomeAudioUrl;

  const PanchayatModel({
    required this.id,
    required this.name,
    this.branchCode,
    this.centerLat,
    this.centerLng,
    this.voiceAgentNumber,
    this.polesCount = 0,
    this.complaintsCount = 0,
    this.usersCount = 0,
    this.branchType,
    this.district,
    this.contactPhone,
    this.contactEmail,
    this.address,
    this.softwareNameTa,
    this.softwareNameEn,
    this.softwareTaglineTa,
    this.softwareTaglineEn,
    this.logoUrl,
    this.secondaryLogoUrl,
    this.faviconUrl,
    this.primaryColor,
    this.secondaryColor,
    this.welcomeAudioUrl,
  });

  factory PanchayatModel.fromJson(Map<String, dynamic> json) {
    final count = json['_count'] as Map<String, dynamic>?;
    return PanchayatModel(
      id: json['id'] as int,
      name: json['name'] as String,
      branchCode: (json['branch_code'] ?? json['code']) as String?,
      centerLat: (json['center_lat'] as num?)?.toDouble(),
      centerLng: (json['center_lng'] as num?)?.toDouble(),
      voiceAgentNumber: (json['voice_agent_number'] ?? json['ivr_number']) as String?,
      polesCount: count?['electric_poles'] as int? ?? 0,
      complaintsCount: count?['complaints'] as int? ?? 0,
      usersCount: count?['users'] as int? ?? 0,
      branchType: json['branch_type'] as String?,
      district: json['district'] as String?,
      contactPhone: json['contact_phone'] as String?,
      contactEmail: json['contact_email'] as String?,
      address: json['address'] as String?,
      softwareNameTa: json['software_name_ta'] as String?,
      softwareNameEn: json['software_name_en'] as String?,
      softwareTaglineTa: json['software_tagline_ta'] as String?,
      softwareTaglineEn: json['software_tagline_en'] as String?,
      logoUrl: json['logo_url'] as String?,
      secondaryLogoUrl: json['secondary_logo_url'] as String?,
      faviconUrl: json['favicon_url'] as String?,
      primaryColor: json['primary_color'] as String?,
      secondaryColor: json['secondary_color'] as String?,
      welcomeAudioUrl: json['welcome_audio_url'] as String?,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        branchCode,
        voiceAgentNumber,
        branchType,
        district,
        contactPhone,
        contactEmail,
        address,
        softwareNameTa,
        softwareNameEn
      ];
}
