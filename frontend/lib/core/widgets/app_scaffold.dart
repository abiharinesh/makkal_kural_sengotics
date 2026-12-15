import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:makkal_kural/app.dart';
import 'package:makkal_kural/config/app_theme.dart';
import 'package:makkal_kural/core/models/user_model.dart';
import 'package:makkal_kural/config/api_config.dart';
import 'package:makkal_kural/features/auth/bloc/auth_bloc.dart';
import 'package:makkal_kural/features/auth/bloc/auth_state.dart';
import 'package:makkal_kural/features/modules/branch_ops/data/panchayat_admin_repository.dart';
import 'package:makkal_kural/features/modules/admin/data/super_admin_repository.dart';
import 'package:makkal_kural/core/models/dashboard_insights_model.dart';
import 'package:makkal_kural/core/models/pole_model.dart';
import 'package:makkal_kural/core/navigation/role_navigation_config.dart';
import 'nav_guard.dart';
import 'pole_picker_dialog.dart';

class AppScaffold extends StatefulWidget {
  final String title;
  final Widget body;
  final String currentRoute;
  final UserModel user;
  final VoidCallback onLogout;
  final Widget? floatingActionButton;

  const AppScaffold({
    super.key,
    required this.title,
    required this.body,
    required this.currentRoute,
    required this.user,
    required this.onLogout,
    this.floatingActionButton,
  });

  @override
  State<AppScaffold> createState() => _AppScaffoldState();
}

class _AppScaffoldState extends State<AppScaffold> {
  late final TextEditingController _topSearchController;
  final GlobalKey _notificationIconKey = GlobalKey();
  final GlobalKey _mailIconKey = GlobalKey();
  final Set<String> _expandedNavGroups = <String>{};

  static bool _isWaterRoute(String route) => route.startsWith('/water');
  static bool _isPolesRoute(String route) =>
      route == '/poles' ||
      route.startsWith('/poles/') ||
      route == '/pole-management';
  static bool _isSolidWasteRoute(String route) =>
      route.startsWith('/municipality/solid-waste');
  static bool _isFacilitiesRoute(String route) => route.startsWith('/facilities');
  static bool _isLifecycleRoute(String route) =>
      route.startsWith('/asset-lifecycle');
  static bool _isVoiceAgentRoute(String route) =>
      route.startsWith('/voice-agent');

  @override
  void initState() {
    super.initState();
    _topSearchController = TextEditingController();
    if (_isWaterRoute(widget.currentRoute)) {
      _expandedNavGroups.add('/water');
    }
    if (_isPolesRoute(widget.currentRoute)) {
      _expandedNavGroups.add('/poles');
    }
    if (_isSolidWasteRoute(widget.currentRoute)) {
      _expandedNavGroups.add('/municipality/solid-waste');
    }
    if (_isFacilitiesRoute(widget.currentRoute)) {
      _expandedNavGroups.add('/facilities');
    }
    if (_isLifecycleRoute(widget.currentRoute)) {
      _expandedNavGroups.add('/asset-lifecycle');
    }
    if (_isVoiceAgentRoute(widget.currentRoute)) {
      _expandedNavGroups.add('/voice-agent');
    }
  }

  @override
  void didUpdateWidget(covariant AppScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isWaterRoute(widget.currentRoute) &&
        !_isWaterRoute(oldWidget.currentRoute)) {
      _expandedNavGroups.add('/water');
    }
    if (_isPolesRoute(widget.currentRoute) &&
        !_isPolesRoute(oldWidget.currentRoute)) {
      _expandedNavGroups.add('/poles');
    }
    if (_isSolidWasteRoute(widget.currentRoute) &&
        !_isSolidWasteRoute(oldWidget.currentRoute)) {
      _expandedNavGroups.add('/municipality/solid-waste');
    }
    if (_isFacilitiesRoute(widget.currentRoute) &&
        !_isFacilitiesRoute(oldWidget.currentRoute)) {
      _expandedNavGroups.add('/facilities');
    }
    if (_isLifecycleRoute(widget.currentRoute) &&
        !_isLifecycleRoute(oldWidget.currentRoute)) {
      _expandedNavGroups.add('/asset-lifecycle');
    }
    if (_isVoiceAgentRoute(widget.currentRoute) &&
        !_isVoiceAgentRoute(oldWidget.currentRoute)) {
      _expandedNavGroups.add('/voice-agent');
    }
  }

  @override
  void dispose() {
    _topSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 800;
    final customization = context.adminCustomizationProvider;

    return ListenableBuilder(
      listenable: customization,
      builder: (context, _) {
        final themeKey = ValueKey(
          '${customization.settings.themeMode}_'
          '${customization.settings.primaryColorValue}_'
          '${customization.settings.accentColorValue}',
        );

        if (isMobile) {
          final roleAccent = AppTheme.roleAccent(
            widget.user.role,
            branchName: widget.user.orgUnitName,
          );
          return Scaffold(
            backgroundColor: AppTheme.bgDark,
            appBar: AppBar(
              backgroundColor: AppTheme.bgCard,
              foregroundColor: AppTheme.textPrimary,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: Text(
                widget.title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                IconButton(
                  tooltip: 'Profile',
                  onPressed: () => context.go('/profile'),
                  icon: CircleAvatar(
                    radius: 13,
                    backgroundColor: roleAccent,
                    child: Text(
                      widget.user.email.isNotEmpty
                          ? widget.user.email[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.logout_rounded, color: AppTheme.textMuted),
                  onPressed: widget.onLogout,
                  tooltip: 'Logout',
                ),
              ],
            ),
            drawer: _buildDrawer(context),
            body: KeyedSubtree(
              key: themeKey,
              child: widget.body,
            ),
            floatingActionButton: widget.floatingActionButton,
          );
        }

        return Scaffold(
          backgroundColor: AppTheme.bgDark,
          body: Row(
            children: [
              RepaintBoundary(child: _buildSidebar(context)),
              Expanded(
                child: Column(
                  children: [
                    RepaintBoundary(child: _buildTopBar(context)),
                    Expanded(
                      child: RepaintBoundary(
                        child: KeyedSubtree(
                          key: themeKey,
                          child: widget.body,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          floatingActionButton: widget.floatingActionButton,
        );
      },
    );
  }

  /// Pick the nav route that is the longest prefix of [currentRoute].
  /// Returns null if no candidate matches.
  String? _activeRouteFor(Iterable<String?> routes, String currentRoute) {
    String? best;
    for (final r in routes) {
      if (r == null) continue;
      if (currentRoute == r || currentRoute.startsWith('$r/')) {
        if (best == null || r.length > best.length) best = r;
      }
    }
    return best;
  }

  /// The signed-in user, when the auth bloc has one.
  ///
  /// Read via `read` rather than `watch` in the route helpers below, which run
  /// during layout rather than build and must not register a dependency.
  UserModel? get _user {
    final state = context.read<AuthBloc>().state;
    return state is Authenticated ? state.user : widget.user;
  }

  /// Convenience: all nav routes reachable from the current sidebar.
  Iterable<String?> _allNavRoutes() =>
      RoleNavigationConfig.routesFrom(_user?.nav ?? const []);

  Widget _buildSidebar(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final user = authState is Authenticated ? authState.user : null;
    final rawName = user?.dynamicSoftwareName ?? '';
    final softwareName = (rawName.isEmpty || rawName.contains('ஊராட்சி') || rawName == 'Ooratchi Kural')
        ? 'Makkal Kural'
        : rawName;
    final tagline = user?.isPlatformAdmin == true
        ? 'Platform Operator (__system__)'
        : (user?.orgUnitName ?? 'Coimbatore District');
    final roleAccent = AppTheme.roleAccent(
      user?.role,
      branchName: user?.orgUnitName,
    );

    return Container(
      width: 248,
      decoration: BoxDecoration(
        color: AppTheme.sidebarBg,
        border: Border(right: BorderSide(color: AppTheme.sidebarSurface)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
            child: Row(
              children: [
                if (user?.logoUrl != null && user!.logoUrl!.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      ApiConfig.fileUrl(user.logoUrl),
                      height: 36,
                      width: 36,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: roleAccent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.account_balance_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: roleAccent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.account_balance_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        softwareName,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.sidebarText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        user?.orgUnitName ?? tagline,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.sidebarMuted,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: AppTheme.sidebarSurface),
          const SizedBox(height: 10),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                ..._getPrimaryNavItems(),
                ..._buildDynamicSections(),
              ],
            ),
          ),
          Divider(height: 1, color: AppTheme.sidebarSurface),
          InkWell(
            onTap: () => context.go('/profile'),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: roleAccent,
                    child: Text(
                      widget.user.email.isNotEmpty
                          ? widget.user.email[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.user.email,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.sidebarText,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          widget.user.displayRoleName,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppTheme.sidebarMuted,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.logout_rounded,
                      size: 18,
                      color: AppTheme.sidebarMuted,
                    ),
                    onPressed: widget.onLogout,
                    tooltip: 'Logout',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final user = _user;
    final roleAccent = AppTheme.roleAccent(
      user?.role,
      branchName: user?.orgUnitName,
    );
    final breadcrumb = user?.isPlatformAdmin == true
        ? 'System Root  >  Sengotics Platform Console  >  Super Admin'
        : 'Tamil Nadu  >  Coimbatore District  >  ${user?.orgUnitName ?? user?.displayRoleName ?? 'Dashboard'}';

    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        border: Border(bottom: BorderSide(color: AppTheme.stroke)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    breadcrumb,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppTheme.accent.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: AppTheme.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Live',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 220,
            height: 36,
            decoration: BoxDecoration(
              color: AppTheme.bgSurface,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppTheme.stroke),
            ),
            child: TextField(
              controller: _topSearchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _handleTopSearch(context),
              style: const TextStyle(fontSize: 12.5),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: 'Quick search...',
                hintStyle: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 16,
                  color: AppTheme.textMuted,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            key: _notificationIconKey,
            onPressed: () => _openActivityCenter(
              context,
              initialTab: 0,
              anchorKey: _notificationIconKey,
            ),
            icon: const Icon(Icons.notifications_none_rounded, size: 20),
            color: AppTheme.textMuted,
            tooltip: 'Notifications',
          ),
          IconButton(
            key: _mailIconKey,
            onPressed: () => _openActivityCenter(
              context,
              initialTab: 1,
              anchorKey: _mailIconKey,
            ),
            icon: const Icon(Icons.mail_outline_rounded, size: 19),
            color: AppTheme.textMuted,
            tooltip: 'Messages',
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: () => context.go('/profile'),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
              decoration: BoxDecoration(
                color: AppTheme.bgSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.stroke),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: roleAccent,
                    child: Text(
                      widget.user.email.isNotEmpty
                          ? widget.user.email[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    widget.user.displayRoleName,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final user = authState is Authenticated ? authState.user : widget.user;
    final rawName = user.dynamicSoftwareName;
    final softwareName = (rawName.isEmpty || rawName.contains('ஊராட்சி') || rawName == 'Ooratchi Kural')
        ? 'Makkal Kural'
        : rawName;
    final roleAccent = AppTheme.roleAccent(
      user.role,
      branchName: user.orgUnitName,
    );

    return Drawer(
      backgroundColor: AppTheme.sidebarBg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 28, 18, 16),
            child: Row(
              children: [
                if (user.logoUrl != null && user.logoUrl!.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      ApiConfig.fileUrl(user.logoUrl),
                      height: 36,
                      width: 36,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: roleAccent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.account_balance_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: roleAccent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.account_balance_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        softwareName,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.sidebarText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        user.orgUnitName ?? widget.user.email,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.sidebarMuted,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: AppTheme.sidebarSurface),
          const SizedBox(height: 10),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                ..._getPrimaryNavItems(),
                ..._buildDynamicSections(),
              ],
            ),
          ),
          Divider(height: 1, color: AppTheme.sidebarSurface),
          InkWell(
            onTap: () {
              Navigator.of(context).pop();
              context.go('/profile');
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: roleAccent,
                    child: Text(
                      widget.user.email.isNotEmpty
                          ? widget.user.email[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.user.email,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.sidebarText,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          widget.user.displayRoleName,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppTheme.sidebarMuted,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.logout_rounded,
                      size: 18,
                      color: AppTheme.sidebarMuted,
                    ),
                    onPressed: widget.onLogout,
                    tooltip: 'Logout',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ignore: unused_element
  String _formatRoleName(String role) {
    switch (role) {
      case 'super_admin': return 'Super Admin';
      case 'panchayat_admin': return 'Panchayat Admin';
      case 'municipal_commissioner': return 'Municipal Commissioner';
      case 'municipal_engineer': return 'Municipal Engineer';
      case 'revenue_officer': return 'Revenue Officer';
      case 'assistant_engineer': return 'Assistant Engineer';
      case 'health_officer': return 'Health Officer';
      case 'revenue_inspector': return 'Revenue Inspector';
      case 'junior_engineer': return 'Junior Engineer';
      case 'i3c_staff': return 'I3C Command Center';
      case 'contractor': return 'Contractor / Vendor';
      case 'citizen': return 'Citizen';
      case 'agent': return 'Field Agent';
      case 'electrician': return 'Electrician';
      case 'plumber': return 'Plumber';
      default: return role;
    }
  }

  static const _waterSubRoutes = <(String, String)>[
    ('/water', 'Unified Console'),
    ('/water/pipeline-grid', 'Pipeline Grid'),
    ('/water/tanks', 'Tanks & Borewells'),
    ('/water/flow-logs', 'Flow Logs'),
    ('/water/approvals', 'Infra Approvals'),
  ];

  static const _polesSubRoutes = <(String, String)>[
    ('/poles', 'Pole Console'),
    ('/poles/gis-map', 'GIS Pole Map'),
    ('/poles/faulty', 'Faulty & Outages'),
    ('/poles/qr-sheets', 'QR Sheets & Stickers'),
  ];

  static const _solidWasteSubRoutes = <(String, String)>[
    ('/municipality/solid-waste', 'Overview Console'),
    ('/municipality/solid-waste/bins', 'Bins & GIS Map'),
    ('/municipality/solid-waste/routes', 'Routes & Rounds'),
    ('/municipality/solid-waste/attendance', 'Crew Attendance'),
    ('/municipality/solid-waste/tags', 'QR & RFID Tags'),
  ];

  static const _facilitiesSubRoutes = [
    ('/facilities', 'All Facilities'),
    ('/facilities/parks', 'Public Parks'),
    ('/facilities/bus-stands', 'Bus Stands & Parking'),
    ('/facilities/halls-offices', 'Govt Offices & Halls'),
    ('/facilities/markets', 'Public Markets'),
    ('/facilities/condition-history', 'Condition & Repair History'),
  ];

  static const _lifecycleSubRoutes = [
    ('/asset-lifecycle', 'Lifecycle Matrix'),
    ('/asset-lifecycle/drinking-water', 'Drinking Water Points'),
    ('/asset-lifecycle/public-toilets', 'Public Toilets'),
    ('/asset-lifecycle/overhauls', 'Overhaul & Replacement'),
  ];

  static const _voiceAgentSubRoutes = [
    ('/voice-agent', 'Calls & Transcripts'),
    ('/voice-agent/routing', 'Bot & Applet Routing'),
  ];

  void _toggleNavGroup(String key) {
    setState(() {
      if (_expandedNavGroups.contains(key)) {
        _expandedNavGroups.remove(key);
      } else {
        _expandedNavGroups.add(key);
      }
    });
  }

  List<Widget> _navItemsFor(List<NavSpec> specs) {
    final active = _activeRouteFor(_allNavRoutes(), widget.currentRoute);
    final roleAccent = AppTheme.roleAccent(
      _user?.role,
      branchName: _user?.orgUnitName,
    );
    final widgets = <Widget>[];
    for (final s in specs) {
      if (s.route == '/water') {
        widgets.add(
          _ExpandableNavItem(
            icon: s.icon,
            label: s.label,
            inSection: _isWaterRoute(widget.currentRoute),
            expanded: _expandedNavGroups.contains('/water'),
            accentColor: roleAccent,
            currentRoute: widget.currentRoute,
            subRoutes: _waterSubRoutes,
            onToggleExpand: () => _toggleNavGroup('/water'),
          ),
        );
      } else if (s.route == '/poles' || s.route == '/pole-management') {
        widgets.add(
          _ExpandableNavItem(
            icon: s.icon,
            label: s.label,
            inSection: _isPolesRoute(widget.currentRoute),
            expanded: _expandedNavGroups.contains('/poles'),
            accentColor: roleAccent,
            currentRoute: widget.currentRoute == '/pole-management'
                ? '/poles'
                : widget.currentRoute,
            subRoutes: _polesSubRoutes,
            onToggleExpand: () => _toggleNavGroup('/poles'),
          ),
        );
      } else if (s.route == '/municipality/solid-waste') {
        widgets.add(
          _ExpandableNavItem(
            icon: s.icon,
            label: s.label,
            inSection: _isSolidWasteRoute(widget.currentRoute),
            expanded: _expandedNavGroups.contains('/municipality/solid-waste'),
            accentColor: roleAccent,
            currentRoute: widget.currentRoute,
            subRoutes: _solidWasteSubRoutes,
            onToggleExpand: () =>
                _toggleNavGroup('/municipality/solid-waste'),
          ),
        );
      } else if (s.route == '/facilities') {
        widgets.add(
          _ExpandableNavItem(
            icon: s.icon,
            label: s.label,
            inSection: _isFacilitiesRoute(widget.currentRoute),
            expanded: _expandedNavGroups.contains('/facilities'),
            accentColor: roleAccent,
            currentRoute: widget.currentRoute,
            subRoutes: _facilitiesSubRoutes,
            onToggleExpand: () => _toggleNavGroup('/facilities'),
          ),
        );
      } else if (s.route == '/asset-lifecycle') {
        widgets.add(
          _ExpandableNavItem(
            icon: s.icon,
            label: s.label,
            inSection: _isLifecycleRoute(widget.currentRoute),
            expanded: _expandedNavGroups.contains('/asset-lifecycle'),
            accentColor: roleAccent,
            currentRoute: widget.currentRoute,
            subRoutes: _lifecycleSubRoutes,
            onToggleExpand: () => _toggleNavGroup('/asset-lifecycle'),
          ),
        );
      } else if (s.route == '/voice-agent') {
        widgets.add(
          _ExpandableNavItem(
            icon: s.icon,
            label: s.label,
            inSection: _isVoiceAgentRoute(widget.currentRoute),
            expanded: _expandedNavGroups.contains('/voice-agent'),
            accentColor: roleAccent,
            currentRoute: widget.currentRoute,
            subRoutes: _voiceAgentSubRoutes,
            onToggleExpand: () => _toggleNavGroup('/voice-agent'),
          ),
        );
      } else {
        widgets.add(
          _NavItem(
            icon: s.icon,
            label: s.label,
            route: s.route,
            isActive: s.route != null && s.route == active,
            currentRoute: widget.currentRoute,
            accentColor: roleAccent,
          ),
        );
      }
    }
    return widgets;
  }

  /// The sidebar is fully grouped now — there is no separate ungrouped
  /// "primary" list above the sections, which is what used to let the two
  /// drift apart and show the same destination twice.
  List<Widget> _getPrimaryNavItems() => const [];

  /// Every group this role can reach, in catalogue order.
  List<Widget> _buildDynamicSections() {
    final widgets = <Widget>[];
    final sections = RoleNavigationConfig.sectionsFrom(_user?.nav ?? const []);

    for (final section in sections) {
      widgets.add(_navLabel(section.title));
      widgets.addAll(_navItemsFor(section.items));
      widgets.add(const SizedBox(height: 8));
    }
    return widgets;
  }

  Widget _navLabel(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: AppTheme.sidebarMuted,
        ),
      ),
    );
  }

  void _handleTopSearch(BuildContext context) {
    final term = _topSearchController.text.trim();
    const searchableRoutes = [
      '/search',
      '/complaints',
      '/agent/poles',
      '/electrician/jobs',
      '/plumber/jobs',
    ];
    final available = _allNavRoutes().whereType<String>().toSet();
    final route = searchableRoutes.firstWhere(
      (candidate) => available.any(
        (allowed) => candidate == allowed || candidate.startsWith('$allowed/'),
      ),
      orElse: () => RoleNavigationConfig.homeRouteFrom(widget.user.nav),
    );
    context.go(term.isEmpty ? route : '$route?q=${Uri.encodeComponent(term)}');
  }

  // ignore: unused_element
  void _handleNewComplaint(BuildContext context) {
    if (widget.user.hasPermission('complaints.write')) {
      _openNewComplaintFlow(context);
      return;
    }
    if (widget.user.hasPermission('street_lights.write') &&
        _allNavRoutes().contains('/agent/poles')) {
      context.go('/agent/poles/add');
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Your current permissions do not allow this action.')),
    );
  }

  Future<void> _openNewComplaintFlow(BuildContext context) async {
    try {
      final poles = await _loadPolesForRole();
      if (!context.mounted) return;
      final selectedPole = await showPolePickerDialog(
        context: context,
        poles: poles,
        title: 'Select Pole for New Complaint',
        confirmLabel: 'Continue',
      );
      if (!context.mounted || selectedPole == null) return;

      final payload = await showDialog<_ManualComplaintPayload>(
        context: context,
        builder: (_) => const _ManualComplaintFormDialog(),
      );
      if (!context.mounted || payload == null) return;

      await _createComplaintForRole(
        poleId: selectedPole.id,
        complaintType: payload.complaintType,
        description: payload.description,
        urgencyLevel: payload.urgencyLevel,
      );
      if (!context.mounted) return;
      context.go('/complaints');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Complaint created successfully.')),
      );
    } catch (err) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not create complaint: $err')),
      );
    }
  }

  Future<List<PoleModel>> _loadPolesForRole() async {
    if (widget.user.hasPermission('tenants.read')) {
      final raw = await SuperAdminRepository().listPoles();
      return raw
          .whereType<Map>()
          .map((j) => PoleModel.fromJson(Map<String, dynamic>.from(j)))
          .toList();
    }
    return PanchayatAdminRepository().listPoles();
  }

  Future<void> _createComplaintForRole({
    required int poleId,
    required String complaintType,
    required String description,
    String? urgencyLevel,
  }) async {
    if (widget.user.hasPermission('tenants.read')) {
      await SuperAdminRepository().createComplaint(
        poleId: poleId,
        complaintType: complaintType,
        description: description,
        urgencyLevel: urgencyLevel,
      );
      return;
    }
    await PanchayatAdminRepository().createComplaint(
      poleId: poleId,
      complaintType: complaintType,
      description: description,
      urgencyLevel: urgencyLevel,
    );
  }

  Future<void> _openActivityCenter(
    BuildContext context, {
    required int initialTab,
    required GlobalKey anchorKey,
  }) async {
    final dataFuture = _loadActivityData();

    final anchorCtx = anchorKey.currentContext;
    if (anchorCtx == null) {
      return;
    }

    final renderObject = anchorCtx.findRenderObject();
    if (renderObject is! RenderBox) {
      return;
    }

    final overlay = Overlay.of(context).context.findRenderObject();
    if (overlay is! RenderBox) {
      return;
    }

    const popupWidth = 420.0;
    const horizontalMargin = 12.0;
    const verticalGap = 8.0;
    final anchorTopLeft = renderObject.localToGlobal(Offset.zero, ancestor: overlay);
    final anchorBottomLeft = renderObject.localToGlobal(
      Offset(0, renderObject.size.height),
      ancestor: overlay,
    );

    final maxPopupWidth = overlay.size.width - (horizontalMargin * 2);
    final resolvedPopupWidth =
        maxPopupWidth < popupWidth ? maxPopupWidth.clamp(280.0, popupWidth) : popupWidth;
    final desiredLeft = anchorTopLeft.dx + renderObject.size.width - resolvedPopupWidth;
    final clampedLeft = desiredLeft.clamp(
      horizontalMargin,
      overlay.size.width - resolvedPopupWidth - horizontalMargin,
    );

    final maxPopupHeight = overlay.size.height * 0.72;
    final desiredTop = anchorBottomLeft.dy + verticalGap;
    final clampedTop = desiredTop.clamp(
      horizontalMargin,
      overlay.size.height - maxPopupHeight - horizontalMargin,
    );

    await showGeneralDialog<void>(
      context: context,
      barrierLabel: 'Close',
      barrierDismissible: true,
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (dialogContext, _, __) {
        return Stack(
          children: [
            Positioned(
              left: clampedLeft.toDouble(),
              top: clampedTop.toDouble(),
              width: resolvedPopupWidth.toDouble(),
              height: maxPopupHeight,
              child: Material(
                elevation: 8,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                color: AppTheme.bgCard,
                child: FutureBuilder<_TopBarActivityData>(
                  future: dataFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(
                        child: Text(
                          'Unable to load activity right now.',
                          style: TextStyle(color: Colors.red.shade700),
                        ),
                      );
                    }
                    final data = snapshot.data ?? const _TopBarActivityData.empty();
                    return DefaultTabController(
                      length: 2,
                      initialIndex: initialTab,
                      child: Column(
                        children: [
                          const SizedBox(height: 8),
                          const TabBar(
                            tabs: [
                              Tab(
                                icon: Icon(Icons.notifications_none_rounded),
                                text: 'Activity',
                              ),
                              Tab(
                                icon: Icon(Icons.mail_outline_rounded),
                                text: 'Messages',
                              ),
                            ],
                          ),
                          Expanded(
                            child: TabBarView(
                              children: [
                                _ActivityList(
                                  items: data.recentActivity,
                                  emptyMessage: data.emptyMessage,
                                ),
                                _CategoryList(
                                  items: data.byCategory,
                                  emptyMessage: data.emptyMessage,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<_TopBarActivityData> _loadActivityData() async {
    if (widget.user.hasPermission('tenants.read')) {
      final insights = await SuperAdminRepository().getDashboardInsights();
      return _TopBarActivityData.fromInsights(insights);
    }
    if (widget.user.hasPermission('dashboard.read')) {
      final insights = await PanchayatAdminRepository().getDashboardInsights();
      return _TopBarActivityData.fromInsights(insights);
    }
    return const _TopBarActivityData(
      recentActivity: [],
      byCategory: [],
      emptyMessage: 'Notifications and inbox are not enabled for this role yet.',
    );
  }
}

class _ManualComplaintPayload {
  final String complaintType;
  final String description;
  final String? urgencyLevel;

  const _ManualComplaintPayload({
    required this.complaintType,
    required this.description,
    this.urgencyLevel,
  });
}

class _ManualComplaintFormDialog extends StatefulWidget {
  const _ManualComplaintFormDialog();

  @override
  State<_ManualComplaintFormDialog> createState() =>
      _ManualComplaintFormDialogState();
}

class _ManualComplaintFormDialogState extends State<_ManualComplaintFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  String _complaintType = 'street_light';
  String _urgency = 'medium';

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New Complaint Details'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _complaintType,
                items: const [
                  DropdownMenuItem(
                    value: 'street_light',
                    child: Text('Street light issue'),
                  ),
                  DropdownMenuItem(
                    value: 'power_outage',
                    child: Text('Power outage'),
                  ),
                  DropdownMenuItem(
                    value: 'wire_damage',
                    child: Text('Wire damage'),
                  ),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged:
                    (v) => setState(() => _complaintType = v ?? 'street_light'),
                decoration: const InputDecoration(labelText: 'Complaint type'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _urgency,
                items: const [
                  DropdownMenuItem(value: 'low', child: Text('Low')),
                  DropdownMenuItem(value: 'medium', child: Text('Medium')),
                  DropdownMenuItem(value: 'high', child: Text('High')),
                ],
                onChanged: (v) => setState(() => _urgency = v ?? 'medium'),
                decoration: const InputDecoration(labelText: 'Urgency'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Issue description',
                  hintText: 'Describe the complaint',
                ),
                validator:
                    (v) =>
                        (v == null || v.trim().isEmpty)
                            ? 'Description is required'
                            : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(
              _ManualComplaintPayload(
                complaintType: _complaintType,
                description: _descriptionController.text.trim(),
                urgencyLevel: _urgency,
              ),
            );
          },
          child: const Text('Create Complaint'),
        ),
      ],
    );
  }
}

class _TopBarActivityData {
  final List<RecentActivityItem> recentActivity;
  final List<CategoryCount> byCategory;
  final String emptyMessage;

  const _TopBarActivityData({
    required this.recentActivity,
    required this.byCategory,
    required this.emptyMessage,
  });

  const _TopBarActivityData.empty()
      : recentActivity = const [],
        byCategory = const [],
        emptyMessage = 'No recent updates.';

  factory _TopBarActivityData.fromInsights(DashboardInsights insights) {
    return _TopBarActivityData(
      recentActivity: insights.recentActivity,
      byCategory: insights.byCategory,
      emptyMessage: 'No recent updates available.',
    );
  }
}

class _ActivityList extends StatelessWidget {
  final List<RecentActivityItem> items;
  final String emptyMessage;

  const _ActivityList({required this.items, required this.emptyMessage});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(child: Text(emptyMessage));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = items[index];
        return ListTile(
          leading: const Icon(Icons.circle_notifications_rounded),
          title: Text(item.title),
          subtitle: Text('${item.subtitle}\n${item.at}'),
          isThreeLine: true,
          onTap: () => context.go(
            '/complaints?q=${Uri.encodeComponent(item.complaintId.toString())}',
          ),
        );
      },
    );
  }
}

class _CategoryList extends StatelessWidget {
  final List<CategoryCount> items;
  final String emptyMessage;

  const _CategoryList({required this.items, required this.emptyMessage});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(child: Text(emptyMessage));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = items[index];
        return ListTile(
          leading: const Icon(Icons.mark_email_read_outlined),
          title: Text(item.label),
          trailing: Text(item.count.toString()),
          subtitle: const Text('Category summary from recent operations'),
        );
      },
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? route;
  final bool isActive;
  final String currentRoute;
  final Color accentColor;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.route,
    required this.isActive,
    required this.currentRoute,
    required this.accentColor,
  });

  bool get isEnabled => route != null;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () async {
            if (!isEnabled) {
              return;
            }
            if (currentRoute == route) {
              if (Scaffold.of(context).isDrawerOpen) {
                Navigator.of(context).pop();
              }
              return;
            }
            final canLeave = await NavGuard.instance.confirmLeave(context);
            if (!canLeave) return;
            if (!context.mounted) return;
            if (Scaffold.of(context).isDrawerOpen) {
              Navigator.of(context).pop();
            }
            context.go(route!);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9.5),
            decoration: BoxDecoration(
              color: isActive ? accentColor : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isActive
                      ? Colors.white
                      : isEnabled
                          ? AppTheme.sidebarMuted
                          : AppTheme.sidebarMuted.withValues(alpha: 0.45),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                      color: isActive
                          ? Colors.white
                          : isEnabled
                              ? AppTheme.sidebarText
                              : AppTheme.sidebarMuted.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandableNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool inSection;
  final bool expanded;
  final Color accentColor;
  final String currentRoute;
  final List<(String, String)> subRoutes;
  final VoidCallback onToggleExpand;

  const _ExpandableNavItem({
    required this.icon,
    required this.label,
    required this.inSection,
    required this.expanded,
    required this.accentColor,
    required this.currentRoute,
    required this.subRoutes,
    required this.onToggleExpand,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onToggleExpand,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9.5),
                decoration: BoxDecoration(
                  color: inSection
                      ? accentColor.withValues(alpha: 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color: inSection ? accentColor : AppTheme.sidebarMuted,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight:
                              inSection ? FontWeight.w600 : FontWeight.w500,
                          color: AppTheme.sidebarText,
                        ),
                      ),
                    ),
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.keyboard_arrow_right_rounded,
                      size: 16,
                      color: inSection ? accentColor : AppTheme.sidebarMuted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (expanded)
          Container(
            margin: const EdgeInsets.only(left: 20, bottom: 4),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: AppTheme.sidebarMuted.withValues(alpha: 0.35),
                  width: 1.2,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: subRoutes.map((sub) {
                final subActive = currentRoute == sub.$1;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () async {
                      if (currentRoute == sub.$1) {
                        if (Scaffold.of(context).isDrawerOpen) {
                          Navigator.of(context).pop();
                        }
                        return;
                      }
                      final canLeave =
                          await NavGuard.instance.confirmLeave(context);
                      if (!canLeave) return;
                      if (!context.mounted) return;
                      if (Scaffold.of(context).isDrawerOpen) {
                        Navigator.of(context).pop();
                      }
                      context.go(sub.$1);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7.5,
                      ),
                      decoration: BoxDecoration(
                        color: subActive ? accentColor : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              sub.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: subActive
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: subActive
                                    ? Colors.white
                                    : AppTheme.sidebarText
                                        .withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                          if (subActive)
                            const Icon(
                              Icons.circle,
                              size: 6,
                              color: Colors.white,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}
