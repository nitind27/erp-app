import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';

class LeaveScreen extends StatefulWidget {
  final ApiClient api;

  const LeaveScreen({super.key, required this.api});

  @override
  State<LeaveScreen> createState() => _LeaveScreenState();
}

class _LeaveScreenState extends State<LeaveScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _balances = [];
  List<Map<String, dynamic>> _types = [];
  List<Map<String, dynamic>> _leaves = [];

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
      final res = await Future.wait([
        widget.api.get('/flutter_api/leave/balance'),
        widget.api.get('/flutter_api/leave/types'),
        widget.api.get('/flutter_api/leave'),
      ]);
      if (!mounted) return;
      setState(() {
        _balances = ((res[0]['balance'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _types = ((res[1]['types'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _leaves = ((res[2]['leaves'] as List?) ?? const []).cast<Map<String, dynamic>>();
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

  Future<void> _openApplySheet() async {
    if (_types.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No active leave types configured.')),
      );
      return;
    }

    int selectedTypeId = Formatters.toInt(_types.first['id']);
    String durationType = 'full_day';
    String halfDaySlot = 'before_lunch';
    DateTime startDate = DateTime.now();
    DateTime endDate = DateTime.now();
    TimeOfDay startTime = const TimeOfDay(hour: 10, minute: 0);
    TimeOfDay endTime = const TimeOfDay(hour: 12, minute: 0);
    final reasonCtrl = TextEditingController();
    bool submitting = false;

    String fmtTime(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Apply for Leave',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  initialValue: selectedTypeId,
                  decoration: const InputDecoration(labelText: 'Leave Type'),
                  items: _types
                      .map(
                        (t) => DropdownMenuItem<int>(
                          value: Formatters.toInt(t['id']),
                          child: Text('${t['name']} (${t['code']})'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheetState(() => selectedTypeId = v);
                  },
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'full_day', label: Text('Full Day')),
                    ButtonSegment(value: 'half_day', label: Text('Half Day')),
                    ButtonSegment(value: 'hourly', label: Text('Hourly')),
                  ],
                  selected: {durationType},
                  onSelectionChanged: (s) {
                    setSheetState(() {
                      durationType = s.first;
                      if (durationType != 'full_day') {
                        endDate = startDate;
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: startDate,
                            firstDate: DateTime.now().subtract(const Duration(days: 30)),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (picked != null) {
                            setSheetState(() {
                              startDate = picked;
                              if (durationType != 'full_day' || endDate.isBefore(startDate)) {
                                endDate = startDate;
                              }
                            });
                          }
                        },
                        icon: const Icon(Icons.date_range, size: 17),
                        label: Text('From: ${Formatters.isoDate(startDate)}'),
                      ),
                    ),
                    if (durationType == 'full_day') ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: endDate.isBefore(startDate) ? startDate : endDate,
                              firstDate: startDate,
                              lastDate: DateTime.now().add(const Duration(days: 365)),
                            );
                            if (picked != null) {
                              setSheetState(() => endDate = picked);
                            }
                          },
                          icon: const Icon(Icons.event, size: 17),
                          label: Text('To: ${Formatters.isoDate(endDate)}'),
                        ),
                      ),
                    ],
                  ],
                ),
                if (durationType == 'half_day') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: halfDaySlot,
                    decoration: const InputDecoration(labelText: 'Half-Day Slot'),
                    items: const [
                      DropdownMenuItem(
                        value: 'before_lunch',
                        child: Text('Before Lunch (09:00 AM - 01:00 PM)'),
                      ),
                      DropdownMenuItem(
                        value: 'after_lunch',
                        child: Text('After Lunch (01:00 PM - 05:00 PM)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setSheetState(() => halfDaySlot = v);
                    },
                  ),
                ],
                if (durationType == 'hourly') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: startTime,
                            );
                            if (picked != null) setSheetState(() => startTime = picked);
                          },
                          child: Text('Start: ${fmtTime(startTime)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: endTime,
                            );
                            if (picked != null) setSheetState(() => endTime = picked);
                          },
                          child: Text('End: ${fmtTime(endTime)}'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Reason *',
                    hintText: 'Brief reason for leave...',
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          if (reasonCtrl.text.trim().isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('Please enter a reason')),
                            );
                            return;
                          }
                          setSheetState(() => submitting = true);
                          try {
                            await widget.api.post(
                              '/flutter_api/leave',
                              body: {
                                'leaveTypeId': selectedTypeId,
                                'startDate': Formatters.isoDate(startDate),
                                'endDate': Formatters.isoDate(
                                    durationType == 'full_day' ? endDate : startDate),
                                'durationType': durationType,
                                if (durationType == 'half_day') 'halfDaySlot': halfDaySlot,
                                if (durationType == 'hourly') ...{
                                  'startTime': fmtTime(startTime),
                                  'endTime': fmtTime(endTime),
                                },
                                'reason': reasonCtrl.text.trim(),
                              },
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Leave application submitted')),
                              );
                              await _load();
                            }
                          } on ApiException catch (e) {
                            setSheetState(() => submitting = false);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
                              );
                            }
                          }
                        },
                  child: Text(submitting ? 'Submitting...' : 'Submit Application'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorStateView(message: _error!, onRetry: _load);

    return Scaffold(
      backgroundColor: AppColors.bgLight,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.navyMid,
        foregroundColor: Colors.white,
        onPressed: _openApplySheet,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Apply Leave'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            const SectionHeader(title: 'Leave Balance'),
            const SizedBox(height: 10),
            if (_balances.isEmpty)
              const ExecutiveCard(
                child: Text(
                  'No leave quotas assigned yet for the current year.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var idx = 0; idx < _balances.length; idx++) ...[
                        SizedBox(
                          width: 175,
                          child: ExecutiveCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  (_balances[idx]['leaveTypeName'] ?? 'Leave').toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${Formatters.toDouble(_balances[idx]['availableDays']).toStringAsFixed(Formatters.toDouble(_balances[idx]['availableDays']) % 1 == 0 ? 0 : 1)} days left',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 17,
                                      color: AppColors.tealPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Used ${Formatters.toDouble(_balances[idx]['usedDays']).toStringAsFixed(1)} of ${Formatters.toDouble(_balances[idx]['totalDays']).toStringAsFixed(0)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (idx < _balances.length - 1) const SizedBox(width: 10),
                      ],
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 20),
            SectionHeader(title: 'Leave History (${_leaves.length})'),
            const SizedBox(height: 10),
            if (_leaves.isEmpty)
              const EmptyStateView(
                icon: Icons.event_note_rounded,
                title: 'No Leave Applications',
                subtitle: 'Tap Apply Leave whenever you need time off.',
              )
            else
              ..._leaves.map((l) {
                final dur = (l['durationType'] ?? 'full_day').toString();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ExecutiveCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${l['leaveTypeName'] ?? 'Leave'} (${l['leaveTypeCode'] ?? ''})',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                            ),
                            StatusBadge.fromStatus(l['status']?.toString()),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${Formatters.date(l['startDate'])} → ${Formatters.date(l['endDate'])} • ${Formatters.label(dur)}'
                              '${dur == 'hourly' ? ' (${l['totalHours']} hrs)' : ' (${l['totalDays']}d)'}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.tealPrimary,
                          ),
                        ),
                        if ((l['reason'] ?? '').toString().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            l['reason'].toString(),
                            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                          ),
                        ],
                        if ((l['rejectionReason'] ?? '').toString().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.roseBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'HR Note: ${l['rejectionReason']}',
                              style: const TextStyle(
                                color: AppColors.rose,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
