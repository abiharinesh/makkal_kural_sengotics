import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:makkal_kural/config/app_theme.dart';
import 'package:makkal_kural/core/auth/permission_helper.dart';
import 'package:makkal_kural/core/widgets/assign_electrician_dialog.dart';
import 'package:makkal_kural/core/widgets/assign_plumber_dialog.dart';
import 'package:makkal_kural/core/widgets/pole_picker_dialog.dart';
import 'package:makkal_kural/features/modules/admin/data/models/complaint_model.dart';
import 'package:makkal_kural/features/modules/admin/presentation/widgets/complaints_console_view.dart';
import 'package:makkal_kural/features/modules/branch_ops/bloc/pa_complaint_bloc.dart';
import 'package:makkal_kural/features/modules/branch_ops/data/panchayat_admin_repository.dart';

class PAComplaintManagement extends StatefulWidget {
  final String initialQuery;
  final bool openCreate;

  const PAComplaintManagement({
    super.key,
    this.initialQuery = '',
    this.openCreate = false,
  });

  @override
  State<PAComplaintManagement> createState() => _PAComplaintManagementState();
}

class _PAComplaintManagementState extends State<PAComplaintManagement> {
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
          'Use the AI Voice Agent console to inspect live calls and transcripts.',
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
      isSuperAdmin: false,
    );
    if (id != null && context.mounted) {
      context.read<PAComplaintBloc>().add(
            AssignPAComplaintElectrician(complaint.id, id),
          );
    }
  }

  Future<void> _assignPlumber(
    BuildContext context,
    ComplaintModel complaint,
  ) async {
    final id = await showAssignPlumberDialog(
      context: context,
      complaint: complaint,
    );
    if (id != null && context.mounted) {
      context.read<PAComplaintBloc>().add(
            AssignPAComplaintPlumber(complaint.id, id),
          );
    }
  }

  Future<void> _resolveWithMap(
    BuildContext context,
    ComplaintModel complaint,
  ) async {
    try {
      final poles = await PanchayatAdminRepository().listPoles();
      if (!context.mounted) return;
      final selected = await showPolePickerDialog(
        context: context,
        poles: poles,
        title: 'Map complaint to pole',
        confirmLabel: 'Assign Pole & Resolve',
      );
      if (!context.mounted || selected == null) return;
      context.read<PAComplaintBloc>().add(
            ResolvePAComplaint(complaint.id, selected.id),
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
    final canAssign = context.hasPermission('complaints.assign');
    final canUpdate =
        context.hasAnyPermission(['complaints.write', 'complaints.resolve']);

    return BlocConsumer<PAComplaintBloc, PAComplaintState>(
      listener: (context, state) {
        if (state is PAComplaintActionSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.message),
              backgroundColor: AppTheme.accent,
            ),
          );
        }
        if (state is PAComplaintError) {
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
            state is PAComplaintLoaded ? state.complaints : <ComplaintModel>[];
        return ComplaintsConsoleView(
          complaints: complaints,
          isLoading: state is PAComplaintLoading,
          errorMessage: state is PAComplaintError ? state.message : null,
          initialQuery: widget.initialQuery,
          onRefresh: () =>
              context.read<PAComplaintBloc>().add(LoadPAComplaints()),
          onNewComplaint: () => _showNewComplaintDialog(context),
          onAssignElectrician:
              canAssign ? (c) => _assignElectrician(context, c) : null,
          onAssignPlumber:
              canAssign ? (c) => _assignPlumber(context, c) : null,
          onUpdateStatus: canUpdate
              ? (c, status) async {
                  context.read<PAComplaintBloc>().add(
                        UpdatePAComplaintStatus(c.id, status),
                      );
                }
              : null,
          onResolveWithPole:
              canUpdate ? (c) => _resolveWithMap(context, c) : null,
        );
      },
    );
  }
}
