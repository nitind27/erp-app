import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/session_store.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';

class TasksSubmissionsScreen extends StatefulWidget {
  final SessionStore session;
  final ApiClient api;

  const TasksSubmissionsScreen({
    super.key,
    required this.session,
    required this.api,
  });

  @override
  State<TasksSubmissionsScreen> createState() => _TasksSubmissionsScreenState();
}

class _TasksSubmissionsScreenState extends State<TasksSubmissionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  String _taskFilter = 'all';
  List<Map<String, dynamic>> _tasks = [];
  List<Map<String, dynamic>> _submissions = [];
  List<Map<String, dynamic>> _projects = [];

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
      final results = await Future.wait([
        widget.api.get('/api/tasks', query: {'limit': 100}),
        widget.api.get('/api/submissions'),
        widget.api.get('/api/projects').catchError((_) => <String, dynamic>{}),
      ]);
      final taskList = ((results[0]['tasks'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final rawProjectList =
          ((results[2]['projects'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final assignedProjectIds = taskList
          .map((t) => Formatters.toInt(t['projectId'] ?? t['project_id']))
          .where((id) => id > 0)
          .toSet();
      final scopedProjects =
          (widget.session.role == 'employee' || widget.session.role == 'intern')
              ? rawProjectList
                  .where((p) => assignedProjectIds.contains(Formatters.toInt(p['id'])))
                  .toList()
              : rawProjectList;

      if (!mounted) return;
      setState(() {
        _tasks = taskList;
        _submissions =
            ((results[1]['submissions'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _projects = scopedProjects;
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

  Future<void> _updateTaskStatus(int taskId, String status) async {
    try {
      await widget.api.put('/api/tasks/$taskId', body: {'status': status});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Task updated to ${Formatters.label(status)}')),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
      );
    }
  }

  Future<void> _openSubmitWorkSheet({int? initialTaskId, String? initialTitle}) async {
    final titleCtrl = TextEditingController(text: initialTitle ?? '');
    final linkCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    int? selectedTaskId = initialTaskId;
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
                  'Submit Completed Work',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int?>(
                  initialValue: selectedTaskId,
                  decoration: const InputDecoration(labelText: 'Linked Task (Optional)'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('General / Independent Work')),
                    ..._tasks.map(
                      (t) => DropdownMenuItem<int?>(
                        value: Formatters.toInt(t['id']),
                        child: Text(
                          (t['title'] ?? '').toString(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) => setSheetState(() => selectedTaskId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Submission Title *',
                    hintText: 'e.g., Auth module API integration',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: linkCtrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Demo / GitHub / Drive URL',
                    hintText: 'https://...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Notes for Reviewer',
                    hintText: 'Summary of work completed...',
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (titleCtrl.text.trim().isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('Please enter a submission title')),
                            );
                            return;
                          }
                          setSheetState(() => saving = true);
                          try {
                            await widget.api.post(
                              '/api/submissions',
                              body: {
                                'title': titleCtrl.text.trim(),
                                'link': linkCtrl.text.trim(),
                                'notes': notesCtrl.text.trim(),
                                'taskId': ?selectedTaskId,
                              },
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Work submitted for review')),
                              );
                              await _load();
                              _tabs.animateTo(1);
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
                  child: Text(saving ? 'Submitting...' : 'Submit Work'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _deleteSubmission(int id) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete Submission',
      message: 'Remove this work submission?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok) return;
    try {
      await widget.api.delete('/api/submissions/$id');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Submission deleted')),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredTasks = _taskFilter == 'all'
        ? _tasks
        : _tasks.where((t) => (t['status'] ?? '').toString() == _taskFilter).toList();

    return Scaffold(
      backgroundColor: AppColors.bgLight,
      floatingActionButton: _tabs.index == 2
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppColors.navyMid,
              foregroundColor: Colors.white,
              onPressed: () => _openSubmitWorkSheet(),
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Submit Work'),
            ),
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
              tabs: [
                Tab(text: 'Tasks (${_tasks.length})'),
                Tab(text: 'Submissions (${_submissions.length})'),
                Tab(text: 'Projects (${_projects.length})'),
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
                          RefreshIndicator(
                            onRefresh: _load,
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                              children: [
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (final f in const [
                                        ('all', 'All'),
                                        ('pending', 'Pending'),
                                        ('in_progress', 'In Progress'),
                                        ('completed', 'Completed'),
                                      ])
                                        Padding(
                                          padding: const EdgeInsets.only(right: 8),
                                          child: ChoiceChip(
                                            label: Text(f.$2),
                                            selected: _taskFilter == f.$1,
                                            selectedColor: AppColors.navyMid,
                                            labelStyle: TextStyle(
                                              color: _taskFilter == f.$1
                                                  ? Colors.white
                                                  : AppColors.textSecondary,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 12,
                                            ),
                                            onSelected: (_) => setState(() => _taskFilter = f.$1),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                if (filteredTasks.isEmpty)
                                  const EmptyStateView(
                                    icon: Icons.task_alt_rounded,
                                    title: 'No Tasks Found',
                                    subtitle: 'Assigned tasks matching this filter will appear here.',
                                  )
                                else
                                  ...filteredTasks.map((task) {
                                    final id = Formatters.toInt(task['id']);
                                    final status = (task['status'] ?? 'pending').toString();
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: ExecutiveCard(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    (task['title'] ?? '').toString(),
                                                    style: const TextStyle(
                                                      fontWeight: FontWeight.w800,
                                                      fontSize: 15,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                StatusBadge.fromStatus(status),
                                              ],
                                            ),
                                            if ((task['description'] ?? '').toString().isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Text(
                                                task['description'].toString(),
                                                maxLines: 3,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  color: AppColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                            const SizedBox(height: 10),
                                            Wrap(
                                              spacing: 10,
                                              runSpacing: 6,
                                              children: [
                                                if ((task['projectName'] ?? '').toString().isNotEmpty)
                                                  _MetaChip(
                                                    Icons.folder_outlined,
                                                    task['projectName'].toString(),
                                                  ),
                                                _MetaChip(
                                                  Icons.flag_outlined,
                                                  Formatters.label(task['priority']?.toString()),
                                                ),
                                                _MetaChip(
                                                  Icons.calendar_today_outlined,
                                                  'Due ${Formatters.date(task['dueDate'])}',
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 12),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: DropdownButtonFormField<String>(
                                                    isExpanded: true,
                                                    initialValue: const [
                                                      'pending',
                                                      'in_progress',
                                                      'completed'
                                                    ].contains(status)
                                                        ? status
                                                        : 'pending',
                                                    isDense: true,
                                                    decoration: const InputDecoration(
                                                      contentPadding: EdgeInsets.symmetric(
                                                          horizontal: 10, vertical: 8),
                                                      labelText: 'Status',
                                                    ),
                                                    items: const [
                                                      DropdownMenuItem(
                                                          value: 'pending', child: Text('Pending')),
                                                      DropdownMenuItem(
                                                          value: 'in_progress',
                                                          child: Text('In Progress')),
                                                      DropdownMenuItem(
                                                          value: 'completed',
                                                          child: Text('Completed')),
                                                    ],
                                                    onChanged: (val) {
                                                      if (val != null && val != status) {
                                                        _updateTaskStatus(id, val);
                                                      }
                                                    },
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                OutlinedButton.icon(
                                                  onPressed: () => _openSubmitWorkSheet(
                                                    initialTaskId: id,
                                                    initialTitle: (task['title'] ?? '').toString(),
                                                  ),
                                                  icon: const Icon(Icons.send_rounded, size: 16),
                                                  label: const Text('Submit'),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                              ],
                            ),
                          ),
                          RefreshIndicator(
                            onRefresh: _load,
                            child: _submissions.isEmpty
                                ? ListView(
                                    children: const [
                                      EmptyStateView(
                                        icon: Icons.upload_file_rounded,
                                        title: 'No Work Submissions Yet',
                                        subtitle:
                                            'Tap Submit Work to share links and notes for admin review.',
                                      ),
                                    ],
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                                    itemCount: _submissions.length,
                                    itemBuilder: (_, idx) {
                                      final sub = _submissions[idx];
                                      final link = (sub['link'] ?? '').toString().trim();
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
                                                      (sub['title'] ?? '').toString(),
                                                      style: const TextStyle(
                                                        fontWeight: FontWeight.w800,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                  ),
                                                  StatusBadge.fromStatus(sub['status']?.toString()),
                                                ],
                                              ),
                                              if ((sub['taskTitle'] ?? '')
                                                  .toString()
                                                  .isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                  'Task: ${sub['taskTitle']}',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: AppColors.tealPrimary,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                              if ((sub['notes'] ?? '').toString().isNotEmpty) ...[
                                                const SizedBox(height: 6),
                                                Text(
                                                  sub['notes'].toString(),
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    color: AppColors.textSecondary,
                                                  ),
                                                ),
                                              ],
                                              if ((sub['adminNote'] ?? '')
                                                  .toString()
                                                  .isNotEmpty) ...[
                                                const SizedBox(height: 8),
                                                Container(
                                                  width: double.infinity,
                                                  padding: const EdgeInsets.all(10),
                                                  decoration: BoxDecoration(
                                                    color: AppColors.surfaceMuted,
                                                    borderRadius: BorderRadius.circular(10),
                                                    border:
                                                        Border.all(color: AppColors.borderSlate),
                                                  ),
                                                  child: Text(
                                                    'Reviewer note: ${sub['adminNote']}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                              const SizedBox(height: 10),
                                              Row(
                                                children: [
                                                  Text(
                                                    Formatters.dateTime(sub['createdAt']),
                                                    style: const TextStyle(
                                                      fontSize: 11.5,
                                                      color: AppColors.textMuted,
                                                    ),
                                                  ),
                                                  const Spacer(),
                                                  if (link.isNotEmpty)
                                                    TextButton.icon(
                                                      onPressed: () {
                                                        final uri = Uri.tryParse(link);
                                                        if (uri != null) {
                                                          launchUrl(uri,
                                                              mode: LaunchMode.externalApplication);
                                                        }
                                                      },
                                                      icon: const Icon(Icons.open_in_new, size: 15),
                                                      label: const Text('Open Link'),
                                                    ),
                                                  IconButton(
                                                    onPressed: () =>
                                                        _deleteSubmission(Formatters.toInt(sub['id'])),
                                                    icon: const Icon(Icons.delete_outline,
                                                        color: AppColors.rose, size: 20),
                                                    tooltip: 'Delete',
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                          RefreshIndicator(
                            onRefresh: _load,
                            child: _projects.isEmpty
                                ? ListView(
                                    children: const [
                                      EmptyStateView(
                                        icon: Icons.folder_copy_outlined,
                                        title: 'No Projects Available',
                                        subtitle: 'Company & sprint projects will appear here.',
                                      ),
                                    ],
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                                    itemCount: _projects.length,
                                    itemBuilder: (_, idx) {
                                      final p = _projects[idx];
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
                                                      (p['name'] ?? '').toString(),
                                                      style: const TextStyle(
                                                        fontWeight: FontWeight.w800,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                  ),
                                                  StatusBadge.fromStatus(p['status']?.toString()),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${p['projectCode'] ?? ''} • PM: ${p['managerName'] ?? '—'}',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: AppColors.tealPrimary,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              if ((p['description'] ?? '').toString().isNotEmpty) ...[
                                                const SizedBox(height: 6),
                                                Text(
                                                  p['description'].toString(),
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    color: AppColors.textSecondary,
                                                  ),
                                                ),
                                              ],
                                              const SizedBox(height: 8),
                                              Wrap(
                                                spacing: 10,
                                                runSpacing: 6,
                                                children: [
                                                  if ((p['clientName'] ?? '').toString().isNotEmpty)
                                                    _MetaChip(Icons.business_outlined,
                                                        p['clientName'].toString()),
                                                  _MetaChip(Icons.calendar_today_outlined,
                                                      'End ${Formatters.date(p['endDate'])}'),
                                                  _MetaChip(Icons.people_outline,
                                                      '${p['memberCount'] ?? 0} members'),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _MetaChip(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderSlate),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.textMuted),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
