import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/session_store.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';
import 'attendance_screen.dart';
import 'company_hub_screen.dart';
import 'dashboard_screen.dart';
import 'discussions_screen.dart';
import 'fees_finance_screen.dart';
import 'leave_screen.dart';
import 'performance_training_screen.dart';
import 'profile_screen.dart';
import 'requests_complaints_screen.dart';
import 'tasks_submissions_screen.dart';

class _NavItem {
  final String key;
  final String label;
  final String shortLabel;
  final IconData icon;
  final IconData activeIcon;

  const _NavItem(this.key, this.label, this.shortLabel, this.icon, this.activeIcon);
}

const _allModules = <_NavItem>[
  _NavItem('dashboard', 'Dashboard', 'Home', Icons.dashboard_outlined, Icons.dashboard_rounded),
  _NavItem('attendance', 'Attendance', 'Clock', Icons.fingerprint_outlined, Icons.fingerprint_rounded),
  _NavItem('tasks', 'Tasks & Projects', 'Tasks', Icons.task_alt_outlined, Icons.task_alt_rounded),
  _NavItem('leave', 'Leaves', 'Leave', Icons.event_busy_outlined, Icons.event_busy_rounded),
  _NavItem('finance', 'Fees & Pay', 'Fees', Icons.account_balance_wallet_outlined,
      Icons.account_balance_wallet_rounded),
  _NavItem('requests', 'Requests & Help', 'Requests', Icons.support_agent_outlined,
      Icons.support_agent_rounded),
  _NavItem('performance', 'Goals & Skills', 'Goals', Icons.track_changes_outlined,
      Icons.track_changes_rounded),
  _NavItem('company', 'Company Hub', 'Team', Icons.groups_outlined, Icons.groups_rounded),
  _NavItem('discussions', 'Team Chat', 'Chat', Icons.chat_bubble_outline_rounded,
      Icons.chat_bubble_rounded),
  _NavItem('profile', 'My Profile', 'Profile', Icons.person_outline_rounded, Icons.person_rounded),
];

class HomeShell extends StatefulWidget {
  final SessionStore session;
  final ApiClient api;

  const HomeShell({
    super.key,
    required this.session,
    required this.api,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  String _currentKey = 'dashboard';

  _NavItem get _currentItem =>
      _allModules.firstWhere((e) => e.key == _currentKey, orElse: () => _allModules.first);

  void _navigateTo(String key) {
    if (_allModules.any((e) => e.key == key)) {
      setState(() => _currentKey = key);
    }
  }

  Widget _buildBody() {
    switch (_currentKey) {
      case 'attendance':
        return AttendanceScreen(session: widget.session, api: widget.api);
      case 'tasks':
        return TasksSubmissionsScreen(session: widget.session, api: widget.api);
      case 'leave':
        return LeaveScreen(api: widget.api);
      case 'finance':
        return FeesFinanceScreen(session: widget.session, api: widget.api);
      case 'requests':
        return RequestsComplaintsScreen(api: widget.api);
      case 'performance':
        return PerformanceTrainingScreen(session: widget.session, api: widget.api);
      case 'company':
        return CompanyHubScreen(api: widget.api);
      case 'discussions':
        return DiscussionsScreen(session: widget.session, api: widget.api);
      case 'profile':
        return ProfileScreen(session: widget.session, api: widget.api);
      case 'dashboard':
      default:
        return DashboardScreen(
          session: widget.session,
          api: widget.api,
          onNavigate: _navigateTo,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isTablet = constraints.maxWidth >= 840;
        final bottomKeys = const ['dashboard', 'attendance', 'tasks', 'discussions', 'profile'];
        final bottomItems =
            bottomKeys.map((k) => _allModules.firstWhere((m) => m.key == k)).toList();

        return Scaffold(
          backgroundColor: AppColors.bgLight,
          appBar: AppBar(
            backgroundColor: AppColors.navyDark,
            titleSpacing: isTablet ? 16 : 4,
            title: Row(
              children: [
                if (!isTablet)
                  Image.asset(
                    'assets/images/logo_wide.png',
                    height: 28,
                    fit: BoxFit.contain,
                  ),
                if (!isTablet) const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _currentItem.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                onPressed: () => _navigateTo('finance'),
                icon: const Icon(Icons.account_balance_wallet_outlined, size: 22),
                tooltip: 'Fees & Payslips',
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _navigateTo('profile'),
                  child: AvatarBadge(
                    name: widget.session.fullName,
                    imageUrl: widget.api.resolveUrl(widget.session.avatar),
                    radius: 16,
                  ),
                ),
              ),
            ],
          ),
          drawer: isTablet ? null : _buildDrawer(context),
          body: Row(
            children: [
              if (isTablet)
                Container(
                  width: 248,
                  color: AppColors.navyDark,
                  child: _buildNavColumn(onSelected: _navigateTo),
                ),
              Expanded(child: _buildBody()),
            ],
          ),
          bottomNavigationBar: isTablet
              ? null
              : _ExecutiveBottomBar(
                  items: bottomItems,
                  selectedKey: _currentKey,
                  onTap: _navigateTo,
                ),
        );
      },
    );
  }

  Drawer _buildDrawer(BuildContext context) {
    return Drawer(
      backgroundColor: AppColors.navyDark,
      child: SafeArea(
        child: _buildNavColumn(
          onSelected: (key) {
            Navigator.pop(context);
            _navigateTo(key);
          },
        ),
      ),
    );
  }

  Widget _buildNavColumn({required void Function(String key) onSelected}) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Image.asset('assets/images/logo_icon.png', height: 34, fit: BoxFit.contain),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              AvatarBadge(
                name: widget.session.fullName,
                imageUrl: widget.api.resolveUrl(widget.session.avatar),
                radius: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.session.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      '${Formatters.label(widget.session.role)} • ${widget.session.empCode}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Divider(color: Colors.white12, height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            children: _allModules.map((item) {
              final selected = _currentKey == item.key;
              return Container(
                margin: const EdgeInsets.only(bottom: 4),
                decoration: BoxDecoration(
                  color: selected ? AppColors.tealPrimary : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    selected ? item.activeIcon : item.icon,
                    color: selected ? Colors.white : Colors.white70,
                    size: 20,
                  ),
                  title: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  onTap: () => onSelected(item.key),
                ),
              );
            }).toList(),
          ),
        ),
        const Divider(color: Colors.white12, height: 1),
        ListTile(
          leading: const Icon(Icons.logout_rounded, color: Color(0xFFFCA5A5)),
          title: const Text(
            'Sign Out',
            style: TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w700),
          ),
          onTap: () => widget.session.logout(),
        ),
      ],
    );
  }
}

class _ExecutiveBottomBar extends StatelessWidget {
  final List<_NavItem> items;
  final String selectedKey;
  final void Function(String key) onTap;

  const _ExecutiveBottomBar({
    required this.items,
    required this.selectedKey,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.bgLight,
      child: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.navyDark,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: AppColors.navyDark.withValues(alpha: 0.25),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: items.map((item) {
              final active = item.key == selectedKey;
              return Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onTap(item.key),
                    borderRadius: BorderRadius.circular(16),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      decoration: BoxDecoration(
                        color: active ? AppColors.tealPrimary : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            active ? item.activeIcon : item.icon,
                            size: 21,
                            color: active ? Colors.white : Colors.white60,
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              item.shortLabel,
                              maxLines: 1,
                              style: TextStyle(
                                color: active ? Colors.white : Colors.white60,
                                fontSize: 10.5,
                                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}
