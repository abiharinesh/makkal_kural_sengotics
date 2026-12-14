import 'package:makkal_kural/core/api/api_client.dart';

class WaterRepository {
  final ApiClient _api = ApiClient.instance;

  List<Map<String, dynamic>>? getCachedPipelines(int orgUnitId) {
    final cached = _api.getCached('/api/water-supply/pipelines', queryParams: {'org_unit_id': orgUnitId});
    if (cached == null) return null;
    return List<Map<String, dynamic>>.from((cached as List).map((e) => Map<String, dynamic>.from(e as Map)));
  }

  Future<List<Map<String, dynamic>>> getPipelines(int orgUnitId, {bool forceRefresh = false}) async {
    final data = await _api.get('/api/water-supply/pipelines', queryParams: {'org_unit_id': orgUnitId}, forceRefresh: forceRefresh);
    return List<Map<String, dynamic>>.from((data as List).map((e) => Map<String, dynamic>.from(e as Map)));
  }

  List<Map<String, dynamic>>? getCachedTanks(int orgUnitId) {
    final cached = _api.getCached('/api/water-supply/tanks', queryParams: {'org_unit_id': orgUnitId});
    if (cached == null) return null;
    return List<Map<String, dynamic>>.from((cached as List).map((e) => Map<String, dynamic>.from(e as Map)));
  }

  Future<List<Map<String, dynamic>>> getTanks(int orgUnitId, {bool forceRefresh = false}) async {
    final data = await _api.get('/api/water-supply/tanks', queryParams: {'org_unit_id': orgUnitId}, forceRefresh: forceRefresh);
    return List<Map<String, dynamic>>.from((data as List).map((e) => Map<String, dynamic>.from(e as Map)));
  }

  List<Map<String, dynamic>>? getCachedValves(int orgUnitId) {
    final cached = _api.getCached('/api/water-supply/valves', queryParams: {'org_unit_id': orgUnitId});
    if (cached == null) return null;
    return List<Map<String, dynamic>>.from((cached as List).map((e) => Map<String, dynamic>.from(e as Map)));
  }

  Future<List<Map<String, dynamic>>> getValves(int orgUnitId, {bool forceRefresh = false}) async {
    final data = await _api.get('/api/water-supply/valves', queryParams: {'org_unit_id': orgUnitId}, forceRefresh: forceRefresh);
    return List<Map<String, dynamic>>.from((data as List).map((e) => Map<String, dynamic>.from(e as Map)));
  }

  List<Map<String, dynamic>>? getCachedFlowLogs(int orgUnitId) {
    final cached = _api.getCached('/api/water-supply/flow-logs', queryParams: {'org_unit_id': orgUnitId});
    if (cached == null) return null;
    return List<Map<String, dynamic>>.from((cached as List).map((e) => Map<String, dynamic>.from(e as Map)));
  }

  Future<List<Map<String, dynamic>>> getFlowLogs(int orgUnitId, {bool forceRefresh = false}) async {
    final data = await _api.get('/api/water-supply/flow-logs', queryParams: {'org_unit_id': orgUnitId}, forceRefresh: forceRefresh);
    return List<Map<String, dynamic>>.from((data as List).map((e) => Map<String, dynamic>.from(e as Map)));
  }

  Future<void> simulateLeak(int pipelineId) async {
    try {
      await _api.post('/api/water-supply/pipelines/$pipelineId/leak');
    } catch (e) {
      // Offline fallback
    }
  }

  Future<List<Map<String, dynamic>>> getCapturedAssets() async {
    try {
      final data = await _api.get('/api/water-supply/captured-assets');
      return List<Map<String, dynamic>>.from((data as List).map((e) => Map<String, dynamic>.from(e as Map)));
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>> submitCapturedAsset(Map<String, dynamic> asset) async {
    final response = await _api.post('/api/water-supply/captured-assets', data: asset);
    return Map<String, dynamic>.from(response as Map);
  }

  Future<Map<String, dynamic>> approveCapturedAsset(int id, String comment) async {
    final response = await _api.post('/api/water-supply/captured-assets/$id/approve', data: {'comment': comment});
    return Map<String, dynamic>.from(response as Map);
  }

  Future<Map<String, dynamic>> rejectCapturedAsset(int id, String comment) async {
    final response = await _api.post('/api/water-supply/captured-assets/$id/reject', data: {'comment': comment});
    return Map<String, dynamic>.from(response as Map);
  }

  Future<Map<String, dynamic>> createPipeline(Map<String, dynamic> pipeline) async {
    final response = await _api.post('/api/water-supply/pipelines', data: pipeline);
    return Map<String, dynamic>.from(response as Map);
  }

  Future<void> deletePipeline(int id) async {
    try {
      await _api.delete('/api/water-supply/pipelines/$id');
    } catch (_) {
      // Offline fallback — silently fail
    }
  }

  Future<Map<String, dynamic>> updatePipeline(int id, Map<String, dynamic> data) async {
    final response = await _api.patch('/api/water-supply/pipelines/$id', data: data);
    return Map<String, dynamic>.from(response as Map);
  }

  Future<Map<String, dynamic>> createFlowLog(Map<String, dynamic> payload) async {
    final response = await _api.post('/api/water-supply/flow-logs', data: payload);
    return Map<String, dynamic>.from(response as Map);
  }

  Future<Map<String, dynamic>> toggleValve(int id, String status) async {
    final response = await _api.patch('/api/water-supply/valves/$id/toggle', data: {'status': status});
    return Map<String, dynamic>.from(response as Map);
  }
}
