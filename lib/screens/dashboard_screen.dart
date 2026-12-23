import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/session_store.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';

class DashboardScreen extends StatefulWidget {
  final SessionStore session;
  final ApiClient api;
  final void Function(String routeKey) onNavigate;

  const DashboardScreen({
    super.key,
    required this.session,
    required this.api,
    required this.onNavigate,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _loading = true;
  String? _error;

  Map<String, dynamic> _flutterDash = const {};
  Map<String, dynamic> _overview = const {};
  Map<String, dynamic> _anniversaries = const {};
  List<Map<String, dynamic>> _attendance = const [];
  List<Map<String, dynamic>> _fees = const [];
  List<Map<String, dynamic>> _tasks = const [];
  List<Map<String, dynamic>> _requests = const [];
  List<Map<String, dynamic>> _projects = const [];
  int _payslipCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final flutterDash = await widget.api.get('/flutter_api/dashboard');
      final empId = widget.session.employeeId;

      final secondary = await Future.wait([
        widget.api.get('/api/dashboard/overview').catchError((_) => <String, dynamic>{}),
        widget.api.get('/api/attendance').catchError((_) => <String, dynamic>{}),
        widget.session.isIntern
            ? widget.api.get('/api/fees').catchError((_) => <String, dynamic>{})
            : widget.api.get('/api/payroll').catchError((_) => <String, dynamic>{}),
        widget.api.get('/api/tasks', query: {'limit': 10}).catchError((_) => <String, dynamic>{}),
        widget.api.get('/api/requests').catchError((_) => <String, dynamic>{}),
        widget.api.get('/api/projects').catchError((_) => <String, dynamic>{}),
        widget.api.get('/api/anniversaries').catchError((_) => <String, dynamic>{}),
        if (empId != null && empId > 0)
          widget.api.get('/api/employees/$empId').catchError((_) => <String, dynamic>{})
        else
          Future.value(<String, dynamic>{}),
      ]);

      final overview = secondary[0];
      final attRows =
          ((secondary[1]['attendance'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final financeRes = secondary[2];
      final feeRows = widget.session.isIntern
          ? ((financeRes['fees'] as List?) ?? const []).cast<Map<String, dynamic>>()
          : ((overview['myInternFees'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final payslips = !widget.session.isIntern
          ? ((financeRes['records'] as List?) ?? const []).length
          : Formatters.toInt(overview['myPayslipsCount']);
      final taskRows =
          ((secondary[3]['tasks'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final requestRows =
          ((secondary[4]['requests'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final rawProjectRows =
          ((secondary[5]['projects'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final assignedProjectIds = taskRows
          .map((t) => Formatters.toInt(t['projectId'] ?? t['project_id']))
          .where((id) => id > 0)
          .toSet();
      final projectRows = (widget.session.role == 'employee' || widget.session.role == 'intern')
          ? rawProjectRows
              .where((p) => assignedProjectIds.contains(Formatters.toInt(p['id'])))
              .toList()
          : rawProjectRows;
      final anniversaries = secondary[6];
      final empRes = secondary[7]['employee'];

      final dashUser = flutterDash['user'];
      if (dashUser is Map<String, dynamic>) {
        final mergedUser = Map<String, dynamic>.from(widget.session.user ?? {});
        mergedUser.addAll(dashUser);
        if (empRes is Map<String, dynamic> && mergedUser['employee'] is Map<String, dynamic>) {
          (mergedUser['employee'] as Map<String, dynamic>).addAll(empRes);
        }
        await widget.session.updateUser(mergedUser);
      }

      if (!mounted) return;
      setState(() {
        _flutterDash = flutterDash;
        _overview = overview;
        _attendance = attRows;
        _fees = feeRows;
        _payslipCount = payslips;
        _tasks = taskRows.isNotEmpty
            ? taskRows
            : ((overview['recentTasks'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _requests = requestRows.isNotEmpty
            ? requestRows
            : ((overview['recentRequests'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _projects = projectRows;
        _anniversaries = anniversaries;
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
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorStateView(message: _error!, onRetry: _load);

    final myStats = (_overview['myStats'] as Map<String, dynamic>?) ?? const {};
    final taskStats = (_flutterDash['myTasksStats'] as Map<String, dynamic>?) ?? const {};
    final todayAtt = (_flutterDash['todayAttendance'] as Map<String, dynamic>?) ??
        (_overview['todayAttendance'] as Map<String, dynamic>?);

    final clockInVal = todayAtt?['clockIn'] ?? todayAtt?['clock_in'];
    final clockOutVal = todayAtt?['clockOut'] ?? todayAtt?['clock_out'];
    final hasClockIn = todayAtt?['hasClockedIn'] == true || clockInVal != null;
    final hasClockOut = todayAtt?['hasClockedOut'] == true || clockOutVal != null;
    final shiftHours = todayAtt?['totalHours'] ?? todayAtt?['total_hours'];

    final shiftLabel = !hasClockIn
        ? 'Not Clocked In'
        : hasClockOut
            ? 'Shift Completed'
            : 'Active Shift';

    final ymPrefix = Formatters.isoDate(DateTime.now()).substring(0, 7);
    final computedPresent = _attendance.where((row) {
      final d = (row['date'] ?? '').toString();
      final s = (row['status'] ?? '').toString().toLowerCase();
      return d.startsWith(ymPrefix) && (s == 'present' || s == 'half_day');
    }).length;
    final monthPresent = myStats.containsKey('monthPresentDays')
        ? Formatters.toInt(myStats['monthPresentDays'])
        : computedPresent;

    final openTasksCount = taskStats.isNotEmpty
        ? Formatters.toInt(taskStats['todo']) + Formatters.toInt(taskStats['inProgress'])
        : Formatters.toInt(myStats['activeTasks']);
    final doneTasksCount = taskStats.isNotEmpty
        ? Formatters.toInt(taskStats['done'])
        : Formatters.toInt(myStats['completedTasks']);

    final pendingLeavesCount = _flutterDash.containsKey('pendingLeaveCount')
        ? Formatters.toInt(_flutterDash['pendingLeaveCount'])
        : Formatters.toInt(myStats['pendingLeaves']);

    final pendingFeeTotal = _fees.fold<double>(
      0,
      (sum, f) => sum + Formatters.toDouble(f['remainingAmount'] ?? f['remaining_amount']),
    );

    final leaveBalance = (_flutterDash['leaveBalance'] as List?) ?? const [];
    final holidays = ((_flutterDash['upcomingHolidays'] as List?) ??
            (_overview['upcomingHolidays'] as List?) ??
            const [])
        .cast<Map<String, dynamic>>();
    final studentCourses = (_overview['myStudentRecords'] as List?) ?? const [];
    final birthdays = (_anniversaries['birthdays'] as List?) ?? const [];
    final workAnnivs = (_anniversaries['workAnniversaries'] as List?) ?? const [];

    final serverReminders = (_overview['reminders'] as List?) ?? const [];
    final reminders = <Map<String, String>>[
      for (final r in serverReminders)
        if (r is Map<String, dynamic>)
          {
            'title': (r['title'] ?? r['message'] ?? '').toString(),
            'route': (r['href'] ?? '').toString(),
          },
      if (serverReminders.isEmpty && !hasClockIn)
        {'title': "You haven't clocked in today", 'route': 'attendance'},
      if (serverReminders.isEmpty && widget.session.isIntern && pendingFeeTotal > 0)
        {'title': 'Pending Internship Fee: ${Formatters.inr(pendingFeeTotal)}', 'route': 'finance'},
      if (serverReminders.isEmpty && openTasksCount > 0)
        {'title': '$openTasksCount open task(s) assigned', 'route': 'tasks'},
    ];

    final kpiCards = [
      KpiTile(
        title: 'Present Days',
        value: '$monthPresent',
        subtitle: '${_attendance.length} logs total',
        icon: Icons.fingerprint_rounded,
        accent: AppColors.emerald,
        onTap: () => widget.onNavigate('attendance'),
      ),
      KpiTile(
        title: 'Open Tasks',
        value: '$openTasksCount',
        subtitle: '$doneTasksCount completed',
        icon: Icons.task_alt_rounded,
        accent: AppColors.tealPrimary,
        onTap: () => widget.onNavigate('tasks'),
      ),
      KpiTile(
        title: 'Pending Leaves',
        value: '$pendingLeavesCount',
        subtitle: 'Awaiting HR',
        icon: Icons.event_busy_rounded,
        accent: AppColors.amber,
        onTap: () => widget.onNavigate('leave'),
      ),
      KpiTile(
        title: widget.session.isIntern ? 'Fee Balance' : 'Payslips',
        value: widget.session.isIntern ? Formatters.inr(pendingFeeTotal) : '$_payslipCount',
        subtitle: widget.session.isIntern ? 'Remaining fees' : 'Salary records',
        icon: widget.session.isIntern ? Icons.school_rounded : Icons.payments_outlined,
        accent: AppColors.indigo,
        onTap: () => widget.onNavigate('finance'),
      ),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cols = constraints.maxWidth >= 760 ? 4 : 2;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              // Executive Dark Hero Card
              ExecutiveCard(
                dark: true,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AvatarBadge(
                          name: widget.session.fullName,
                          imageUrl: widget.api.resolveUrl(widget.session.avatar),
                          radius: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Welcome, ${widget.session.fullName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${widget.session.empCode} • ${widget.session.designation.isNotEmpty ? widget.session.designation : Formatters.label(widget.session.role)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        StatusBadge(
                          widget.session.isIntern ? 'INTERN / STUDENT' : 'EMPLOYEE',
                          color: Colors.white,
                          background: AppColors.tealPrimary,
                        ),
                        StatusBadge(
                          widget.session.remoteAttendance
                              ? 'Remote Attendance Approved'
                              : 'Office Geo-Fence',
                          color: Colors.white,
                          background: Colors.white12,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            hasClockIn && !hasClockOut
                                ? Icons.verified_rounded
                                : Icons.access_time_filled_rounded,
                            color: hasClockIn && !hasClockOut
                                ? const Color(0xFF34D399)
                                : const Color(0xFF38BDF8),
                            size: 24,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Today's Shift: $shiftLabel",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  hasClockIn
                                      ? 'In ${Formatters.timeHHmm(clockInVal)}'
                                          '${hasClockOut ? ' • Out ${Formatters.timeHHmm(clockOutVal)}' : ''}'
                                          '${shiftHours != null ? ' • ${Formatters.toDouble(shiftHours).toStringAsFixed(2)}h' : ''}'
                                      : 'Tap Clock In to record your shift',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: () => widget.onNavigate('attendance'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.tealBright,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                            child: Text(
                              !hasClockIn
                                  ? 'Clock In'
                                  : hasClockOut
                                      ? 'Logs'
                                      : 'Clock Out',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              if (reminders.isNotEmpty) ...[
                const SizedBox(height: 16),
                const SectionHeader(title: 'Smart Reminders'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: reminders.map((r) {
                    return ActionChip(
                      avatar: const Icon(Icons.notifications_active_outlined,
                          size: 16, color: AppColors.amber),
                      label: Text(
                        r['title'] ?? '',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      backgroundColor: AppColors.amberBg,
                      side: BorderSide(color: AppColors.amber.withValues(alpha: 0.28)),
                      onPressed: () {
                        final link = r['route'] ?? '';
                        if (link.contains('attendance')) {
                          widget.onNavigate('attendance');
                        } else if (link.contains('task')) {
                          widget.onNavigate('tasks');
                        } else if (link.contains('fee') || link.contains('finance')) {
                          widget.onNavigate('finance');
                        } else if (link.contains('leave')) {
                          widget.onNavigate('leave');
                        }
                      },
                    );
                  }).toList(),
                ),
              ],

              const SizedBox(height: 18),
              const SectionHeader(title: 'Workspace Overview'),
              const SizedBox(height: 10),

              // IntrinsicHeight rows prevent ANY card vertical overflow on narrow or large-font devices
              if (cols == 4)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < kpiCards.length; i++) ...[
                        Expanded(child: kpiCards[i]),
                        if (i < kpiCards.length - 1) const SizedBox(width: 10),
                      ],
                    ],
                  ),
                )
              else ...[
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: kpiCards[0]),
                      const SizedBox(width: 10),
                      Expanded(child: kpiCards[1]),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: kpiCards[2]),
                      const SizedBox(width: 10),
                      Expanded(child: kpiCards[3]),
                    ],
                  ),
                ),
              ],

              if (leaveBalance.isNotEmpty) ...[
                const SizedBox(height: 18),
                SectionHeader(
                  title: 'Leave Balances',
                  actionLabel: 'Apply Leave',
                  onAction: () => widget.onNavigate('leave'),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var idx = 0; idx < leaveBalance.length; idx++) ...[
                          Builder(builder: (_) {
                            final b = leaveBalance[idx] as Map<String, dynamic>;
                            final name =
                                (b['leaveTypeName'] ?? b['leaveType'] ?? b['code'] ?? 'Leave')
                                    .toString();
                            final avail = Formatters.toDouble(b['availableDays'] ?? b['available']);
                            final total = Formatters.toDouble(b['totalDays'] ?? b['total']);
                            return SizedBox(
                              width: 160,
                              child: ExecutiveCard(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '${avail.toStringAsFixed(avail % 1 == 0 ? 0 : 1)} / ${total.toStringAsFixed(0)} days',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                          if (idx < leaveBalance.length - 1) const SizedBox(width: 10),
                        ],
                      ],
                    ),
                  ),
                ),
              ],

              if (_fees.isNotEmpty || studentCourses.isNotEmpty) ...[
                const SizedBox(height: 18),
                SectionHeader(
                  title: 'Academy & Intern Fees',
                  actionLabel: 'View Receipts',
                  onAction: () => widget.onNavigate('finance'),
                ),
                const SizedBox(height: 8),
                ..._fees.take(2).map((f) {
                  final total = Formatters.toDouble(f['totalFees'] ?? f['total_fees']);
                  final paid = Formatters.toDouble(f['paidAmount'] ?? f['paid_amount']);
                  final rem = Formatters.toDouble(f['remainingAmount'] ?? f['remaining_amount']);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ExecutiveCard(
                      onTap: () => widget.onNavigate('finance'),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.indigoBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.account_balance_wallet_outlined,
                                color: AppColors.indigo),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Internship Program Fees',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Paid ${Formatters.inr(paid)} of ${Formatters.inr(total)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                Formatters.inr(rem),
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: rem > 0 ? AppColors.rose : AppColors.emerald,
                                ),
                              ),
                              Text(
                                rem > 0 ? 'Due' : 'Paid',
                                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],

              const SizedBox(height: 18),
              SectionHeader(
                title: 'Recent Assigned Tasks',
                actionLabel: 'All Tasks',
                onAction: () => widget.onNavigate('tasks'),
              ),
              const SizedBox(height: 8),
              if (_tasks.isEmpty)
                const ExecutiveCard(
                  child: Text(
                    'No active tasks assigned yet.',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                )
              else
                ..._tasks.take(4).map((t) {
                  final projectName = (t['projectName'] ?? t['project_name'] ?? 'General').toString();
                  final due = t['dueDate'] ?? t['due_date'];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ExecutiveCard(
                      onTap: () => widget.onNavigate('tasks'),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (t['title'] ?? '').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '$projectName • Due ${Formatters.date(due)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusBadge.fromStatus(t['status']?.toString()),
                        ],
                      ),
                    ),
                  );
                }),

              if (_projects.isNotEmpty) ...[
                const SizedBox(height: 18),
                SectionHeader(
                  title: 'Active Projects (${_projects.length})',
                  actionLabel: 'Projects',
                  onAction: () => widget.onNavigate('tasks'),
                ),
                const SizedBox(height: 8),
                ..._projects.take(3).map((p) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ExecutiveCard(
                      onTap: () => widget.onNavigate('tasks'),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: AppColors.borderSlate),
                            ),
                            child: const Icon(Icons.folder_copy_outlined,
                                size: 18, color: AppColors.tealPrimary),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (p['name'] ?? '').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                                Text(
                                  '${p['projectCode'] ?? ''} • PM: ${p['managerName'] ?? '—'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusBadge.fromStatus(p['status']?.toString()),
                        ],
                      ),
                    ),
                  );
                }),
              ],

              if (_requests.isNotEmpty) ...[
                const SizedBox(height: 18),
                SectionHeader(
                  title: 'My Recent Requests',
                  actionLabel: 'Manage',
                  onAction: () => widget.onNavigate('requests'),
                ),
                const SizedBox(height: 8),
                ..._requests.take(3).map((r) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ExecutiveCard(
                      onTap: () => widget.onNavigate('requests'),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (r['subject'] ?? '').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                                Text(
                                  Formatters.label((r['type'] ?? r['request_type'])?.toString()),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusBadge.fromStatus(r['status']?.toString()),
                        ],
                      ),
                    ),
                  );
                }),
              ],

              if (holidays.isNotEmpty) ...[
                const SizedBox(height: 18),
                SectionHeader(
                  title: 'Upcoming Holidays',
                  actionLabel: 'Calendar',
                  onAction: () => widget.onNavigate('company'),
                ),
                const SizedBox(height: 8),
                ...holidays.take(3).map((h) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ExecutiveCard(
                      padding: const EdgeInsets.all(13),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.navyDark,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              Formatters.shortDate(h['startDate'] ?? h['start_date']),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              (h['title'] ?? '').toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],

              if (birthdays.isNotEmpty || workAnnivs.isNotEmpty) ...[
                const SizedBox(height: 18),
                const SectionHeader(title: 'Upcoming Celebrations'),
                const SizedBox(height: 8),
                ExecutiveCard(
                  child: Column(
                    children: [
                      ...birthdays.take(3).map((item) {
                        final b = item as Map<String, dynamic>;
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(
                            backgroundColor: AppColors.amberBg,
                            child: Icon(Icons.cake_outlined, color: AppColors.amber, size: 18),
                          ),
                          title: Text(
                            '${b['firstName'] ?? b['first_name'] ?? ''} ${b['lastName'] ?? b['last_name'] ?? ''}'
                                .trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          subtitle: Text(
                            'Birthday • ${(b['department'] ?? 'Team').toString()}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: StatusBadge(
                            Formatters.toInt(b['daysUntil']) == 0
                                ? 'Today!'
                                : 'In ${b['daysUntil']}d',
                            color: AppColors.amber,
                            background: AppColors.amberBg,
                          ),
                        );
                      }),
                      ...workAnnivs.take(2).map((item) {
                        final a = item as Map<String, dynamic>;
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const CircleAvatar(
                            backgroundColor: AppColors.tealSoft,
                            child: Icon(Icons.workspace_premium_outlined,
                                color: AppColors.tealPrimary, size: 18),
                          ),
                          title: Text(
                            '${a['firstName'] ?? a['first_name'] ?? ''} ${a['lastName'] ?? a['last_name'] ?? ''}'
                                .trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          subtitle: Text(
                            '${a['yearsOfService'] ?? 1} yr Work Anniversary',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: StatusBadge(
                            Formatters.toInt(a['daysUntil']) == 0
                                ? 'Today!'
                                : 'In ${a['daysUntil']}d',
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
