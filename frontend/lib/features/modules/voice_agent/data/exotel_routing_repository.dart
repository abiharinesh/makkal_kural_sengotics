import 'package:makkal_kural/core/api/api_client.dart';

class ExotelRoutingOrgUnit {
  final int id;
  final String name;
  final String? branchCode;
  final String? branchType;
  final String? voiceAgentNumber;

  const ExotelRoutingOrgUnit({
    required this.id,
    required this.name,
    this.branchCode,
    this.branchType,
    this.voiceAgentNumber,
  });

  factory ExotelRoutingOrgUnit.fromJson(Map<String, dynamic> j) =>
      ExotelRoutingOrgUnit(
        id: (j['id'] as num?)?.toInt() ?? 0,
        name: (j['name'] ?? '').toString(),
        branchCode: j['branch_code']?.toString(),
        branchType: j['branch_type']?.toString(),
        voiceAgentNumber: j['voice_agent_number']?.toString(),
      );
}

class ExotelSyncedBot {
  final int id;
  final String botId;
  final String botName;
  final String? botVersion;
  final String? assistantId;
  final String? assistantName;
  final String? flowId;
  final List<String> supportedLanguages;
  final List<Map<String, dynamic>> toolsSnapshot;
  final String? description;
  final bool isActive;

  const ExotelSyncedBot({
    required this.id,
    required this.botId,
    required this.botName,
    this.botVersion,
    this.assistantId,
    this.assistantName,
    this.flowId,
    this.supportedLanguages = const [],
    this.toolsSnapshot = const [],
    this.description,
    this.isActive = true,
  });

  factory ExotelSyncedBot.fromJson(Map<String, dynamic> j) {
    final langsRaw = j['supported_languages'];
    final toolsRaw = j['tools_snapshot'];
    return ExotelSyncedBot(
      id: (j['id'] as num?)?.toInt() ?? 0,
      botId: (j['bot_id'] ?? '').toString(),
      botName: (j['bot_name'] ?? '').toString(),
      botVersion: j['bot_version']?.toString(),
      assistantId: j['assistant_id']?.toString(),
      assistantName: j['assistant_name']?.toString(),
      flowId: j['flow_id']?.toString(),
      supportedLanguages: langsRaw is List
          ? langsRaw.map((e) => e.toString()).toList()
          : const [],
      toolsSnapshot: toolsRaw is List
          ? toolsRaw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const [],
      description: j['description']?.toString(),
      isActive: j['is_active'] != false,
    );
  }
}

class ExotelSyncedApplet {
  final int id;
  final String flowId;
  final String appletName;
  final String appletType;
  final String? voiceUrl;
  final int? botId;
  final String? linkedBotName;
  final String? description;

  const ExotelSyncedApplet({
    required this.id,
    required this.flowId,
    required this.appletName,
    required this.appletType,
    this.voiceUrl,
    this.botId,
    this.linkedBotName,
    this.description,
  });

  factory ExotelSyncedApplet.fromJson(Map<String, dynamic> j) {
    final bot = j['bot'] is Map ? j['bot'] as Map : null;
    return ExotelSyncedApplet(
      id: (j['id'] as num?)?.toInt() ?? 0,
      flowId: (j['flow_id'] ?? '').toString(),
      appletName: (j['applet_name'] ?? '').toString(),
      appletType: (j['applet_type'] ?? 'voicebot').toString(),
      voiceUrl: j['voice_url']?.toString(),
      botId: (j['bot_id'] as num?)?.toInt(),
      linkedBotName: bot?['bot_name']?.toString(),
      description: j['description']?.toString(),
    );
  }
}

class ExotelSyncedPhone {
  final int id;
  final String phoneNumber;
  final String? friendlyName;
  final String? voiceUrl;
  final String? flowId;
  final String? sipDid;
  final int? assignedOrgId;
  final String? assignedOrgName;

  const ExotelSyncedPhone({
    required this.id,
    required this.phoneNumber,
    this.friendlyName,
    this.voiceUrl,
    this.flowId,
    this.sipDid,
    this.assignedOrgId,
    this.assignedOrgName,
  });

  factory ExotelSyncedPhone.fromJson(Map<String, dynamic> j) {
    final org = j['assigned_org'] is Map ? j['assigned_org'] as Map : null;
    return ExotelSyncedPhone(
      id: (j['id'] as num?)?.toInt() ?? 0,
      phoneNumber: (j['phone_number'] ?? '').toString(),
      friendlyName: j['friendly_name']?.toString(),
      voiceUrl: j['voice_url']?.toString(),
      flowId: j['flow_id']?.toString(),
      sipDid: j['sip_did']?.toString(),
      assignedOrgId: (j['assigned_org_id'] as num?)?.toInt(),
      assignedOrgName: org?['name']?.toString(),
    );
  }
}

class ExotelToolUrls {
  final String botKey;
  final String lookupInfraUrl;
  final String fetchComplaintsUrl;
  final String createComplaintUrl;
  final String webhookUrl;
  final String sessionEndUrl;
  final String? flowScopedLookupUrl;
  final String? bearerHeader;

  const ExotelToolUrls({
    required this.botKey,
    required this.lookupInfraUrl,
    required this.fetchComplaintsUrl,
    required this.createComplaintUrl,
    required this.webhookUrl,
    required this.sessionEndUrl,
    this.flowScopedLookupUrl,
    this.bearerHeader,
  });

  factory ExotelToolUrls.fromJson(Map<String, dynamic> j) => ExotelToolUrls(
        botKey: (j['bot_key'] ?? '').toString(),
        lookupInfraUrl: (j['lookup_infra_url'] ?? '').toString(),
        fetchComplaintsUrl: (j['fetch_complaints_url'] ?? '').toString(),
        createComplaintUrl: (j['create_complaint_url'] ?? '').toString(),
        webhookUrl: (j['webhook_url'] ?? '').toString(),
        sessionEndUrl: (j['session_end_url'] ?? '').toString(),
        flowScopedLookupUrl: j['flow_scoped_lookup_url']?.toString(),
        bearerHeader: j['bearer_header']?.toString(),
      );
}

class ExotelRoutingAssignment {
  final int id;
  final int botDbId;
  final String botUuid;
  final String botName;
  final String? botVersion;
  final int? appletId;
  final String? flowId;
  final String? appletName;
  final int? phoneNumberId;
  final String? phoneNumber;
  final String? sipDid;
  final int orgUnitId;
  final String orgUnitName;
  final String? branchCode;
  final String? toolSecret;
  final ExotelToolUrls? toolUrls;

  const ExotelRoutingAssignment({
    required this.id,
    required this.botDbId,
    required this.botUuid,
    required this.botName,
    this.botVersion,
    this.appletId,
    this.flowId,
    this.appletName,
    this.phoneNumberId,
    this.phoneNumber,
    this.sipDid,
    required this.orgUnitId,
    required this.orgUnitName,
    this.branchCode,
    this.toolSecret,
    this.toolUrls,
  });

  factory ExotelRoutingAssignment.fromJson(Map<String, dynamic> j) {
    final bot = j['bot'] is Map ? j['bot'] as Map : const {};
    final applet = j['applet'] is Map ? j['applet'] as Map : null;
    final phone = j['phone_number'] is Map ? j['phone_number'] as Map : null;
    final org = j['org_unit'] is Map ? j['org_unit'] as Map : const {};
    final urls = j['tool_urls'] is Map
        ? ExotelToolUrls.fromJson(Map<String, dynamic>.from(j['tool_urls'] as Map))
        : null;

    return ExotelRoutingAssignment(
      id: (j['id'] as num?)?.toInt() ?? 0,
      botDbId: (j['bot_id'] as num?)?.toInt() ?? 0,
      botUuid: (bot['bot_id'] ?? '').toString(),
      botName: (bot['bot_name'] ?? 'Exotel Voicebot').toString(),
      botVersion: bot['bot_version']?.toString(),
      appletId: (j['applet_id'] as num?)?.toInt(),
      flowId: (j['flow_id'] ?? applet?['flow_id'] ?? phone?['flow_id'])?.toString(),
      appletName: applet?['applet_name']?.toString(),
      phoneNumberId: (j['phone_number_id'] as num?)?.toInt(),
      phoneNumber: phone?['phone_number']?.toString(),
      sipDid: phone?['sip_did']?.toString(),
      orgUnitId: (j['org_unit_id'] as num?)?.toInt() ?? 0,
      orgUnitName: (org['name'] ?? '').toString(),
      branchCode: org['branch_code']?.toString(),
      toolSecret: j['tool_secret']?.toString(),
      toolUrls: urls,
    );
  }
}

class ExotelRoutingCatalog {
  final String origin;
  final String scope;
  final List<ExotelRoutingOrgUnit> orgUnits;
  final List<ExotelSyncedBot> bots;
  final List<ExotelSyncedApplet> applets;
  final List<ExotelSyncedPhone> phones;
  final List<ExotelRoutingAssignment> assignments;
  final Map<String, dynamic>? syncResult;

  const ExotelRoutingCatalog({
    required this.origin,
    required this.scope,
    required this.orgUnits,
    required this.bots,
    required this.applets,
    required this.phones,
    required this.assignments,
    this.syncResult,
  });

  factory ExotelRoutingCatalog.fromJson(Map<String, dynamic> j) =>
      ExotelRoutingCatalog(
        origin: (j['origin'] ?? '').toString(),
        scope: (j['scope'] ?? 'branch_only').toString(),
        orgUnits: ((j['org_units'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => ExotelRoutingOrgUnit.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        bots: ((j['bots'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => ExotelSyncedBot.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        applets: ((j['applets'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => ExotelSyncedApplet.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        phones: ((j['phone_numbers'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => ExotelSyncedPhone.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        assignments: ((j['assignments'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => ExotelRoutingAssignment.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        syncResult: j['sync'] is Map
            ? Map<String, dynamic>.from(j['sync'] as Map)
            : null,
      );
}

class ExotelRoutingRepository {
  final ApiClient _api;

  ExotelRoutingRepository({ApiClient? api}) : _api = api ?? ApiClient.instance;

  Future<ExotelRoutingCatalog> fetchCatalog({bool forceRefresh = false}) async {
    final res = await _api.get(
      '/api/exotel-routing/catalog',
      forceRefresh: forceRefresh,
    );
    return ExotelRoutingCatalog.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<ExotelRoutingCatalog> syncFromExotel() async {
    final res = await _api.post('/api/exotel-routing/sync', data: const {});
    return ExotelRoutingCatalog.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<void> registerApplet({
    required String flowId,
    required String appletName,
    String appletType = 'voicebot',
    int? botId,
    String? voiceUrl,
    String? description,
  }) async {
    await _api.post('/api/exotel-routing/applets', data: {
      'flow_id': flowId,
      'applet_name': appletName,
      'applet_type': appletType,
      if (botId != null) 'bot_id': botId,
      if (voiceUrl != null && voiceUrl.isNotEmpty) 'voice_url': voiceUrl,
      if (description != null && description.isNotEmpty)
        'description': description,
    });
  }

  Future<void> registerBot({
    required String botId,
    required String botName,
    String? botVersion,
    String? flowId,
    String? description,
  }) async {
    await _api.post('/api/exotel-routing/bots', data: {
      'bot_id': botId,
      'bot_name': botName,
      if (botVersion != null && botVersion.isNotEmpty) 'bot_version': botVersion,
      if (flowId != null && flowId.isNotEmpty) 'flow_id': flowId,
      if (description != null && description.isNotEmpty)
        'description': description,
    });
  }

  Future<ExotelRoutingAssignment> assignBot({
    required int botId,
    required int orgUnitId,
    int? appletId,
    String? flowId,
    int? phoneNumberId,
  }) async {
    final res = await _api.post('/api/exotel-routing/assignments', data: {
      'bot_id': botId,
      'org_unit_id': orgUnitId,
      if (appletId != null) 'applet_id': appletId,
      if (flowId != null && flowId.isNotEmpty) 'flow_id': flowId,
      if (phoneNumberId != null) 'phone_number_id': phoneNumberId,
    });
    return ExotelRoutingAssignment.fromJson(
      Map<String, dynamic>.from(res as Map),
    );
  }

  Future<void> removeAssignment(int id) async {
    await _api.delete('/api/exotel-routing/assignments/$id');
  }

  Future<Map<String, dynamic>> testToolRouting({
    required String tool,
    required String botKey,
    String? areaName,
    String? wardNumber,
    String? poleId,
    String? callerPhone,
  }) async {
    final res = await _api.post('/api/exotel-routing/test-tool', data: {
      'tool': tool,
      'bot_key': botKey,
      if (areaName != null && areaName.isNotEmpty) 'area_name': areaName,
      if (wardNumber != null && wardNumber.isNotEmpty) 'ward_number': wardNumber,
      if (poleId != null && poleId.isNotEmpty) 'pole_id': poleId,
      if (callerPhone != null && callerPhone.isNotEmpty)
        'caller_phone': callerPhone,
    });
    return Map<String, dynamic>.from(res as Map);
  }
}
