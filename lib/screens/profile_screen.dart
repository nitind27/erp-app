import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/session_store.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';

class ProfileScreen extends StatefulWidget {
  final SessionStore session;
  final ApiClient api;

  const ProfileScreen({
    super.key,
    required this.session,
    required this.api,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _loading = true;
  bool _uploadingPhoto = false;
  String? _error;
  Map<String, dynamic> _employee = {};
  List<Map<String, dynamic>> _documents = [];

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
      final meRes = await widget.api.get('/api/auth/me');
      final user = (meRes['user'] as Map<String, dynamic>?) ?? {};
      final emp = (user['employee'] as Map<String, dynamic>?) ?? {};
      if (user.isNotEmpty) {
        await widget.session.updateUser(user);
      }

      List<Map<String, dynamic>> docs = [];
      Map<String, dynamic> fullEmp = Map<String, dynamic>.from(emp);
      final empId = widget.session.employeeId ?? Formatters.toInt(emp['id']);
      if (empId > 0) {
        final extra = await Future.wait([
          widget.api
              .get('/api/employees/$empId')
              .catchError((_) => <String, dynamic>{}),
          widget.api
              .get('/api/employees/$empId/documents')
              .catchError((_) => <String, dynamic>{}),
        ]);
        final empDetails = extra[0]['employee'];
        if (empDetails is Map<String, dynamic>) {
          fullEmp.addAll(empDetails);
        }
        docs = ((extra[1]['documents'] as List?) ?? const []).cast<Map<String, dynamic>>();
      }

      if (!mounted) return;
      setState(() {
        _employee = fullEmp;
        _documents = docs;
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

  Future<void> _pickAndUploadPhoto() async {
    final empId = widget.session.employeeId;
    if (empId == null) return;
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null) return;

    setState(() => _uploadingPhoto = true);
    try {
      await widget.api.uploadFile(
        '/api/employees/$empId/photo',
        fieldName: 'photo',
        filePath: file.path,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo updated')),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _openEditProfileSheet() async {
    final empId = widget.session.employeeId;
    if (empId == null) return;

    final phoneCtrl = TextEditingController(text: (_employee['phone'] ?? '').toString());
    final dobCtrl = TextEditingController(
      text: (_employee['dateOfBirth'] ?? _employee['date_of_birth'] ?? '')
          .toString()
          .split('T')
          .first,
    );
    String gender = (_employee['gender'] ?? 'male').toString().toLowerCase();
    if (!['male', 'female', 'other'].contains(gender)) gender = 'other';

    final addressCtrl = TextEditingController(text: (_employee['address'] ?? '').toString());
    final cityCtrl = TextEditingController(text: (_employee['city'] ?? '').toString());
    final stateCtrl = TextEditingController(text: (_employee['state'] ?? '').toString());
    final countryCtrl = TextEditingController(text: (_employee['country'] ?? '').toString());
    final postalCtrl =
        TextEditingController(text: (_employee['postalCode'] ?? _employee['postal_code'] ?? '').toString());
    final emergNameCtrl = TextEditingController(
        text: (_employee['emergencyContactName'] ?? _employee['emergency_contact_name'] ?? '').toString());
    final emergPhoneCtrl = TextEditingController(
        text: (_employee['emergencyContactPhone'] ?? _employee['emergency_contact_phone'] ?? '').toString());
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
                  'Edit My Personal Details',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone Number'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: dobCtrl,
                        decoration: const InputDecoration(
                          labelText: 'DOB (YYYY-MM-DD)',
                          hintText: '2001-05-20',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: gender,
                        decoration: const InputDecoration(labelText: 'Gender'),
                        items: const [
                          DropdownMenuItem(value: 'male', child: Text('Male')),
                          DropdownMenuItem(value: 'female', child: Text('Female')),
                          DropdownMenuItem(value: 'other', child: Text('Other')),
                        ],
                        onChanged: (v) => setSheetState(() => gender = v ?? 'other'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: addressCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Street Address'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: cityCtrl,
                        decoration: const InputDecoration(labelText: 'City'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: stateCtrl,
                        decoration: const InputDecoration(labelText: 'State'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: countryCtrl,
                        decoration: const InputDecoration(labelText: 'Country'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: postalCtrl,
                        decoration: const InputDecoration(labelText: 'Postal Code'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: emergNameCtrl,
                  decoration: const InputDecoration(labelText: 'Emergency Contact Name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: emergPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Emergency Contact Phone'),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setSheetState(() => saving = true);
                          try {
                            await widget.api.put(
                              '/api/employees/$empId',
                              body: {
                                'phone': phoneCtrl.text.trim(),
                                if (dobCtrl.text.trim().isNotEmpty)
                                  'dateOfBirth': dobCtrl.text.trim(),
                                'gender': gender,
                                'address': addressCtrl.text.trim(),
                                'city': cityCtrl.text.trim(),
                                'state': stateCtrl.text.trim(),
                                'country': countryCtrl.text.trim(),
                                'postalCode': postalCtrl.text.trim(),
                                'emergencyContactName': emergNameCtrl.text.trim(),
                                'emergencyContactPhone': emergPhoneCtrl.text.trim(),
                              },
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Profile details saved')),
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
                  child: Text(saving ? 'Saving...' : 'Save Changes'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openChangePasswordSheet() async {
    final currentCtrl = TextEditingController();
    final nextCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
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
                'Change Password',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: currentCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current Password'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nextCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New Password'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm New Password'),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (nextCtrl.text.length < 6) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('New password must be at least 6 chars')),
                          );
                          return;
                        }
                        if (nextCtrl.text != confirmCtrl.text) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('Passwords do not match')),
                          );
                          return;
                        }
                        setSheetState(() => saving = true);
                        try {
                          await widget.api.post(
                            '/api/auth/change-password',
                            body: {
                              'currentPassword': currentCtrl.text,
                              'newPassword': nextCtrl.text,
                            },
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Password changed successfully')),
                            );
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
                child: Text(saving ? 'Updating...' : 'Update Password'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _signOut() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Sign Out',
      message: 'Sign out from this device?',
      confirmLabel: 'Sign Out',
      destructive: true,
    );
    if (ok) {
      await widget.session.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorStateView(message: _error!, onRetry: _load);

    final empId = widget.session.employeeId;
    final avatarUrl = widget.api.resolveUrl((_employee['avatar'] ?? widget.session.avatar).toString());

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          ExecutiveCard(
            dark: true,
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    AvatarBadge(
                      name: widget.session.fullName,
                      imageUrl: avatarUrl,
                      radius: 40,
                    ),
                    Material(
                      color: AppColors.tealBright,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _uploadingPhoto ? null : _pickAndUploadPhoto,
                        child: Padding(
                          padding: const EdgeInsets.all(7),
                          child: _uploadingPhoto
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.camera_alt_rounded,
                                  size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  widget.session.fullName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.session.email,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    StatusBadge(
                      widget.session.empCode.isNotEmpty
                          ? widget.session.empCode
                          : Formatters.label(widget.session.role),
                      color: Colors.white,
                      background: AppColors.tealPrimary,
                    ),
                    if (widget.session.department.isNotEmpty)
                      StatusBadge(
                        widget.session.department,
                        color: Colors.white,
                        background: Colors.white12,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SectionHeader(
            title: 'Contact & Emergency Info',
            actionLabel: 'Edit',
            onAction: _openEditProfileSheet,
          ),
          const SizedBox(height: 8),
          ExecutiveCard(
            child: Column(
              children: [
                _infoRow('Phone', (_employee['phone'] ?? '—').toString()),
                _infoRow('Designation',
                    (_employee['designation'] ?? widget.session.designation).toString()),
                _infoRow(
                  'Attendance Policy',
                  (_employee['remoteAttendance'] == true || _employee['remote_attendance'] == 1)
                      ? 'Remote Approved by Admin'
                      : 'Office Geo-Fence Required',
                ),
                _infoRow(
                  'Joining Date',
                  Formatters.date(_employee['joiningDate'] ?? _employee['joining_date']),
                ),
                _infoRow('Date of Birth',
                    Formatters.date(_employee['dateOfBirth'] ?? _employee['date_of_birth'])),
                _infoRow('Address', (_employee['address'] ?? '—').toString()),
                _infoRow(
                  'City / State',
                  [
                    (_employee['city'] ?? '').toString(),
                    (_employee['state'] ?? '').toString(),
                  ].where((e) => e.isNotEmpty).join(', '),
                ),
                _infoRow(
                  'Emergency Contact',
                  [
                    (_employee['emergencyContactName'] ?? _employee['emergency_contact_name'] ?? '')
                        .toString(),
                    (_employee['emergencyContactPhone'] ??
                            _employee['emergency_contact_phone'] ??
                            '')
                        .toString(),
                  ].where((e) => e.isNotEmpty).join(' • '),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SectionHeader(title: 'HR Letters & PDFs (${_documents.length})'),
          const SizedBox(height: 8),
          if (_documents.isEmpty)
            const ExecutiveCard(
              child: Text(
                'Offer letters, experience letters, and HR PDFs shared with you appear here.',
                style: TextStyle(color: AppColors.textMuted),
              ),
            )
          else
            ..._documents.map((doc) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ExecutiveCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.roseBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.picture_as_pdf_rounded, color: AppColors.rose),
                    ),
                    title: Text(
                      (doc['title'] ?? doc['fileName'] ?? 'Document').toString(),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'Uploaded ${Formatters.date(doc['createdAt'])}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: OutlinedButton(
                      onPressed: empId == null
                          ? null
                          : () {
                              final url = widget.api.uri(
                                '/api/employees/$empId/documents/${doc['id']}',
                                {'token': widget.session.token ?? ''},
                              );
                              launchUrl(url, mode: LaunchMode.externalApplication);
                            },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              );
            }),
          const SizedBox(height: 18),
          const SectionHeader(title: 'Account & Security'),
          const SizedBox(height: 8),
          ExecutiveCard(
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.lock_reset_rounded, color: AppColors.tealPrimary),
                  title: const Text('Change Password', style: TextStyle(fontWeight: FontWeight.w700)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _openChangePasswordSheet,
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.logout_rounded, color: AppColors.rose),
                  title: const Text(
                    'Sign Out',
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.rose),
                  ),
                  onTap: _signOut,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 126,
            child: Text(k, style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
          ),
          Expanded(
            child: Text(
              v.trim().isEmpty ? '—' : v,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
