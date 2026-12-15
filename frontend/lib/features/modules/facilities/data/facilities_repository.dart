import 'package:makkal_kural/core/api/api_client.dart';

/// Supported asset_type_code values for Public Facilities & Assets.
class FacilityTypes {
  FacilityTypes._();

  static const String publicPark = 'public_park';
  static const String busStand = 'bus_stand';
  static const String parkingLot = 'parking_lot';
  static const String governmentOffice = 'government_office';
  static const String communityHall = 'community_hall';
  static const String publicMarket = 'public_market';
  static const String drinkingWaterPoint = 'drinking_water_point';
  static const String publicToilet = 'public_toilet';

  static const List<String> allCodes = [
    publicPark,
    busStand,
    parkingLot,
    governmentOffice,
    communityHall,
    publicMarket,
    drinkingWaterPoint,
    publicToilet,
  ];

  static const List<String> facilityCodes = [
    publicPark,
    busStand,
    parkingLot,
    governmentOffice,
    communityHall,
    publicMarket,
  ];

  static const List<String> amenityCodes = [
    drinkingWaterPoint,
    publicToilet,
  ];

  static String get allCsv => facilityCodes.join(',');
  static String get allAssetsCsv => allCodes.join(',');
  static String get amenitiesCsv => amenityCodes.join(',');

  static String labelOf(String code) {
    switch (code) {
      case publicPark:
        return 'Public Park';
      case busStand:
        return 'Bus Stand';
      case parkingLot:
        return 'Parking Bay';
      case governmentOffice:
        return 'Govt Office';
      case communityHall:
        return 'Community Hall';
      case publicMarket:
        return 'Public Market';
      case drinkingWaterPoint:
        return 'Drinking Water Point';
      case publicToilet:
        return 'Public Toilet';
      default:
        return code;
    }
  }
}

class PublicFacility {
  final int id;
  final int? orgUnitId;
  final String assetTypeCode;
  final String? assetCode;
  final String name;
  final String? address;
  final double? latitude;
  final double? longitude;
  final int conditionRating;
  final bool isOperational;
  final Map<String, dynamic> customData;
  final String? notes;
  final String? manufacturer;
  final String? modelNumber;
  final String? serialNumber;
  final DateTime? installedAt;
  final DateTime? decommissionedAt;
  final DateTime? updatedAt;
  final DateTime? createdAt;

  const PublicFacility({
    required this.id,
    required this.orgUnitId,
    required this.assetTypeCode,
    required this.assetCode,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.conditionRating,
    required this.isOperational,
    required this.customData,
    required this.notes,
    this.manufacturer,
    this.modelNumber,
    this.serialNumber,
    this.installedAt,
    this.decommissionedAt,
    required this.updatedAt,
    required this.createdAt,
  });

  factory PublicFacility.fromJson(Map<String, dynamic> json) {
    final rawCustom = json['custom_data'];
    return PublicFacility(
      id: (json['id'] as num?)?.toInt() ?? 0,
      orgUnitId: (json['org_unit_id'] as num?)?.toInt(),
      assetTypeCode: (json['asset_type_code'] ?? '').toString(),
      assetCode: json['asset_code']?.toString(),
      name: (json['name'] ?? json['asset_code'] ?? 'Unnamed Facility').toString(),
      address: json['address']?.toString(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      conditionRating: (json['condition_rating'] as num?)?.toInt() ?? 3,
      isOperational: json['is_operational'] as bool? ?? true,
      customData: rawCustom is Map<String, dynamic>
          ? rawCustom
          : (rawCustom is Map ? Map<String, dynamic>.from(rawCustom) : const {}),
      notes: json['notes']?.toString(),
      manufacturer: json['manufacturer']?.toString(),
      modelNumber: json['model_number']?.toString(),
      serialNumber: json['serial_number']?.toString(),
      installedAt: json['installed_at'] != null
          ? DateTime.tryParse(json['installed_at'].toString())
          : null,
      decommissionedAt: json['decommissioned_at'] != null
          ? DateTime.tryParse(json['decommissioned_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  String get wardLabel => (customData['ward'] ?? '').toString();
  String get zoneLabel => (customData['zone'] ?? '').toString();
  String get caretaker => (customData['caretaker'] ?? '').toString();
  String get caretakerPhone => (customData['caretaker_phone'] ?? '').toString();
  String get lastServiceDate => (customData['last_service_date'] ?? '').toString();
  String get lifecycleStage {
    final raw = (customData['lifecycle_stage'] ?? '').toString();
    if (raw.isNotEmpty) return raw;
    if (decommissionedAt != null) return 'decommissioned';
    if (!isOperational) return 'under_repair';
    if (conditionRating <= 2) return 'replacement_due';
    if (conditionRating == 3) return 'preventive_maintenance';
    return 'in_service';
  }

  String get warrantyExpiry => (customData['warranty_expiry'] ?? '').toString();
  int get expectedLifeYears =>
      (customData['expected_life_years'] as num?)?.toInt() ?? 15;
  num get replacementCostInr =>
      (customData['replacement_cost_inr'] as num?) ?? 350000;
  int? get tdsPpm => (customData['tds_ppm'] as num?)?.toInt();
  num? get chlorineMgL => customData['chlorine_mg_l'] as num?;
  int? get cubiclesTotal => (customData['cubicles_total'] as num?)?.toInt();
  int? get waterTankPct => (customData['water_tank_pct'] as num?)?.toInt();
  int get cleanlinessScore {
    final v = customData['cleanliness_score'];
    if (v is num) return v.toInt();
    return conditionRating * 20;
  }

  String get conditionStatusLabel {
    if (!isOperational) return 'Out of Service';
    if (conditionRating >= 4) return 'Good';
    if (conditionRating == 3) return 'Needs Attention';
    return 'Critical';
  }
}

class FacilityInspectionRecord {
  final int id;
  final int? overallScore;
  final String status;
  final String? remarks;
  final DateTime? inspectedAt;
  final String inspectorName;
  final Map<String, dynamic> checklistResults;

  const FacilityInspectionRecord({
    required this.id,
    required this.overallScore,
    required this.status,
    required this.remarks,
    required this.inspectedAt,
    required this.inspectorName,
    required this.checklistResults,
  });

  factory FacilityInspectionRecord.fromJson(Map<String, dynamic> json) {
    final inspector = json['inspector'];
    final rawChecklist = json['checklist_results'];
    final name = inspector is Map
        ? (inspector['full_name'] ?? inspector['email'] ?? 'Municipal Officer')
            .toString()
        : 'Municipal Officer';
    return FacilityInspectionRecord(
      id: (json['id'] as num?)?.toInt() ?? 0,
      overallScore: (json['overall_score'] as num?)?.toInt(),
      status: (json['status'] ?? 'completed').toString(),
      remarks: json['remarks']?.toString(),
      inspectedAt: json['inspected_at'] != null
          ? DateTime.tryParse(json['inspected_at'].toString())
          : null,
      inspectorName: name,
      checklistResults: rawChecklist is Map<String, dynamic>
          ? rawChecklist
          : (rawChecklist is Map
              ? Map<String, dynamic>.from(rawChecklist)
              : const {}),
    );
  }

  String get actionType =>
      (checklistResults['action_type'] ?? 'Condition Log').toString();

  num? get costInr => checklistResults['cost_inr'] as num?;
}

class FacilityAuditEntry {
  final int id;
  final String action;
  final String actorName;
  final DateTime? createdAt;
  final Map<String, dynamic>? changes;

  const FacilityAuditEntry({
    required this.id,
    required this.action,
    required this.actorName,
    required this.createdAt,
    required this.changes,
  });

  factory FacilityAuditEntry.fromJson(Map<String, dynamic> json) {
    final actor = json['actor'];
    final name = actor is Map
        ? (actor['full_name'] ?? actor['email'] ?? 'System').toString()
        : 'System';
    final rawChanges = json['changes'];
    return FacilityAuditEntry(
      id: (json['id'] as num?)?.toInt() ?? 0,
      action: (json['action'] ?? '').toString(),
      actorName: name,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      changes: rawChanges is Map<String, dynamic>
          ? rawChanges
          : (rawChanges is Map ? Map<String, dynamic>.from(rawChanges) : null),
    );
  }
}

class FacilityHistoryBundle {
  final PublicFacility asset;
  final List<FacilityInspectionRecord> inspections;
  final List<FacilityAuditEntry> auditLogs;

  const FacilityHistoryBundle({
    required this.asset,
    required this.inspections,
    required this.auditLogs,
  });

  factory FacilityHistoryBundle.fromJson(Map<String, dynamic> json) {
    final assetJson = json['asset'] as Map<String, dynamic>? ?? const {};
    final inspList = (json['inspections'] as List?) ?? const [];
    final auditList = (json['audit_logs'] as List?) ?? const [];
    return FacilityHistoryBundle(
      asset: PublicFacility.fromJson(assetJson),
      inspections: inspList
          .whereType<Map>()
          .map((e) => FacilityInspectionRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      auditLogs: auditList
          .whereType<Map>()
          .map((e) => FacilityAuditEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class FacilitiesRepository {
  final ApiClient _api;

  FacilitiesRepository({ApiClient? api}) : _api = api ?? ApiClient.instance;

  Future<List<PublicFacility>> listFacilities({
    String? typesCsv,
    String? search,
    bool includeAllTypes = false,
    bool forceRefresh = false,
  }) async {
    final params = <String, dynamic>{
      if (!includeAllTypes)
        'type': (typesCsv != null && typesCsv.isNotEmpty)
            ? typesCsv
            : FacilityTypes.allCsv,
      if (includeAllTypes && typesCsv != null && typesCsv.isNotEmpty)
        'type': typesCsv,
      'take': '100',
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    };
    final res = await _api.get(
      '/api/assets',
      queryParams: params,
      forceRefresh: forceRefresh,
    );
    if (res is! List) return const [];
    return res
        .whereType<Map>()
        .map((e) => PublicFacility.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<PublicFacility> createFacility({
    required String assetTypeCode,
    required String assetCode,
    required String name,
    required String address,
    double? latitude,
    double? longitude,
    String? manufacturer,
    String? modelNumber,
    String? serialNumber,
    int conditionRating = 4,
    String? notes,
    Map<String, dynamic>? customData,
  }) async {
    final res = await _api.post(
      '/api/assets',
      data: <String, dynamic>{
        'assetTypeCode': assetTypeCode,
        'assetCode': assetCode,
        'name': name,
        'address': address,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (manufacturer != null && manufacturer.isNotEmpty)
          'manufacturer': manufacturer,
        if (modelNumber != null && modelNumber.isNotEmpty)
          'modelNumber': modelNumber,
        if (serialNumber != null && serialNumber.isNotEmpty)
          'serialNumber': serialNumber,
        'conditionRating': conditionRating,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        if (customData != null) 'customData': customData,
      },
    );
    return PublicFacility.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<FacilityHistoryBundle> fetchHistory(
    int id, {
    bool forceRefresh = false,
  }) async {
    final res = await _api.get(
      '/api/assets/$id/history',
      forceRefresh: forceRefresh,
    );
    return FacilityHistoryBundle.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<void> logConditionOrRepair(
    int id, {
    required int conditionRating,
    required bool isOperational,
    required String actionType,
    String? lifecycleStage,
    required String summary,
    num? costInr,
    int? cleanlinessScore,
    String? inspectorNotes,
    Map<String, bool>? checklistResults,
    Map<String, dynamic>? customDataPatch,
  }) async {
    await _api.post(
      '/api/assets/$id/condition',
      data: <String, dynamic>{
        'conditionRating': conditionRating,
        'isOperational': isOperational,
        'actionType': actionType,
        if (lifecycleStage != null && lifecycleStage.isNotEmpty)
          'lifecycleStage': lifecycleStage,
        'summary': summary,
        if (costInr != null) 'costInr': costInr,
        if (cleanlinessScore != null) 'cleanlinessScore': cleanlinessScore,
        if (inspectorNotes != null && inspectorNotes.isNotEmpty)
          'inspectorNotes': inspectorNotes,
        if (checklistResults != null) 'checklistResults': checklistResults,
        if (customDataPatch != null) 'customDataPatch': customDataPatch,
      },
    );
  }
}
