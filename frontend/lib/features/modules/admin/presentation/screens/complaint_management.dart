import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:makkal_kural/config/app_theme.dart';
import 'package:makkal_kural/core/models/pole_model.dart';
import 'package:makkal_kural/core/widgets/assign_electrician_dialog.dart';
import 'package:makkal_kural/core/widgets/pole_picker_dialog.dart';
import 'package:makkal_kural/features/modules/admin/bloc/complaint_bloc.dart';
import 'package:makkal_kural/features/modules/admin/data/models/complaint_model.dart';
import 'package:makkal_kural/features/modules/admin/data/super_admin_repository.dart';
import 'package:makkal_kural/features/modules/admin/presentation/widgets/complaints_console_view.dart';

class ComplaintManagement extends StatefulWidget {
  final String initialQuery;
  final bool openCreate;

  const ComplaintManagement({
    super.key,
    this.initialQuery = '',
    this.openCreate = false,
  });

  @override
  State<ComplaintManagement> createState() => _ComplaintManagementState();
}

class _ComplaintManagementState extends State<ComplaintManagement> {
  bool _createPromptShown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.openCreate && !_createPromptShown) {
      _createPromptShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showNewComplaintDialog(context);
      });
    }
  }

  void _showNewComplaintDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Complaint'),
        content: const Text(
          'Civic complaints are logged automatically via the AI Voice Agent helpline. '
          'Use the AI Voice Agent console to simulate or inspect live calls.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _assignElectrician(
    BuildContext context,
    ComplaintModel complaint,
  ) async {
    final id = await showAssignElectricianDialog(
      context: context,
      complaint: complaint,
      isSuperAdmin: true,
    );
    if (id != null && context.mounted) {
      context.read<SAComplaintBloc>().add(
            AssignSAComplaintElectrician(complaint.id, id),
          );
    }
  }

  Future<void> _resolveWithMap(
    BuildContext context,
    ComplaintModel complaint,
  ) async {
    try {
      final raw = await SuperAdminRepository().listPoles();
      if (!context.mounted) return;
      final poles = raw
          .whereType<Map>()
          .map((j) => PoleModel.fromJson(Map<String, dynamic>.from(j)))
          .toList();
      final selected = await showPolePickerDialog(
        context: context,
        poles: poles,
        title: 'Map complaint to pole',
        confirmLabel: 'Assign Pole & Resolve',
      );
      if (!context.mounted || selected == null) return;
      context.read<SAComplaintBloc>().add(
            ResolveSAComplaint(complaint.id, selected.id),
          );
    } catch (err) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load poles: $err')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SAComplaintBloc, SAComplaintState>(
      listener: (context, state) {
        if (state is SAComplaintActionSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.message),
              backgroundColor: AppTheme.accent,
            ),
          );
        }
        if (state is SAComplaintError) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.message),
              backgroundColor: AppTheme.error,
            ),
          );
        }
      },
      builder: (context, state) {
        final complaints =
            state is SAComplaintLoaded ? state.complaints : <ComplaintModel>[];
        return ComplaintsConsoleView(
          complaints: complaints,
          isLoading: state is SAComplaintLoading,
          errorMessage: state is SAComplaintError ? state.message : null,
          initialQuery: widget.initialQuery,
          onRefresh: () =>
              context.read<SAComplaintBloc>().add(LoadSAComplaints()),
          onNewComplaint: () => _showNewComplaintDialog(context),
          onAssignElectrician: (c) => _assignElectrician(context, c),
          onUpdateStatus: (c, status) async {
            context.read<SAComplaintBloc>().add(
                  UpdateSAComplaintStatus(c.id, status),
                );
          },
          onResolveWithPole: (c) => _resolveWithMap(context, c),
        );
      },
    );
  }
}
