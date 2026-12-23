import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';

class RequestsComplaintsScreen extends StatefulWidget {
  final ApiClient api;

  const RequestsComplaintsScreen({super.key, required this.api});

  @override
  State<RequestsComplaintsScreen> createState() => _RequestsComplaintsScreenState();
}

class _RequestsComplaintsScreenState extends State<RequestsComplaintsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _complaints = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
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
        widget.api.get('/api/requests'),
        widget.api.get('/api/complaints'),
      ]);
      if (!mounted) return;
      setState(() {
        _requests = ((res[0]['requests'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _complaints =
            ((res[1]['complaints'] as List?) ?? const []).cast<Map<String, dynamic>>();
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

  Future<void> _openCreateRequestSheet() async {
    String type = 'certificate';
    final subjectCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();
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
                'New Request to Admin / HR',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Request Category'),
                items: const [
                  DropdownMenuItem(value: 'certificate', child: Text('Certificate / Bonafide / NOC')),
                  DropdownMenuItem(value: 'id_card', child: Text('ID Card / Access Badge')),
                  DropdownMenuItem(value: 'equipment', child: Text('Laptop / Equipment')),
                  DropdownMenuItem(value: 'wfh', child: Text('Work From Home Approval')),
                  DropdownMenuItem(value: 'salary_slip', child: Text('Payslip / Experience Letter')),
                  DropdownMenuItem(value: 'other', child: Text('Other Request')),
                ],
                onChanged: (v) => setSheetState(() => type = v ?? 'other'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: subjectCtrl,
                decoration: const InputDecoration(
                  labelText: 'Subject *',
                  hintText: 'e.g., Internship completion letter request',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: detailsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Details',
                  hintText: 'Additional details or urgency...',
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (subjectCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('Subject is required')),
                          );
                          return;
                        }
                        setSheetState(() => saving = true);
                        try {
                          await widget.api.post(
                            '/api/requests',
                            body: {
                              'type': type,
                              'subject': subjectCtrl.text.trim(),
                              'details': detailsCtrl.text.trim(),
                            },
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Request submitted to admin')),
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
                child: Text(saving ? 'Sending...' : 'Send Request'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openCreateComplaintSheet() async {
    String category = 'workplace';
    String priority = 'medium';
    final subjectCtrl = TextEditingController();
    final descCtrl = TextEditingController();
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
                  'File Complaint / Grievance',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: category,
                        decoration: const InputDecoration(labelText: 'Category'),
                        items: const [
                          DropdownMenuItem(value: 'workplace', child: Text('Workplace')),
                          DropdownMenuItem(value: 'hr', child: Text('HR / Policy')),
                          DropdownMenuItem(value: 'it', child: Text('IT / Hardware')),
                          DropdownMenuItem(value: 'harassment', child: Text('Harassment')),
                          DropdownMenuItem(value: 'other', child: Text('Other')),
                        ],
                        onChanged: (v) => setSheetState(() => category = v ?? 'other'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: priority,
                        decoration: const InputDecoration(labelText: 'Priority'),
                        items: const [
                          DropdownMenuItem(value: 'low', child: Text('Low')),
                          DropdownMenuItem(value: 'medium', child: Text('Medium')),
                          DropdownMenuItem(value: 'high', child: Text('High')),
                          DropdownMenuItem(value: 'urgent', child: Text('Urgent')),
                        ],
                        onChanged: (v) => setSheetState(() => priority = v ?? 'medium'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: subjectCtrl,
                  decoration: const InputDecoration(labelText: 'Subject *'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description *'),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (subjectCtrl.text.trim().isEmpty || descCtrl.text.trim().isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('Subject and description are required')),
                            );
                            return;
                          }
                          setSheetState(() => saving = true);
                          try {
                            await widget.api.post(
                              '/api/complaints',
                              body: {
                                'subject': subjectCtrl.text.trim(),
                                'description': descCtrl.text.trim(),
                                'category': category,
                                'priority': priority,
                              },
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Complaint submitted')),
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
                  child: Text(saving ? 'Submitting...' : 'Submit Complaint'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _withdrawRequest(int id) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Withdraw Request',
      message: 'Cancel and remove this pending request?',
      confirmLabel: 'Withdraw',
      destructive: true,
    );
    if (!ok) return;
    try {
      await widget.api.delete('/api/requests/$id');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Request withdrawn')),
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
    final isRequestsTab = _tabs.index == 0;
    return Scaffold(
      backgroundColor: AppColors.bgLight,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.navyMid,
        foregroundColor: Colors.white,
        onPressed: isRequestsTab ? _openCreateRequestSheet : _openCreateComplaintSheet,
        icon: const Icon(Icons.add_rounded),
        label: Text(isRequestsTab ? 'Ask Admin' : 'New Complaint'),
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
              labelStyle: const TextStyle(fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: 'Ask Admin (${_requests.length})'),
                Tab(text: 'Complaints (${_complaints.length})'),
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
                            child: _requests.isEmpty
                                ? ListView(
                                    children: const [
                                      EmptyStateView(
                                        icon: Icons.support_agent_rounded,
                                        title: 'No Requests Yet',
                                        subtitle:
                                            'Request certificates, ID cards, equipment, or WFH directly.',
                                      ),
                                    ],
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                                    itemCount: _requests.length,
                                    itemBuilder: (_, idx) {
                                      final r = _requests[idx];
                                      final status = (r['status'] ?? 'pending').toString();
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
                                                      (r['subject'] ?? '').toString(),
                                                      style: const TextStyle(
                                                        fontWeight: FontWeight.w800,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                  ),
                                                  StatusBadge.fromStatus(status),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${Formatters.label(r['type']?.toString())} • ${Formatters.date(r['createdAt'])}',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: AppColors.textMuted,
                                                ),
                                              ),
                                              if ((r['details'] ?? '').toString().isNotEmpty) ...[
                                                const SizedBox(height: 8),
                                                Text(
                                                  r['details'].toString(),
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    color: AppColors.textSecondary,
                                                  ),
                                                ),
                                              ],
                                              if ((r['adminNote'] ?? '')
                                                  .toString()
                                                  .isNotEmpty) ...[
                                                const SizedBox(height: 8),
                                                Container(
                                                  width: double.infinity,
                                                  padding: const EdgeInsets.all(10),
                                                  decoration: BoxDecoration(
                                                    color: AppColors.tealSoft,
                                                    borderRadius: BorderRadius.circular(10),
                                                  ),
                                                  child: Text(
                                                    'Admin Note: ${r['adminNote']}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                      color: AppColors.tealPrimary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                              if (status == 'pending') ...[
                                                const SizedBox(height: 8),
                                                Align(
                                                  alignment: Alignment.centerRight,
                                                  child: TextButton.icon(
                                                    onPressed: () =>
                                                        _withdrawRequest(Formatters.toInt(r['id'])),
                                                    icon: const Icon(Icons.close, size: 16),
                                                    style: TextButton.styleFrom(
                                                        foregroundColor: AppColors.rose),
                                                    label: const Text('Withdraw'),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                          RefreshIndicator(
                            onRefresh: _load,
                            child: _complaints.isEmpty
                                ? ListView(
                                    children: const [
                                      EmptyStateView(
                                        icon: Icons.feedback_outlined,
                                        title: 'No Complaints Filed',
                                        subtitle:
                                            'Raise workplace, IT, or HR grievances confidentially.',
                                      ),
                                    ],
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                                    itemCount: _complaints.length,
                                    itemBuilder: (_, idx) {
                                      final c = _complaints[idx];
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
                                                      (c['subject'] ?? '').toString(),
                                                      style: const TextStyle(
                                                        fontWeight: FontWeight.w800,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                  ),
                                                  StatusBadge.fromStatus(c['status']?.toString()),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${Formatters.label(c['category']?.toString())} • Priority: ${Formatters.label(c['priority']?.toString())}',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: AppColors.textMuted,
                                                ),
                                              ),
                                              if ((c['description'] ?? '')
                                                  .toString()
                                                  .isNotEmpty) ...[
                                                const SizedBox(height: 8),
                                                Text(
                                                  c['description'].toString(),
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    color: AppColors.textSecondary,
                                                  ),
                                                ),
                                              ],
                                              if ((c['resolution'] ?? '')
                                                  .toString()
                                                  .isNotEmpty) ...[
                                                const SizedBox(height: 8),
                                                Container(
                                                  width: double.infinity,
                                                  padding: const EdgeInsets.all(10),
                                                  decoration: BoxDecoration(
                                                    color: AppColors.emeraldBg,
                                                    borderRadius: BorderRadius.circular(10),
                                                  ),
                                                  child: Text(
                                                    'Resolution: ${c['resolution']}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                      color: AppColors.emerald,
                                                    ),
                                                  ),
                                                ),
                                              ],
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
