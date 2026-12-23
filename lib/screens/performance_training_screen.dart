import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/session_store.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';

class PerformanceTrainingScreen extends StatefulWidget {
  final SessionStore session;
  final ApiClient api;

  const PerformanceTrainingScreen({
    super.key,
    required this.session,
    required this.api,
  });

  @override
  State<PerformanceTrainingScreen> createState() => _PerformanceTrainingScreenState();
}

class _PerformanceTrainingScreenState extends State<PerformanceTrainingScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _goals = [];
  List<Map<String, dynamic>> _reviews = [];
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _certs = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _tabs.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        widget.api.get('/api/performance/goals', query: {'limit': 50}),
        widget.api.get('/api/performance/reviews', query: {'limit': 25}),
        widget.api.get('/api/training/courses', query: {'limit': 50}),
        widget.api.get('/api/training/certifications', query: {'limit': 50}),
      ]);
      if (!mounted) return;
      setState(() {
        _goals = ((res[0]['goals'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _reviews = ((res[1]['reviews'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _courses = ((res[2]['courses'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _certs = ((res[3]['certifications'] as List?) ?? const []).cast<Map<String, dynamic>>();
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

  Future<void> _openAddGoalSheet() async {
    final empId = widget.session.employeeId;
    if (empId == null) return;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final unitCtrl = TextEditingController(text: '%');
    final targetCtrl = TextEditingController(text: '100');
    String priority = 'medium';
    DateTime dueDate = DateTime.now().add(const Duration(days: 30));
    bool saving = false;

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
                  'Create Personal Goal / OKR',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Goal Title *'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: targetCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Target'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: unitCtrl,
                        decoration: const InputDecoration(labelText: 'Unit'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: priority,
                        decoration: const InputDecoration(labelText: 'Priority'),
                        items: const [
                          DropdownMenuItem(value: 'low', child: Text('Low')),
                          DropdownMenuItem(value: 'medium', child: Text('Medium')),
                          DropdownMenuItem(value: 'high', child: Text('High')),
                        ],
                        onChanged: (v) => setSheetState(() => priority = v ?? 'medium'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: dueDate,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 730)),
                          );
                          if (picked != null) setSheetState(() => dueDate = picked);
                        },
                        icon: const Icon(Icons.event, size: 17),
                        label: Text(Formatters.isoDate(dueDate)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (titleCtrl.text.trim().isEmpty) return;
                          setSheetState(() => saving = true);
                          try {
                            await widget.api.post(
                              '/api/performance/goals',
                              body: {
                                'employee_id': empId,
                                'title': titleCtrl.text.trim(),
                                'description': descCtrl.text.trim(),
                                'priority': priority,
                                'target_value': double.tryParse(targetCtrl.text) ?? 100,
                                'unit': unitCtrl.text.trim(),
                                'due_date': Formatters.isoDate(dueDate),
                              },
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Goal created')),
                              );
                              await _load();
                            }
                          } on ApiException catch (e) {
                            setSheetState(() => saving = false);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
                              );
                            }
                          }
                        },
                  child: Text(saving ? 'Saving...' : 'Create Goal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openUpdateGoalProgress(Map<String, dynamic> goal) async {
    double pct = Formatters.toDouble(goal['progress_percentage']).clamp(0, 100);
    final notesCtrl = TextEditingController();
    bool saving = false;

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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                (goal['title'] ?? 'Update Progress').toString(),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Text(
                'Progress: ${pct.round()}%',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.tealPrimary,
                ),
              ),
              Slider(
                value: pct,
                min: 0,
                max: 100,
                divisions: 20,
                activeColor: AppColors.tealPrimary,
                onChanged: (v) => setSheetState(() => pct = v),
              ),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Progress Notes'),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        setSheetState(() => saving = true);
                        try {
                          await widget.api.post(
                            '/api/performance/goals/${goal['id']}/updates',
                            body: {
                              'progress_percentage': pct.round(),
                              'notes': notesCtrl.text.trim(),
                            },
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Progress updated')),
                            );
                            await _load();
                          }
                        } on ApiException catch (e) {
                          setSheetState(() => saving = false);
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
                            );
                          }
                        }
                      },
                child: Text(saving ? 'Saving...' : 'Save Update'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAddCertificationSheet() async {
    final empId = widget.session.employeeId;
    if (empId == null) return;
    final nameCtrl = TextEditingController();
    final orgCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    DateTime issueDate = DateTime.now();
    bool saving = false;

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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Add Certification',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Certification Name *'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: orgCtrl,
                decoration: const InputDecoration(labelText: 'Issuing Organization'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(labelText: 'Credential URL (Optional)'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: issueDate,
                    firstDate: DateTime(2015),
                    lastDate: DateTime.now(),
                  );
                  if (picked != null) setSheetState(() => issueDate = picked);
                },
                icon: const Icon(Icons.event, size: 17),
                label: Text('Issued: ${Formatters.isoDate(issueDate)}'),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (nameCtrl.text.trim().isEmpty) return;
                        setSheetState(() => saving = true);
                        try {
                          await widget.api.post(
                            '/api/training/certifications',
                            body: {
                              'employee_id': empId,
                              'certification_name': nameCtrl.text.trim(),
                              'issuing_organization': orgCtrl.text.trim(),
                              'issue_date': Formatters.isoDate(issueDate),
                              'credential_url': urlCtrl.text.trim(),
                            },
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Certification added')),
                            );
                            await _load();
                          }
                        } on ApiException catch (e) {
                          setSheetState(() => saving = false);
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
                            );
                          }
                        }
                      },
                child: Text(saving ? 'Saving...' : 'Save Certification'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showGoalFab = _tabs.index == 0;
    final showCertFab = _tabs.index == 2;
    return Scaffold(
      backgroundColor: AppColors.bgLight,
      floatingActionButton: (showGoalFab || showCertFab)
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.navyMid,
              foregroundColor: Colors.white,
              onPressed: showGoalFab ? _openAddGoalSheet : _openAddCertificationSheet,
              icon: const Icon(Icons.add_rounded),
              label: Text(showGoalFab ? 'Add Goal' : 'Add Cert'),
            )
          : null,
      body: Column(
        children: [
          Container(
            color: AppColors.surfaceWhite,
            child: TabBar(
              controller: _tabs,
              labelColor: AppColors.tealPrimary,
              unselectedLabelColor: AppColors.textMuted,
              indicatorColor: AppColors.tealPrimary,
              labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              tabs: const [
                Tab(text: 'Goals & OKRs'),
                Tab(text: 'Reviews'),
                Tab(text: 'Training'),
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
                          _buildGoalsTab(),
                          _buildReviewsTab(),
                          _buildTrainingTab(),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildGoalsTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: _goals.isEmpty
          ? ListView(
              children: const [
                EmptyStateView(
                  icon: Icons.track_changes_rounded,
                  title: 'No Goals Yet',
                  subtitle: 'Set your personal OKRs and track milestone progress.',
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              itemCount: _goals.length,
              itemBuilder: (_, idx) {
                final g = _goals[idx];
                final pct = Formatters.toDouble(g['progress_percentage']).clamp(0, 100);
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
                                (g['title'] ?? '').toString(),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                            ),
                            StatusBadge.fromStatus(g['status']?.toString()),
                          ],
                        ),
                        if ((g['description'] ?? '').toString().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            g['description'].toString(),
                            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: pct / 100,
                                  minHeight: 7,
                                  backgroundColor: AppColors.borderSlate,
                                  color: AppColors.tealPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '${pct.round()}%',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: AppColors.tealPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Text(
                              'Due: ${Formatters.date(g['due_date'])}',
                              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                            ),
                            const Spacer(),
                            OutlinedButton(
                              onPressed: () => _openUpdateGoalProgress(g),
                              child: const Text('Update Progress'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildReviewsTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: _reviews.isEmpty
          ? ListView(
              children: const [
                EmptyStateView(
                  icon: Icons.rate_review_outlined,
                  title: 'No Performance Reviews',
                  subtitle: 'Appraisal cycles and manager feedback appear here.',
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              itemCount: _reviews.length,
              itemBuilder: (_, idx) {
                final r = _reviews[idx];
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
                                (r['cycle_name'] ?? 'Performance Review').toString(),
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                            ),
                            StatusBadge.fromStatus(r['status']?.toString()),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Reviewer: ${r['reviewer_first_name'] ?? ''} ${r['reviewer_last_name'] ?? ''}'.trim(),
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                        ),
                        if (r['overall_rating'] != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Rating: ${r['overall_rating']} / 5',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.tealPrimary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildTrainingTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          SectionHeader(title: 'Certifications (${_certs.length})'),
          const SizedBox(height: 8),
          if (_certs.isEmpty)
            const ExecutiveCard(
              child: Text(
                'No certifications logged yet. Tap Add Cert to submit yours.',
                style: TextStyle(color: AppColors.textMuted),
              ),
            )
          else
            ..._certs.map((c) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ExecutiveCard(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.tealSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.workspace_premium_rounded,
                            color: AppColors.tealPrimary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (c['certification_name'] ?? '').toString(),
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                            Text(
                              '${c['issuing_organization'] ?? 'Organization'} • ${Formatters.date(c['issue_date'])}',
                              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      StatusBadge.fromStatus(c['verification_status']?.toString()),
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 18),
          SectionHeader(title: 'Training Courses (${_courses.length})'),
          const SizedBox(height: 8),
          if (_courses.isEmpty)
            const ExecutiveCard(
              child: Text(
                'No company training courses published right now.',
                style: TextStyle(color: AppColors.textMuted),
              ),
            )
          else
            ..._courses.map((course) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ExecutiveCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              (course['title'] ?? '').toString(),
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                            ),
                          ),
                          StatusBadge.fromStatus(course['status']?.toString()),
                        ],
                      ),
                      if ((course['description'] ?? '').toString().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          course['description'].toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                        ),
                      ],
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
