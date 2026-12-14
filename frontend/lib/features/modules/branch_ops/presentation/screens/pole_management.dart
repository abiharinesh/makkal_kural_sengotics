import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:makkal_kural/config/app_theme.dart';
import 'package:makkal_kural/core/auth/permission_helper.dart';
import 'package:makkal_kural/core/models/pole_model.dart';
import 'package:makkal_kural/features/auth/bloc/auth_bloc.dart';
import 'package:makkal_kural/features/modules/admin/presentation/widgets/poles_console_view.dart';
import 'package:makkal_kural/features/modules/branch_ops/bloc/pole_bloc.dart';

class PoleManagement extends StatelessWidget {
  final int initialView;

  const PoleManagement({super.key, this.initialView = 0});

  void _showPoleFormDialog(BuildContext context, {PoleModel? existing}) {
    final poleNumC = TextEditingController(text: existing?.poleNumber ?? '');
    final keypadC = TextEditingController(text: existing?.keypadId ?? '');
    final latC = TextEditingController(
      text: existing?.latitude?.toString() ?? '',
    );
    final lngC = TextEditingController(
      text: existing?.longitude?.toString() ?? '',
    );
    final landmarksC = TextEditingController(
      text: existing?.landmarks.join(', ') ?? '',
    );

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(existing == null ? 'Add Street Light Pole' : 'Edit Pole'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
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
                        decoration:
                            const InputDecoration(labelText: 'Latitude'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: lngC,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Longitude'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: landmarksC,
                  decoration: const InputDecoration(
                    labelText: 'Landmarks (comma separated)',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final numStr = poleNumC.text.trim();
              if (numStr.isEmpty) return;
              final payload = <String, dynamic>{
                'pole_number': numStr,
                if (keypadC.text.trim().isNotEmpty)
                  'keypad_id': keypadC.text.trim(),
                if (double.tryParse(latC.text.trim()) != null)
                  'latitude': double.parse(latC.text.trim()),
                if (double.tryParse(lngC.text.trim()) != null)
                  'longitude': double.parse(lngC.text.trim()),
                'landmarks': landmarksC.text
                    .split(',')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList(),
              };
              if (existing == null) {
                context.read<PoleBloc>().add(CreatePole(payload));
              } else {
                context.read<PoleBloc>().add(UpdatePole(existing.id, payload));
              }
              Navigator.of(dialogCtx).pop();
            },
            child: Text(existing == null ? 'Create Pole' : 'Save'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, PoleModel pole) {
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Delete Pole'),
        content: Text(
          'Delete pole ${pole.poleNumber ?? '#${pole.id}'}? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error),
            onPressed: () {
              context.read<PoleBloc>().add(DeletePole(pole.id));
              Navigator.of(dialogCtx).pop();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orgName =
        context.read<AuthBloc>().currentUser?.orgUnitName ??
        'Coimbatore Municipal Corporation';
    final canWrite = context.hasPermission('street_lights.write');
    final canDelete = context.hasPermission('street_lights.delete');

    return BlocConsumer<PoleBloc, PoleState>(
      listener: (context, state) {
        if (state is PoleActionSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.message),
              backgroundColor: AppTheme.accent,
            ),
          );
        }
        if (state is PoleError) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.message),
              backgroundColor: AppTheme.error,
            ),
          );
        }
      },
      builder: (context, state) {
        final poles = state is PoleLoaded ? state.poles : <PoleModel>[];
        return PolesConsoleView(
          poles: poles,
          orgName: orgName,
          isLoading: state is PoleLoading,
          errorMessage: state is PoleError ? state.message : null,
          initialView: initialView,
          onRefresh: () => context.read<PoleBloc>().add(LoadPoles()),
          onAddPole: canWrite ? () => _showPoleFormDialog(context) : null,
          onEditPole: canWrite
              ? (p) => _showPoleFormDialog(context, existing: p)
              : null,
          onDeletePole: canDelete ? (p) => _confirmDelete(context, p) : null,
          onGenerateQr: (p) => context.push('/poles/${p.id}/qr-customizer'),
          onDispatchElectrician: (p) => context.go(
            '/complaints?q=${Uri.encodeComponent(p.poleNumber ?? '')}',
          ),
        );
      },
    );
  }
}
