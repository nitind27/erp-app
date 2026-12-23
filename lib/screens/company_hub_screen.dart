import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';

class CompanyHubScreen extends StatefulWidget {
  final ApiClient api;

  const CompanyHubScreen({super.key, required this.api});

  @override
  State<CompanyHubScreen> createState() => _CompanyHubScreenState();
}

class _CompanyHubScreenState extends State<CompanyHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _holidays = [];
  List<Map<String, dynamic>> _achievements = [];
  List<Map<String, dynamic>> _team = [];
  List<Map<String, dynamic>> _assets = [];
  final TextEditingController _teamSearchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _teamSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        widget.api.get('/api/holidays').catchError((_) => widget.api.get('/flutter_api/holidays')),
        widget.api
            .get('/api/achievements')
            .catchError((_) => widget.api.get('/flutter_api/achievements')),
        widget.api.get('/api/users/contacts').catchError((_) => <String, dynamic>{}),
        widget.api.get('/api/assets').catchError((_) => <String, dynamic>{}),
      ]);
      if (!mounted) return;
      setState(() {
        _holidays = ((res[0]['holidays'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _achievements =
            ((res[1]['achievements'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _team = ((res[2]['contacts'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _assets = ((res[3]['assets'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _teamSearchCtrl.text.trim().toLowerCase();
    final filteredTeam = q.isEmpty
        ? _team
        : _team
            .where((m) =>
                (m['name'] ?? '').toString().toLowerCase().contains(q) ||
                (m['department'] ?? '').toString().toLowerCase().contains(q) ||
                (m['designation'] ?? '').toString().toLowerCase().contains(q))
            .toList();

    return Column(
      children: [
        Container(
          color: AppColors.surfaceWhite,
          child: TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.tealPrimary,
            unselectedLabelColor: AppColors.textMuted,
            indicatorColor: AppColors.tealPrimary,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            tabs: [
              Tab(text: 'Holidays (${_holidays.length})'),
              Tab(text: 'Achievements (${_achievements.length})'),
              Tab(text: 'Team (${_team.length})'),
              Tab(text: 'My Assets (${_assets.length})'),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ErrorStateView(message: _error!, onRetry: _load)
                  : TabBarView(
                      controller: _tabs,
                      children: [
                        _buildHolidaysTab(),
                        _buildAchievementsTab(),
                        _buildTeamTab(filteredTeam),
                        _buildAssetsTab(),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buildHolidaysTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: _holidays.isEmpty
          ? ListView(
              children: const [
                EmptyStateView(
                  icon: Icons.celebration_outlined,
                  title: 'No Holidays Listed',
                  subtitle: 'Upcoming company holidays will be listed here.',
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              itemCount: _holidays.length,
              itemBuilder: (_, idx) {
                final h = _holidays[idx];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ExecutiveCard(
                    child: Row(
                      children: [
                        Container(
                          width: 54,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.navyDark,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            Formatters.shortDate(h['startDate'] ?? h['start_date']),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (h['title'] ?? '').toString(),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                              if ((h['description'] ?? '').toString().isNotEmpty)
                                Text(
                                  h['description'].toString(),
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                                ),
                            ],
                          ),
                        ),
                        if (h['isOptional'] == true || h['is_optional'] == 1)
                          const StatusBadge('Optional'),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildAchievementsTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: _achievements.isEmpty
          ? ListView(
              children: const [
                EmptyStateView(
                  icon: Icons.emoji_events_outlined,
                  title: 'No Achievements Yet',
                  subtitle: 'Team kudos and recognition awards appear here.',
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              itemCount: _achievements.length,
              itemBuilder: (_, idx) {
                final a = _achievements[idx];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ExecutiveCard(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: AppColors.amberBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.emoji_events_rounded, color: AppColors.amber),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (a['title'] ?? '').toString(),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                              if ((a['employeeName'] ?? '').toString().isNotEmpty)
                                Text(
                                  '${a['employeeName']} • ${Formatters.date(a['awardedOn'] ?? a['awarded_on'])}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.tealPrimary,
                                      fontWeight: FontWeight.w600),
                                ),
                              if ((a['description'] ?? '').toString().isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  a['description'].toString(),
                                  style: const TextStyle(
                                      fontSize: 12.5, color: AppColors.textSecondary),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (a['points'] != null && Formatters.toInt(a['points']) > 0)
                          StatusBadge('+${a['points']} pts'),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildTeamTab(List<Map<String, dynamic>> filteredTeam) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: TextField(
            controller: _teamSearchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Search team by name, role, or department...',
              prefixIcon: Icon(Icons.search),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: filteredTeam.isEmpty
                ? ListView(
                    children: const [
                      EmptyStateView(
                        icon: Icons.groups_outlined,
                        title: 'No Team Members Found',
                        subtitle: 'Company staff & intern directory appears here.',
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    itemCount: filteredTeam.length,
                    itemBuilder: (_, idx) {
                      final m = filteredTeam[idx];
                      final role = Formatters.label(m['role']?.toString());
                      final dept = (m['department'] ?? '').toString();
                      final desig = (m['designation'] ?? '').toString();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ExecutiveCard(
                          padding: const EdgeInsets.all(13),
                          child: Row(
                            children: [
                              AvatarBadge(name: (m['name'] ?? '').toString(), radius: 20),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (m['name'] ?? '').toString(),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800, fontSize: 14.5),
                                    ),
                                    Text(
                                      [if (desig.isNotEmpty) desig, if (dept.isNotEmpty) dept]
                                          .join(' • '),
                                      style: const TextStyle(
                                          fontSize: 12, color: AppColors.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              StatusBadge(role),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildAssetsTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: _assets.isEmpty
          ? ListView(
              children: const [
                EmptyStateView(
                  icon: Icons.devices_other_rounded,
                  title: 'No Assets Assigned',
                  subtitle: 'Company laptops, phones, or equipment issued to you appear here.',
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              itemCount: _assets.length,
              itemBuilder: (_, idx) {
                final asset = _assets[idx];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ExecutiveCard(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: AppColors.tealSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.laptop_mac_rounded, color: AppColors.tealPrimary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (asset['name'] ?? asset['asset_name'] ?? 'Company Asset').toString(),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                              Text(
                                '${asset['asset_tag'] ?? asset['serial_number'] ?? 'No Tag'} • ${asset['category'] ?? ''}',
                                style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        StatusBadge.fromStatus(asset['status']?.toString()),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
