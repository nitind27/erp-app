import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/session_store.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';

class AttendanceScreen extends StatefulWidget {
  final SessionStore session;
  final ApiClient api;

  const AttendanceScreen({
    super.key,
    required this.session,
    required this.api,
  });

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  bool _loading = true;
  bool _submitting = false;
  bool _remoteApproved = false;
  String? _error;
  String? _geoError;
  Map<String, dynamic>? _today;
  List<Map<String, dynamic>> _logs = [];
  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _remoteApproved = widget.session.remoteAttendance;
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _load();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final empId = widget.session.employeeId;
      final res = await Future.wait([
        widget.api.get('/api/attendance'),
        if (empId != null && empId > 0)
          widget.api.get('/api/employees/$empId').catchError((_) => <String, dynamic>{})
        else
          Future.value(<String, dynamic>{}),
      ]);

      final rawList = (res[0]['attendance'] as List?) ?? const [];
      final logs = rawList.cast<Map<String, dynamic>>();
      final todayIso = Formatters.isoDate(DateTime.now());
      Map<String, dynamic>? todayRecord;
      for (final row in logs) {
        final d = (row['date'] ?? '').toString();
        if (d.startsWith(todayIso)) {
          todayRecord = row;
          break;
        }
      }

      var remoteAllowed = widget.session.remoteAttendance;
      final empData = res[1]['employee'];
      if (empData is Map<String, dynamic>) {
        remoteAllowed = empData['remoteAttendance'] == true || empData['remote_attendance'] == 1;
      }

      if (!mounted) return;
      setState(() {
        _logs = logs;
        _today = todayRecord;
        _remoteApproved = remoteAllowed;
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

  Future<Map<String, double>?> _resolveDeviceGps({required bool required}) async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      if (required) {
        throw ApiException('Location (GPS) is turned off. Enable GPS to mark office attendance.');
      }
      return null;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      if (required) {
        throw ApiException('Location permission denied. Allow GPS access in app settings.');
      }
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
    return {'latitude': pos.latitude, 'longitude': pos.longitude};
  }

  Future<void> _clockAction({required bool clockOut}) async {
    setState(() {
      _submitting = true;
      _geoError = null;
    });
    try {
      // Admin-controlled geo policy: if remoteApproved == false, GPS is mandatory & server verifies office radius
      final location = await _resolveDeviceGps(required: !_remoteApproved);
      final body = <String, dynamic>{
        'location': ?location,
      };
      final res = clockOut
          ? await widget.api.put('/api/attendance', body: body)
          : await widget.api.post('/api/attendance', body: body);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text((res['message'] ?? 'Attendance updated').toString())),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _geoError = e.message);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorStateView(message: _error!, onRetry: _load);

    final clockInVal = _today?['clockIn'] ?? _today?['clock_in'];
    final clockOutVal = _today?['clockOut'] ?? _today?['clock_out'];
    final hasClockIn = clockInVal != null && clockInVal.toString().isNotEmpty;
    final hasClockOut = clockOutVal != null && clockOutVal.toString().isNotEmpty;
    final worked = _today?['totalHours'] ?? _today?['total_hours'];

    final ymPrefix = Formatters.isoDate(DateTime.now()).substring(0, 7);
    final monthPresent = _logs.where((row) {
      final d = (row['date'] ?? '').toString();
      final s = (row['status'] ?? '').toString().toLowerCase();
      return d.startsWith(ymPrefix) && (s == 'present' || s == 'half_day');
    }).length;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        children: [
          ExecutiveCard(
            dark: true,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat('EEEE, dd MMM yyyy').format(_now),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              DateFormat('hh:mm:ss a').format(_now),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusBadge(
                      !hasClockIn
                          ? 'Not Checked In'
                          : hasClockOut
                              ? 'Shift Done'
                              : 'Active Shift',
                      color: Colors.white,
                      background: !hasClockIn
                          ? AppColors.amber
                          : hasClockOut
                              ? AppColors.tealPrimary
                              : AppColors.emerald,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _ShiftTimeBox(
                        label: 'Clock In',
                        value: Formatters.timeHHmm(clockInVal),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ShiftTimeBox(
                        label: 'Clock Out',
                        value: Formatters.timeHHmm(clockOutVal),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ShiftTimeBox(
                        label: 'Hours',
                        value: worked != null
                            ? '${Formatters.toDouble(worked).toStringAsFixed(1)}h'
                            : '—',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Read-only Admin Geo-Policy Status
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _remoteApproved ? Icons.public_rounded : Icons.location_on_rounded,
                        size: 18,
                        color: _remoteApproved
                            ? const Color(0xFF34D399)
                            : const Color(0xFF38BDF8),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _remoteApproved
                                  ? 'Remote Check-In Approved'
                                  : 'Office Geo-Fence Active',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              _remoteApproved
                                  ? 'Admin approved clock-in & clock-out from any location'
                                  : 'Admin requires office GPS location for clock-in & clock-out',
                              style: const TextStyle(color: Colors.white70, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_geoError != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.roseBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.location_off_rounded, color: AppColors.rose, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _geoError!,
                            style: const TextStyle(
                              color: AppColors.rose,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: (_submitting || hasClockIn)
                            ? null
                            : () => _clockAction(clockOut: false),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.emerald,
                          disabledBackgroundColor: Colors.white12,
                          disabledForegroundColor: Colors.white38,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: Text(
                          _submitting && !hasClockIn ? 'Checking In...' : 'Clock In',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: (_submitting || !hasClockIn || hasClockOut)
                            ? null
                            : () => _clockAction(clockOut: true),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.rose,
                          disabledBackgroundColor: Colors.white12,
                          disabledForegroundColor: Colors.white38,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: Text(
                          _submitting && hasClockIn ? 'Checking Out...' : 'Clock Out',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SectionHeader(
            title: 'Shift History (${_logs.length})',
            actionLabel: '$monthPresent days this month',
            onAction: _load,
          ),
          const SizedBox(height: 10),
          if (_logs.isEmpty)
            const EmptyStateView(
              icon: Icons.event_available_rounded,
              title: 'No Attendance Logs',
              subtitle: 'Your daily clock-in and clock-out entries will appear here.',
            )
          else
            ..._logs.map((row) {
              final inLoc = (row['clockInLocation'] ?? '').toString();
              final hrs = row['totalHours'];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ExecutiveCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 52,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.navyDark,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          Formatters.shortDate(row['date']),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'In ${Formatters.timeHHmm(row['clockIn'])} • Out ${Formatters.timeHHmm(row['clockOut'])}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if (hrs != null) '${Formatters.toDouble(hrs).toStringAsFixed(2)} hrs',
                                if (inLoc.isNotEmpty) 'GPS Verified',
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusBadge.fromStatus(row['status']?.toString()),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _ShiftTimeBox extends StatelessWidget {
  final String label;
  final String value;

  const _ShiftTimeBox({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white60, fontSize: 11),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
