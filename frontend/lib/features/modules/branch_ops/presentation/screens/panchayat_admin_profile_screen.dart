import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:makkal_kural/config/app_theme.dart';
import 'package:makkal_kural/config/api_config.dart';
import 'package:makkal_kural/core/api/api_client.dart';
import 'package:makkal_kural/core/widgets/app_loading_state.dart';
import 'package:makkal_kural/core/models/user_model.dart';
import 'package:makkal_kural/features/auth/bloc/auth_bloc.dart';
import 'package:makkal_kural/features/auth/bloc/auth_event.dart';
import 'package:makkal_kural/features/modules/branch_ops/data/panchayat_admin_repository.dart';

class PanchayatAdminProfileScreen extends StatefulWidget {
  final String? adminId;
  const PanchayatAdminProfileScreen({super.key, this.adminId});

  @override
  State<PanchayatAdminProfileScreen> createState() => _PanchayatAdminProfileScreenState();
}

class _PanchayatAdminProfileScreenState extends State<PanchayatAdminProfileScreen> {
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  // Officer / User fields
  String _officerName = '';
  String _email = '';
  String _phone = '';
  String _role = '';
  String _empCode = '';
  String _cadre = '';
  String _designation = '';
  String _photoUrl = '';

  // Panchayat fields
  String _panchayatName = '';
  String _branchCode = '';
  String _district = '';
  String _taluk = '';
  String _address = '';
  String _voiceAgentNumber = '';
  String _logoUrl = '';
  String _contactPhone = '';
  String _contactEmail = '';

  // Branding fields
  String _softwareNameTa = '';
  String _softwareNameEn = '';
  String _softwareTaglineTa = '';
  String _softwareTaglineEn = '';
  String _primaryColor = '';
  String _secondaryColor = '';

  final PanchayatAdminRepository _repo = PanchayatAdminRepository();

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiClient.instance.get(ApiConfig.paMe);
      final map = res is Map<String, dynamic> ? res : <String, dynamic>{};
      final panchayat = map['org_unit'] as Map<String, dynamic>?;
      final employee = map['employee'] as Map<String, dynamic>?;

      final emailStr = (map['email'] ?? '').toString();
      final roleStr = (map['role'] ?? 'panchayat_admin').toString();
      final nameStr = employee?['officer_name']?.toString() ??
          (emailStr.contains('@') ? emailStr.split('@').first : '');

      setState(() {
        _email = emailStr;
        _role = roleStr;
        _phone = map['phone_e164']?.toString() ?? '';
        _officerName = nameStr.isNotEmpty ? nameStr.toUpperCase() : '';

        // Panchayat fields — direct from DB, with district fallback for tenant_admin
        _panchayatName = panchayat?['name']?.toString() ??
            (roleStr == 'tenant_admin' ? 'Coimbatore District (All Org Units)' : '');
        _branchCode = panchayat?['branch_code']?.toString() ??
            (roleStr == 'tenant_admin' ? 'CBE-DIST' : '');
        _district = panchayat?['district']?.toString() ??
            (roleStr == 'tenant_admin' ? 'Coimbatore' : '');
        _taluk = panchayat?['taluk']?.toString() ?? '';
        _address = panchayat?['address']?.toString() ?? '';
        _voiceAgentNumber = (panchayat?['voice_agent_number'] ?? panchayat?['ivr_number'])?.toString() ?? '';
        _logoUrl = panchayat?['logo_url']?.toString() ?? '';
        _contactPhone = panchayat?['contact_phone']?.toString() ?? '';
        _contactEmail = panchayat?['contact_email']?.toString() ?? '';

        // Branding fields — direct from DB
        _softwareNameTa = panchayat?['software_name_ta']?.toString() ?? '';
        _softwareNameEn = panchayat?['software_name_en']?.toString() ?? '';
        _softwareTaglineTa = panchayat?['software_tagline_ta']?.toString() ?? '';
        _softwareTaglineEn = panchayat?['software_tagline_en']?.toString() ?? '';
        _primaryColor = panchayat?['primary_color']?.toString() ?? '';
        _secondaryColor = panchayat?['secondary_color']?.toString() ?? '';

        // Employee fields
        _photoUrl = employee?['photo_url']?.toString() ?? '';
        _empCode = employee?['employee_code']?.toString() ?? '';
        _cadre = employee?['cadre']?.toString() ?? '';
        _designation = employee?['designation']?.toString() ?? '';
      });

      if (mounted && map['email'] != null) {
        final updatedUser = UserModel.fromJson(map);
        context.read<AuthBloc>().add(UpdateAuthUser(updatedUser));
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _showEditProfileDialog() {
    // Officer fields
    final nameC = TextEditingController(text: _officerName);
    final emailC = TextEditingController(text: _email);
    final phoneC = TextEditingController(text: _phone);
    final photoUrlC = TextEditingController(text: _photoUrl);

    // Panchayat fields
    final panchayatC = TextEditingController(text: _panchayatName);
    final branchCodeC = TextEditingController(text: _branchCode);
    final districtC = TextEditingController(text: _district);
    final talukC = TextEditingController(text: _taluk);
    final addressC = TextEditingController(text: _address);
    final voiceNumberC = TextEditingController(text: _voiceAgentNumber);
    final contactPhoneC = TextEditingController(text: _contactPhone);
    final contactEmailC = TextEditingController(text: _contactEmail);

    // Branding fields
    final logoUrlC = TextEditingController(text: _logoUrl);
    final softwareNameTaC = TextEditingController(text: _softwareNameTa);
    final softwareNameEnC = TextEditingController(text: _softwareNameEn);
    final taglineTaC = TextEditingController(text: _softwareTaglineTa);
    final taglineEnC = TextEditingController(text: _softwareTaglineEn);
    final primaryColorC = TextEditingController(text: _primaryColor);
    final secondaryColorC = TextEditingController(text: _secondaryColor);

    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.edit_note_rounded, color: AppTheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Edit Profile & Branding',
                      style: TextStyle(fontSize: 18)),
                ),
              ],
            ),
            content: SizedBox(
              width: 700,
              height: 520,
              child: DefaultTabController(
                length: 3,
                child: Form(
                  key: formKey,
                  child: Column(
                    children: [
                      TabBar(
                        labelColor: AppTheme.primary,
                        unselectedLabelColor: AppTheme.textSecondary,
                        indicatorColor: AppTheme.primary,
                        tabs: const [
                          Tab(text: 'Officer Details'),
                          Tab(text: 'Panchayat & Branding'),
                          Tab(text: 'Contact & Location'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: TabBarView(
                          children: [
                            // Tab 1: Officer Details
                            SingleChildScrollView(
                              child: Column(
                                children: [
                                  TextFormField(
                                    controller: nameC,
                                    decoration: const InputDecoration(
                                      labelText: 'Officer Full Name',
                                      prefixIcon: Icon(Icons.person_outline),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: emailC,
                                    decoration: const InputDecoration(
                                      labelText: 'Official Email *',
                                      prefixIcon: Icon(Icons.email_outlined),
                                    ),
                                    validator: (v) => v == null || !v.contains('@')
                                        ? 'Enter a valid email'
                                        : null,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: phoneC,
                                    decoration: const InputDecoration(
                                      labelText: 'Contact Phone',
                                      prefixIcon: Icon(Icons.phone_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: photoUrlC,
                                    decoration: const InputDecoration(
                                      labelText: 'Profile Photo URL',
                                      prefixIcon: Icon(Icons.image_outlined),
                                      hintText: 'https://...',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Tab 2: Panchayat & Branding
                            SingleChildScrollView(
                              child: Column(
                                children: [
                                  TextFormField(
                                    controller: panchayatC,
                                    decoration: const InputDecoration(
                                      labelText: 'Panchayat Name *',
                                      prefixIcon:
                                          Icon(Icons.location_city_outlined),
                                    ),
                                    validator: (v) =>
                                        v == null || v.trim().isEmpty
                                            ? 'Required'
                                            : null,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: softwareNameTaC,
                                    decoration: const InputDecoration(
                                      labelText: 'Software Name (Tamil)',
                                      prefixIcon: Icon(Icons.translate),
                                      hintText: 'e.g. கிராம ஊராட்சி குரல்',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: softwareNameEnC,
                                    decoration: const InputDecoration(
                                      labelText: 'Software Name (English)',
                                      prefixIcon: Icon(Icons.abc),
                                      hintText: 'e.g. Grama Ooratchi Kural',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: taglineTaC,
                                    decoration: const InputDecoration(
                                      labelText: 'Tagline (Tamil)',
                                      prefixIcon: Icon(Icons.short_text),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: taglineEnC,
                                    decoration: const InputDecoration(
                                      labelText: 'Tagline (English)',
                                      prefixIcon: Icon(Icons.short_text),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: logoUrlC,
                                    decoration: const InputDecoration(
                                      labelText: 'Logo URL',
                                      prefixIcon: Icon(Icons.image_outlined),
                                      hintText: 'https://...',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: primaryColorC,
                                          decoration: const InputDecoration(
                                            labelText: 'Primary Color',
                                            prefixIcon:
                                                Icon(Icons.color_lens_outlined),
                                            hintText: '#1E3A8A',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: TextFormField(
                                          controller: secondaryColorC,
                                          decoration: const InputDecoration(
                                            labelText: 'Secondary Color',
                                            prefixIcon:
                                                Icon(Icons.color_lens_outlined),
                                            hintText: '#0EA5E9',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            // Tab 3: Contact & Location
                            SingleChildScrollView(
                              child: Column(
                                children: [
                                  TextFormField(
                                    controller: branchCodeC,
                                    decoration: const InputDecoration(
                                      labelText: 'Branch Code',
                                      prefixIcon: Icon(Icons.qr_code_rounded),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: districtC,
                                    decoration: const InputDecoration(
                                      labelText: 'District',
                                      prefixIcon:
                                          Icon(Icons.location_on_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: talukC,
                                    decoration: const InputDecoration(
                                      labelText: 'Taluk',
                                      prefixIcon: Icon(Icons.map_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: addressC,
                                    decoration: const InputDecoration(
                                      labelText: 'Office Address',
                                      prefixIcon:
                                          Icon(Icons.business_outlined),
                                    ),
                                    maxLines: 2,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: contactPhoneC,
                                    decoration: const InputDecoration(
                                      labelText: 'Office Contact Phone',
                                      prefixIcon: Icon(Icons.phone_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: contactEmailC,
                                    decoration: const InputDecoration(
                                      labelText: 'Office Contact Email',
                                      prefixIcon: Icon(Icons.email_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: voiceNumberC,
                                    decoration: const InputDecoration(
                                      labelText: 'AI Voice Agent Helpline Number',
                                      prefixIcon:
                                          Icon(Icons.headset_mic_outlined),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: _isSaving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                onPressed: _isSaving
                    ? null
                    : () async {
                        if (formKey.currentState!.validate()) {
                          setDialogState(() => _isSaving = true);
                          try {
                            final updatedUser = await _repo.updateProfile({
                              'officer_name': nameC.text.trim(),
                              'email': emailC.text.trim(),
                              'phone': phoneC.text.trim(),
                              'photo_url': photoUrlC.text.trim(),
                              'org_unit_name': panchayatC.text.trim(),
                              // Branding
                              'software_name_ta': softwareNameTaC.text.trim(),
                              'software_name_en': softwareNameEnC.text.trim(),
                              'software_tagline_ta': taglineTaC.text.trim(),
                              'software_tagline_en': taglineEnC.text.trim(),
                              'logo_url': logoUrlC.text.trim(),
                              'primary_color': primaryColorC.text.trim(),
                              'secondary_color': secondaryColorC.text.trim(),
                              // Contact & Location
                              'branch_code': branchCodeC.text.trim(),
                              'district': districtC.text.trim(),
                              'taluk': talukC.text.trim(),
                              'address': addressC.text.trim(),
                              'contact_phone': contactPhoneC.text.trim(),
                              'contact_email': contactEmailC.text.trim(),
                              'voice_agent_number': voiceNumberC.text.trim(),
                            });

                            if (mounted) {
                              context
                                  .read<AuthBloc>()
                                  .add(UpdateAuthUser(updatedUser));
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text(
                                      'Profile & branding updated and saved to database!'),
                                  backgroundColor: AppTheme.accent,
                                ),
                              );
                              _loadProfile();
                            }
                          } catch (err) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content:
                                      Text('Failed to update profile: $err'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          } finally {
                            setDialogState(() => _isSaving = false);
                          }
                        }
                      },
                icon: _isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.save_rounded, size: 18),
                label: Text(_isSaving ? 'Saving...' : 'Save All Changes'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: AppLoadingState(
          style: AppLoadingStyle.detail,
          message: 'Loading profile...',
        ),
      );
    }

    final roleTitle =
        _role == 'super_admin'
            ? 'Super Admin'
            : _role == 'tenant_admin'
                ? 'Active District Collector'
                : _role == 'district_panchayat_officer'
                    ? 'Active District Panchayat Officer'
                    : _role == 'block_development_officer'
                        ? 'Active Block Development Officer'
                        : _role == 'executive_officer'
                            ? 'Active Executive Officer'
                            : _role == 'municipal_commissioner'
                                ? 'Active Municipal Commissioner'
                                : 'Active Panchayat Admin';
    final displayName = _officerName.isNotEmpty ? _officerName : (_email.isNotEmpty ? _email.split('@').first.toUpperCase() : 'Admin');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Colors.amber),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Could not load profile from server: $_error',
                      style: TextStyle(
                          fontSize: 12, color: Colors.amber.shade900),
                    ),
                  ),
                  TextButton(
                    onPressed: _loadProfile,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ],
          // Top Header Banner Card (responsive for mobile & desktop)
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 680;
              final infoColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        displayName,
                        style: TextStyle(
                          fontSize: isNarrow ? 19 : 22,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.check_circle,
                                size: 14, color: Colors.green),
                            const SizedBox(width: 4),
                            Text(
                              roleTitle,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.green.shade900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      if (_panchayatName.isNotEmpty) _panchayatName,
                      if (_district.isNotEmpty) _district,
                    ].join(' • '),
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary),
                  ),
                  if (_branchCode.isNotEmpty || _empCode.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (_branchCode.isNotEmpty) 'Branch: $_branchCode',
                        if (_empCode.isNotEmpty) 'Employee: $_empCode',
                      ].join(' • '),
                      style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                    ),
                  ],
                  if (_softwareNameTa.isNotEmpty || _softwareNameEn.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        [
                          if (_softwareNameTa.isNotEmpty) _softwareNameTa,
                          if (_softwareNameEn.isNotEmpty) _softwareNameEn,
                        ].join(' — '),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              );

              final actionButtons = Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _showEditProfileDialog,
                    icon: const Icon(Icons.edit_rounded, size: 17),
                    label: const Text('Edit Profile'),
                  ),
                  FilledButton.icon(
                    onPressed: () => context.go('/change-password'),
                    icon: const Icon(Icons.lock_reset_rounded, size: 17),
                    label: const Text('Update Password'),
                  ),
                ],
              );

              return Container(
                padding: EdgeInsets.all(isNarrow ? 16 : 24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.stroke),
                  boxShadow: AppTheme.softShadow,
                ),
                child: isNarrow
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _buildAvatarOrLogo(),
                              const SizedBox(width: 14),
                              Expanded(child: infoColumn),
                            ],
                          ),
                          const SizedBox(height: 14),
                          actionButtons,
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildAvatarOrLogo(),
                          const SizedBox(width: 20),
                          Expanded(child: infoColumn),
                          const SizedBox(width: 16),
                          actionButtons,
                        ],
                      ),
              );
            },
          ),
          const SizedBox(height: 20),

          // Simple, useful 2-section layout (Account + Jurisdiction)
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCol = constraints.maxWidth >= 760;
              final accountCard = _buildSimpleCard(
                title: 'Officer Account & Contact',
                icon: Icons.person_outline_rounded,
                rows: [
                  ('Officer Name', displayName, Icons.badge_outlined),
                  ('Email Address', _email.isNotEmpty ? _email : '—', Icons.email_outlined),
                  ('Role', roleTitle.replaceFirst('Active ', ''), Icons.verified_user_outlined),
                  if (_phone.isNotEmpty) ('Phone', _phone, Icons.phone_outlined),
                  if (_empCode.isNotEmpty) ('Employee Code', _empCode, Icons.qr_code_rounded),
                  if (_cadre.isNotEmpty) ('Cadre', _cadre, Icons.military_tech_outlined),
                  if (_designation.isNotEmpty) ('Designation', _designation, Icons.work_outline_rounded),
                ],
              );
              final orgCard = _buildSimpleCard(
                title: 'Jurisdiction & Office',
                icon: Icons.account_balance_outlined,
                rows: [
                  ('Local Body / Scope', _panchayatName.isNotEmpty ? _panchayatName : '—', Icons.location_city_rounded),
                  if (_branchCode.isNotEmpty) ('Branch Code', _branchCode, Icons.tag_rounded),
                  if (_district.isNotEmpty) ('District & State', '$_district, Tamil Nadu', Icons.map_outlined),
                  if (_taluk.isNotEmpty) ('Taluk / Block', _taluk, Icons.place_outlined),
                  if (_voiceAgentNumber.isNotEmpty) ('AI Voice Agent Line', _voiceAgentNumber, Icons.call_rounded),
                  if (_contactPhone.isNotEmpty) ('Office Phone', _contactPhone, Icons.support_agent_rounded),
                ],
              );

              if (!twoCol) {
                return Column(
                  children: [
                    accountCard,
                    const SizedBox(height: 16),
                    orgCard,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: accountCard),
                  const SizedBox(width: 16),
                  Expanded(child: orgCard),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSimpleCard({
    required String title,
    required IconData icon,
    required List<(String, String, IconData)> rows,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.stroke),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: AppTheme.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 8),
          for (final (label, val, rowIcon) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(rowIcon, size: 16, color: AppTheme.textMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          val,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAvatarOrLogo() {
    if (_photoUrl.isNotEmpty) {
      return CircleAvatar(
        radius: 40,
        backgroundImage: NetworkImage(ApiConfig.fileUrl(_photoUrl)),
        backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
      );
    }
    if (_logoUrl.isNotEmpty) {
      return Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.stroke),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.network(
            ApiConfig.fileUrl(_logoUrl),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _defaultLetterAvatar(),
          ),
        ),
      );
    }
    return _defaultLetterAvatar();
  }

  Widget _defaultLetterAvatar() {
    final letter = _officerName.isNotEmpty
        ? _officerName[0].toUpperCase()
        : (_panchayatName.isNotEmpty ? _panchayatName[0].toUpperCase() : 'P');
    return CircleAvatar(
      radius: 40,
      backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
      child: Text(
        letter,
        style: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.bold,
          color: AppTheme.primary,
        ),
      ),
    );
  }
}
