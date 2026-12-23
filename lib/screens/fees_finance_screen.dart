import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/receipt_pdf.dart';
import '../core/session_store.dart';
import '../core/theme.dart';
import '../widgets/ui_kit.dart';

class FeesFinanceScreen extends StatefulWidget {
  final SessionStore session;
  final ApiClient api;

  const FeesFinanceScreen({
    super.key,
    required this.session,
    required this.api,
  });

  @override
  State<FeesFinanceScreen> createState() => _FeesFinanceScreenState();
}

class _FeesFinanceScreenState extends State<FeesFinanceScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  String? _error;

  List<Map<String, dynamic>> _internFees = [];
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _payslips = [];
  List<Map<String, dynamic>> _expenses = [];
  List<Map<String, dynamic>> _expenseCategories = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this, initialIndex: widget.session.isIntern ? 0 : 1);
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
      final feesFuture = widget.session.isIntern
          ? widget.api.get('/api/fees').catchError((_) => <String, dynamic>{})
          : Future.value(<String, dynamic>{});
      final results = await Future.wait([
        feesFuture,
        widget.api.get('/api/students').catchError((_) => <String, dynamic>{}),
        widget.api.get('/api/payroll').catchError((_) => <String, dynamic>{}),
        widget.api.get('/api/expenses').catchError((_) => <String, dynamic>{}),
        widget.api.get('/api/expenses/categories').catchError((_) => <String, dynamic>{}),
      ]);

      final myEmpId = widget.session.employeeId;
      final rawExpenses = ((results[3]['expenses'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final scopedExpenses = myEmpId == null
          ? const <Map<String, dynamic>>[]
          : rawExpenses
              .where((e) => Formatters.toInt(e['employee_id'] ?? e['employeeId']) == myEmpId)
              .toList();

      if (!mounted) return;
      setState(() {
        _internFees = ((results[0]['fees'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _students = ((results[1]['students'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _payslips = ((results[2]['records'] as List?) ?? const []).cast<Map<String, dynamic>>();
        _expenses = scopedExpenses;
        _expenseCategories =
            ((results[4]['categories'] as List?) ?? const []).cast<Map<String, dynamic>>();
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

  Future<NormalizedFeeReceipt> _loadReceipt({
    int? paymentId,
    Map<String, dynamic>? feeContext,
    Map<String, dynamic>? paymentContext,
    bool isCourseStudent = false,
  }) async {
    if (!isCourseStudent && paymentId != null && paymentId > 0) {
      try {
        final res = await widget.api.get('/api/fees/receipt/$paymentId');
        final raw = (res['receipt'] as Map<String, dynamic>?) ?? res;
        return NormalizedFeeReceipt.fromApi(
          raw,
          fallbackName: widget.session.fullName,
          fallbackCode: widget.session.empCode,
          fallbackEmail: widget.session.email,
        );
      } on ApiException {
        // Fall through to feeContext synthesis if backend call fails
      }
    }

    final payments = ((feeContext?['payments'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final synth = <String, dynamic>{
      'receiptNumber':
          paymentContext?['receiptNumber'] ?? paymentContext?['receipt_number'] ?? paymentId ?? 'N/A',
      'paymentDate': paymentContext?['paymentDate'] ?? paymentContext?['payment_date'] ?? '',
      'paymentId': paymentId,
      'intern': {
        'name': (feeContext?['employeeName'] ??
                feeContext?['fullName'] ??
                widget.session.fullName)
            .toString(),
        'employeeId': (feeContext?['employeeCode'] ??
                feeContext?['studentCode'] ??
                widget.session.empCode)
            .toString(),
        'email': (feeContext?['email'] ?? widget.session.email).toString(),
        'phone': (feeContext?['mobileNumber'] ?? '').toString(),
      },
      'payment': {
        'amount': paymentContext?['amount'] ?? 0,
        'paymentMethod': paymentContext?['paymentMethod'] ??
            paymentContext?['paymentMode'] ??
            'cash',
        'transactionId': paymentContext?['transactionId'] ?? '',
        'notes': paymentContext?['notes'] ?? '',
      },
      'fees': {
        'totalFees': feeContext?['totalFees'] ?? feeContext?['total_fees'] ?? 0,
        'paidAmount': feeContext?['paidAmount'] ?? feeContext?['paid_amount'] ?? 0,
        'remainingAmount': feeContext?['remainingAmount'] ??
            feeContext?['pendingAmount'] ??
            feeContext?['remaining_amount'] ??
            0,
      },
      'paymentHistory': payments,
    };

    return NormalizedFeeReceipt.fromApi(
      synth,
      fallbackName: widget.session.fullName,
      fallbackCode: widget.session.empCode,
      fallbackEmail: widget.session.email,
    );
  }

  Future<void> _showReceipt({
    int? paymentId,
    Map<String, dynamic>? feeContext,
    Map<String, dynamic>? paymentContext,
    bool isCourseStudent = false,
  }) async {
    try {
      final receipt = await _loadReceipt(
        paymentId: paymentId,
        feeContext: feeContext,
        paymentContext: paymentContext,
        isCourseStudent: isCourseStudent,
      );
      if (!mounted) return;

      const webTeal = Color(0xFF0F464C);
      const cyanLine = Color(0xFF00BCD4);
      bool busyPdf = false;

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.surfaceWhite,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheetState) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.88,
            minChildSize: 0.55,
            maxChildSize: 0.96,
            builder: (_, scrollCtrl) => Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.borderSlate,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      // ── WEB-IDENTICAL RECEIPT CARD ──
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderSlate),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Header Band (rgb 15, 70, 76)
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: const BoxDecoration(
                                color: webTeal,
                                borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Image.asset('assets/images/logo_wide.png',
                                      height: 36, fit: BoxFit.contain),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'CODEAT INFOTECH',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                          ),
                                        ),
                                        SizedBox(height: 2),
                                        Text(
                                          'Internship Management System',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: Color(0xFFA0D7DC), fontSize: 11),
                                        ),
                                        Text(
                                          'Surat, Gujarat, India',
                                          style: TextStyle(color: Color(0xFFA0D7DC), fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      const Text(
                                        'RECEIPT',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 18,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                      Text(
                                        'No: ${receipt.receiptNumber}',
                                        style: const TextStyle(
                                            color: Color(0xFFA0D7DC), fontSize: 10.5),
                                      ),
                                      Text(
                                        receipt.formattedPayDate,
                                        style: const TextStyle(
                                            color: Color(0xFFA0D7DC), fontSize: 10.5),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Container(height: 3, color: cyanLine),

                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Billed To & Receipt Details
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceMuted,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: AppColors.borderSlate),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'BILLED TO',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          receipt.internName,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Employee ID: ${receipt.employeeId}',
                                          style: const TextStyle(
                                              fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                        if (receipt.email.isNotEmpty)
                                          Text(
                                            'Email: ${receipt.email}',
                                            style: const TextStyle(
                                                fontSize: 12, color: AppColors.textSecondary),
                                          ),
                                        if (receipt.phone.isNotEmpty)
                                          Text(
                                            'Phone: ${receipt.phone}',
                                            style: const TextStyle(
                                                fontSize: 12, color: AppColors.textSecondary),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  _kv('Receipt No', receipt.receiptNumber),
                                  _kv('Payment Date', receipt.formattedPayDate),
                                  _kv('Payment Method', receipt.formattedMethod),
                                  if (receipt.transactionId.isNotEmpty)
                                    _kv('Transaction ID', receipt.transactionId),

                                  const SizedBox(height: 12),

                                  // Amount Paid Hero Box
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 14),
                                    decoration: BoxDecoration(
                                      color: webTeal,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                'AMOUNT PAID',
                                                style: TextStyle(
                                                    color: Color(0xFFA0D7DC), fontSize: 11),
                                              ),
                                              const SizedBox(height: 3),
                                              FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.centerLeft,
                                                child: Text(
                                                  NormalizedFeeReceipt.formatWebRs(receipt.amount),
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 24,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        StatusBadge(
                                          receipt.isPaidInFull ? 'PAID IN FULL' : 'PARTIAL',
                                          color: Colors.white,
                                          background: receipt.isPaidInFull
                                              ? AppColors.emerald
                                              : AppColors.rose,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),

                                  // Fees Breakdown Table
                                  const Text(
                                    'FEES BREAKDOWN',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: AppColors.borderSlate),
                                    ),
                                    child: Column(
                                      children: [
                                        _receiptTableRow('Total Course Fees',
                                            NormalizedFeeReceipt.formatWebRs(receipt.totalFees),
                                            bg: const Color(0xFFF8FCFD)),
                                        _receiptTableRow('Amount Paid (This Receipt)',
                                            NormalizedFeeReceipt.formatWebRs(receipt.amount),
                                            bg: const Color(0xFFF0FCF4)),
                                        _receiptTableRow('Total Paid to Date',
                                            NormalizedFeeReceipt.formatWebRs(receipt.paidAmount),
                                            bg: const Color(0xFFF0FCF4)),
                                        _receiptTableRow(
                                          'Balance Remaining',
                                          NormalizedFeeReceipt.formatWebRs(receipt.remainingAmount),
                                          bg: receipt.isPaidInFull
                                              ? const Color(0xFFF0FCF4)
                                              : const Color(0xFFFFF3F3),
                                          bold: true,
                                          valColor: receipt.isPaidInFull
                                              ? AppColors.emerald
                                              : AppColors.rose,
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Payment History Table
                                  if (receipt.paymentHistory.isNotEmpty) ...[
                                    const SizedBox(height: 16),
                                    const Text(
                                      'PAYMENT HISTORY',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: AppColors.borderSlate),
                                      ),
                                      child: Column(
                                        children: receipt.paymentHistory.asMap().entries.map((e) {
                                          final p = e.value;
                                          return Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12, vertical: 9),
                                            decoration: BoxDecoration(
                                              color: e.key.isEven
                                                  ? const Color(0xFFFAFCFD)
                                                  : const Color(0xFFF5F9FB),
                                              border: e.key > 0
                                                  ? const Border(
                                                      top: BorderSide(color: AppColors.borderSlate))
                                                  : null,
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        (p['receiptNumber'] ??
                                                                p['receipt_number'] ??
                                                                '-')
                                                            .toString(),
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: const TextStyle(
                                                            fontWeight: FontWeight.w700,
                                                            fontSize: 12.5),
                                                      ),
                                                      Text(
                                                        '${Formatters.date(p['paymentDate'] ?? p['payment_date'])} • ${Formatters.label((p['paymentMethod'] ?? p['payment_method'])?.toString())}',
                                                        style: const TextStyle(
                                                            fontSize: 11,
                                                            color: AppColors.textMuted),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Text(
                                                  NormalizedFeeReceipt.formatWebRs(p['amount']),
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13,
                                                    color: webTeal,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 14),
                                  const Divider(),
                                  const Text(
                                    'This is a computer-generated receipt and does not require a physical signature.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontStyle: FontStyle.italic,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Sticky Bottom Actions
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: AppColors.borderSlate)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: busyPdf
                                ? null
                                : () async {
                                    Navigator.pop(ctx);
                                    await ReceiptPdfHelper.openPreview(context, receipt);
                                  },
                            icon: const Icon(Icons.visibility_outlined, size: 18),
                            label:
                                const Text('View PDF', maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: busyPdf
                                ? null
                                : () async {
                                    setSheetState(() => busyPdf = true);
                                    try {
                                      await ReceiptPdfHelper.downloadAndShare(receipt);
                                      if (ctx.mounted) setSheetState(() => busyPdf = false);
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        setSheetState(() => busyPdf = false);
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                          SnackBar(
                                            backgroundColor: AppColors.rose,
                                            content: Text('PDF error: $e'),
                                          ),
                                        );
                                      }
                                    }
                                  },
                            icon: Icon(
                              busyPdf ? Icons.hourglass_top_rounded : Icons.download_rounded,
                              size: 18,
                            ),
                            label: Text(
                              busyPdf ? 'Downloading...' : 'Download PDF',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.rose, content: Text(e.message)),
      );
    }
  }

  Widget _receiptTableRow(
    String label,
    String value, {
    required Color bg,
    bool bold = false,
    Color? valColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        border: const Border(top: BorderSide(color: AppColors.borderSlate, width: 0.6)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: valColor ?? AppColors.textPrimary,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: valColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openPayslipSheet(Map<String, dynamic> p) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Payslip • ${p['monthYear'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                      ),
                      Text(
                        '${p['employeeName'] ?? widget.session.fullName} (${p['empCode'] ?? widget.session.empCode})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge.fromStatus(p['paymentStatus']?.toString()),
              ],
            ),
            const SizedBox(height: 16),
            _kv('Working / Present Days',
                '${p['presentDays'] ?? 0} / ${p['workingDays'] ?? 26} days'),
            _kv('Basic Salary', Formatters.inr(p['basicSalary'])),
            _kv('Allowances', Formatters.inr(p['allowances'])),
            _kv('Bonus', Formatters.inr(p['bonus'])),
            _kv('Deductions', '- ${Formatters.inr(p['deductions'])}'),
            const Divider(),
            _kv('Net Salary', Formatters.inr(p['netSalary']), bold: true),
            if ((p['paymentMode'] ?? '').toString().isNotEmpty)
              _kv('Paid Via', Formatters.label(p['paymentMode']?.toString())),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openNewExpenseSheet() async {
    final empId = widget.session.employeeId;
    if (empId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Employee profile required to submit claims.')),
      );
      return;
    }

    int? categoryId = _expenseCategories.isNotEmpty
        ? Formatters.toInt(_expenseCategories.first['id'])
        : null;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final merchantCtrl = TextEditingController();
    DateTime expenseDate = DateTime.now();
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
                  'New Reimbursement Claim',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Claim Title *',
                    hintText: 'e.g., Client visit travel expense',
                  ),
                ),
                const SizedBox(height: 12),
                if (_expenseCategories.isNotEmpty) ...[
                  DropdownButtonFormField<int>(
                    initialValue: categoryId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: _expenseCategories
                        .map(
                          (c) => DropdownMenuItem<int>(
                            value: Formatters.toInt(c['id']),
                            child: Text((c['name'] ?? 'Expense').toString()),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setSheetState(() => categoryId = v),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Amount (₹) *'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: expenseDate,
                            firstDate: DateTime.now().subtract(const Duration(days: 180)),
                            lastDate: DateTime.now(),
                          );
                          if (picked != null) setSheetState(() => expenseDate = picked);
                        },
                        icon: const Icon(Icons.date_range, size: 17),
                        label: Text(Formatters.isoDate(expenseDate)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: merchantCtrl,
                  decoration: const InputDecoration(labelText: 'Merchant / Vendor'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Description / Notes'),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                          if (titleCtrl.text.trim().isEmpty || amt <= 0) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('Title and valid amount required')),
                            );
                            return;
                          }
                          setSheetState(() => saving = true);
                          try {
                            await widget.api.post(
                              '/api/expenses',
                              body: {
                                'employee_id': empId,
                                'title': titleCtrl.text.trim(),
                                'description': descCtrl.text.trim(),
                                'total_amount': amt,
                                'currency': 'INR',
                                'expense_items': [
                                  {
                                    'category_id': categoryId ?? 1,
                                    'description': descCtrl.text.trim().isNotEmpty
                                        ? descCtrl.text.trim()
                                        : titleCtrl.text.trim(),
                                    'amount': amt,
                                    'expense_date': Formatters.isoDate(expenseDate),
                                    'merchant': merchantCtrl.text.trim(),
                                  }
                                ],
                              },
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Expense claim created')),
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
                  child: Text(saving ? 'Saving...' : 'Submit Claim'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _kv(String k, String v, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(k, style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
                fontSize: bold ? 14.5 : 13,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgLight,
      floatingActionButton: _tabs.index == 2
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.navyMid,
              foregroundColor: Colors.white,
              onPressed: _openNewExpenseSheet,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New Expense'),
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
                Tab(text: 'Fees & Receipts'),
                Tab(text: 'Payslips'),
                Tab(text: 'Expenses'),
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
                          _buildFeesTab(),
                          _buildPayslipsTab(),
                          _buildExpensesTab(),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeesTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: (_internFees.isEmpty && _students.isEmpty)
          ? ListView(
              children: const [
                EmptyStateView(
                  icon: Icons.school_rounded,
                  title: 'No Fee or Course Records',
                  subtitle: 'Internship fees and enrolled academy courses appear here.',
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [
                if (_internFees.isNotEmpty) ...[
                  const SectionHeader(title: 'Internship Fee Ledger'),
                  const SizedBox(height: 10),
                  ..._internFees.map((fee) {
                    final total = Formatters.toDouble(fee['totalFees'] ?? fee['total_fees']);
                    final paid = Formatters.toDouble(fee['paidAmount'] ?? fee['paid_amount']);
                    final remaining =
                        Formatters.toDouble(fee['remainingAmount'] ?? fee['remaining_amount']);
                    final pct = total > 0 ? (paid / total).clamp(0.0, 1.0) : 0.0;
                    final payments = ((fee['payments'] as List?) ?? const [])
                        .cast<Map<String, dynamic>>();

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: ExecutiveCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Internship Program Fees',
                                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                  ),
                                ),
                                StatusBadge(
                                  remaining <= 0 ? 'Cleared' : 'Balance Due',
                                  color: remaining <= 0 ? AppColors.emerald : AppColors.rose,
                                  background:
                                      remaining <= 0 ? AppColors.emeraldBg : AppColors.roseBg,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 8,
                                backgroundColor: AppColors.borderSlate,
                                color: AppColors.tealPrimary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                    child: _feeStat(
                                        'Total', Formatters.inr(total, decimals: true))),
                                Expanded(
                                  child: _feeStat('Paid', Formatters.inr(paid, decimals: true),
                                      color: AppColors.emerald),
                                ),
                                Expanded(
                                  child: _feeStat(
                                    'Due',
                                    Formatters.inr(remaining, decimals: true),
                                    color: remaining > 0 ? AppColors.rose : AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            const Divider(),
                            const SizedBox(height: 6),
                            const Text(
                              'Installments & PDF Receipts',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                            ),
                            if (payments.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Text(
                                  'No installment payments recorded yet. Receipts will appear here once payment is recorded.',
                                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                                ),
                              )
                            else
                              ...payments.map((p) {
                                final pid = Formatters.toInt(p['id']);
                                return Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceMuted,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: AppColors.borderSlate),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${Formatters.inr(p['amount'])} • ${Formatters.label(p['paymentMethod']?.toString())}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w800, fontSize: 14),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${Formatters.date(p['paymentDate'])} • #${p['receiptNumber'] ?? pid}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 12, color: AppColors.textMuted),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        FilledButton.icon(
                                          onPressed: () => _showReceipt(
                                            paymentId: pid,
                                            feeContext: fee,
                                            paymentContext: p,
                                          ),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: const Color(0xFF0F464C),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12, vertical: 8),
                                          ),
                                          icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                                          label: const Text('Receipt',
                                              style: TextStyle(fontSize: 12)),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
                if (_students.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const SectionHeader(title: 'Enrolled Academy Courses'),
                  const SizedBox(height: 10),
                  ..._students.map((st) {
                    final stPayments = ((st['payments'] as List?) ?? const [])
                        .cast<Map<String, dynamic>>();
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
                                    (st['courseName'] ?? st['course_name'] ?? 'Course').toString(),
                                    style:
                                        const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusBadge.fromStatus(st['status']?.toString()),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Student Code: ${st['studentCode'] ?? st['student_code'] ?? '—'}',
                              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _feeStat('Total Fee',
                                      Formatters.inr(st['totalFees'] ?? st['total_fees'])),
                                ),
                                Expanded(
                                  child: _feeStat(
                                      'Paid', Formatters.inr(st['paidAmount'] ?? st['paid_amount']),
                                      color: AppColors.emerald),
                                ),
                                Expanded(
                                  child: _feeStat(
                                      'Pending',
                                      Formatters.inr(st['pendingAmount'] ?? st['pending_amount']),
                                      color: AppColors.rose),
                                ),
                              ],
                            ),
                            if (stPayments.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              const Divider(),
                              ...stPayments.map((p) {
                                final pid = Formatters.toInt(p['id']);
                                return Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${Formatters.inr(p['amount'])} • ${Formatters.date(p['paymentDate'])} • #${p['receiptNumber'] ?? pid}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 12.5, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      OutlinedButton(
                                        onPressed: () => _showReceipt(
                                          paymentId: pid,
                                          feeContext: st,
                                          paymentContext: p,
                                          isCourseStudent: true,
                                        ),
                                        child: const Text('Receipt'),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
    );
  }

  Widget _feeStat(String label, String val, {Color color = AppColors.textPrimary}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(val, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: color)),
        ),
      ],
    );
  }

  Widget _buildPayslipsTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: _payslips.isEmpty
          ? ListView(
              children: const [
                EmptyStateView(
                  icon: Icons.payments_outlined,
                  title: 'No Payslips Available',
                  subtitle: 'Generated monthly salary slips will appear here.',
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              itemCount: _payslips.length,
              itemBuilder: (_, idx) {
                final p = _payslips[idx];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ExecutiveCard(
                    onTap: () => _openPayslipSheet(p),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: AppColors.tealSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.description_outlined,
                              color: AppColors.tealPrimary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Salary • ${p['monthYear'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                              Text(
                                'Net Pay: ${Formatters.inr(p['netSalary'])}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: AppColors.tealPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusBadge.fromStatus(p['paymentStatus']?.toString()),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildExpensesTab() {
    return RefreshIndicator(
      onRefresh: _load,
      child: _expenses.isEmpty
          ? ListView(
              children: const [
                EmptyStateView(
                  icon: Icons.receipt_outlined,
                  title: 'No Expense Claims',
                  subtitle: 'Tap New Expense to submit a reimbursement request.',
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              itemCount: _expenses.length,
              itemBuilder: (_, idx) {
                final e = _expenses[idx];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ExecutiveCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (e['title'] ?? '').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                Formatters.date(e['created_at']),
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
                              Formatters.inr(e['total_amount']),
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                            ),
                            const SizedBox(height: 4),
                            StatusBadge.fromStatus(e['status']?.toString()),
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
}
