import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:makkal_kural/config/app_theme.dart';
import 'package:makkal_kural/core/api/api_exceptions.dart';
import 'package:makkal_kural/core/models/pole_model.dart';
import 'package:makkal_kural/features/modules/admin/data/super_admin_repository.dart';
import 'package:makkal_kural/features/modules/admin/presentation/widgets/poles_console_view.dart';

class SuperAdminPoleManagement extends StatefulWidget {
  final int initialView;

  const SuperAdminPoleManagement({super.key, this.initialView = 0});

  @override
  State<SuperAdminPoleManagement> createState() =>
      _SuperAdminPoleManagementState();
}

class _SuperAdminPoleManagementState extends State<SuperAdminPoleManagement> {
  final SuperAdminRepository _repo = SuperAdminRepository();
  bool _loading = true;
  String? _error;
  List<PoleModel> _allPoles = const [];

  @override
  void initState() {
    super.initState();
    _loadPoles();
  }

  Future<void> _loadPoles() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _repo.listPoles();
      if (!mounted) return;
      setState(() {
        _allPoles = data.map((p) => PoleModel.fromJson(p)).toList();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Failed to load poles.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showCreateDialog(BuildContext context) {
    final poleNumC = TextEditingController();
    final keypadC = TextEditingController();
    final latC = TextEditingController();
    final lngC = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Add Street Light Pole'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: poleNumC,
                decoration: const InputDecoration(labelText: 'Pole Number *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: keypadC,
                decoration: const InputDecoration(labelText: 'Keypad ID'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: latC,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Latitude'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: lngC,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Longitude'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final numStr = poleNumC.text.trim();
              if (numStr.isEmpty) return;
              try {
                final orgId = _allPoles.isNotEmpty
                    ? (_allPoles.first.orgUnitId ?? 20)
                    : 20;
                await _repo.createPole({
                  'org_unit_id': orgId,
                  'pole_number': numStr,
                  if (keypadC.text.trim().isNotEmpty)
                    'keypad_id': keypadC.text.trim(),
                  if (double.tryParse(latC.text.trim()) != null)
                    'latitude': double.parse(latC.text.trim()),
                  if (double.tryParse(lngC.text.trim()) != null)
                    'longitude': double.parse(lngC.text.trim()),
                });
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                await _loadPoles();
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Failed to create pole: $e'),
                    backgroundColor: AppTheme.error,
                  ),
                );
              }
            },
            child: const Text('Create Pole'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PolesConsoleView(
      poles: _allPoles,
      orgName: 'All Municipalities',
      isLoading: _loading,
      errorMessage: _error,
      initialView: widget.initialView,
      onRefresh: _loadPoles,
      onAddPole: () => _showCreateDialog(context),
      onGenerateQr: (p) => context.push('/poles/${p.id}/qr-customizer'),
      onDispatchElectrician: (p) => context.go(
        '/complaints?q=${Uri.encodeComponent(p.poleNumber ?? '')}',
      ),
    );
  }
}
