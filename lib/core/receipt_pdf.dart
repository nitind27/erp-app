import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'formatters.dart';
import 'theme.dart';

/// Normalizes receipt data from `/api/fees/receipt/[id]` or fallback fee/payment maps
/// into the exact nested structure used by the Codeat ERP web receipt generator.
class NormalizedFeeReceipt {
  final String receiptNumber;
  final String paymentDateRaw;
  final String internName;
  final String employeeId;
  final String email;
  final String phone;
  final double amount;
  final String paymentMethod;
  final String transactionId;
  final String notes;
  final double totalFees;
  final double paidAmount;
  final double remainingAmount;
  final List<Map<String, dynamic>> paymentHistory;

  const NormalizedFeeReceipt({
    required this.receiptNumber,
    required this.paymentDateRaw,
    required this.internName,
    required this.employeeId,
    required this.email,
    required this.phone,
    required this.amount,
    required this.paymentMethod,
    required this.transactionId,
    required this.notes,
    required this.totalFees,
    required this.paidAmount,
    required this.remainingAmount,
    required this.paymentHistory,
  });

  bool get isPaidInFull => remainingAmount <= 0;

  /// Exact web date format in header & receipt details: `05 November 2026`
  String get formattedPayDate {
    final dt = Formatters.parseDate(paymentDateRaw);
    if (dt == null) return Formatters.date(paymentDateRaw);
    return DateFormat('dd MMMM yyyy').format(dt.toLocal());
  }

  String get formattedMethod => Formatters.label(paymentMethod);

  /// Exact web `fmt(n)` digit format: `Rs. 5,000.00` (en_IN, 2 decimals)
  static String formatWebRs(dynamic value) {
    final amount = Formatters.toDouble(value);
    return 'Rs. ${NumberFormat('#,##0.00', 'en_IN').format(amount)}';
  }

  factory NormalizedFeeReceipt.fromApi(
    Map<String, dynamic> raw, {
    required String fallbackName,
    required String fallbackCode,
    String fallbackEmail = '',
  }) {
    final intern = (raw['intern'] as Map<String, dynamic>?) ?? const {};
    final payment = (raw['payment'] as Map<String, dynamic>?) ?? const {};
    final fees = (raw['fees'] as Map<String, dynamic>?) ?? const {};
    final historyRaw = (raw['paymentHistory'] as List?) ?? const [];

    return NormalizedFeeReceipt(
      receiptNumber:
          (raw['receiptNumber'] ?? raw['receipt_number'] ?? raw['paymentId'] ?? raw['id'] ?? 'N/A')
              .toString(),
      paymentDateRaw:
          (raw['paymentDate'] ?? raw['payment_date'] ?? payment['paymentDate'] ?? '').toString(),
      internName: (intern['name'] ??
              raw['employeeName'] ??
              '${raw['first_name'] ?? fallbackName} ${raw['last_name'] ?? ''}')
          .toString()
          .trim(),
      employeeId:
          (intern['employeeId'] ?? raw['emp_id'] ?? raw['employeeCode'] ?? fallbackCode)
              .toString(),
      email: (intern['email'] ?? raw['email'] ?? fallbackEmail).toString(),
      phone: (intern['phone'] ?? raw['phone'] ?? '').toString(),
      amount: Formatters.toDouble(payment['amount'] ?? raw['amount']),
      paymentMethod:
          (payment['paymentMethod'] ?? raw['paymentMethod'] ?? raw['payment_method'] ?? 'cash')
              .toString(),
      transactionId:
          (payment['transactionId'] ?? raw['transactionId'] ?? raw['transaction_id'] ?? '')
              .toString(),
      notes: (payment['notes'] ?? raw['notes'] ?? '').toString(),
      totalFees: Formatters.toDouble(fees['totalFees'] ?? raw['totalFees'] ?? raw['total_fees']),
      paidAmount: Formatters.toDouble(fees['paidAmount'] ?? raw['paidAmount'] ?? raw['paid_amount']),
      remainingAmount: Formatters.toDouble(
          fees['remainingAmount'] ?? raw['remainingAmount'] ?? raw['remaining_amount']),
      paymentHistory: historyRaw.whereType<Map<String, dynamic>>().toList(),
    );
  }
}

/// Builds, previews, downloads & shares the exact Codeat Infotech Web Fee Payment Receipt PDF.
class ReceiptPdfHelper {
  ReceiptPdfHelper._();

  static Future<Uint8List> buildFeeReceiptPdf(NormalizedFeeReceipt r) async {
    final doc = pw.Document();
    pw.MemoryImage? logoImage;
    try {
      final bytes = await rootBundle.load('assets/images/logo_wide.png');
      logoImage = pw.MemoryImage(bytes.buffer.asUint8List());
    } catch (_) {}

    final headerTeal = PdfColor.fromInt(0xFF0F464C); // rgb(15, 70, 76)
    final cyanAccent = PdfColor.fromInt(0xFF00BCD4); // rgb(0, 188, 212)
    final softAqua = PdfColor.fromInt(0xFFA0D7DC);
    final slateLabel = PdfColor.fromInt(0xFF82969B);
    final slateText = PdfColor.fromInt(0xFF505F64);
    final darkInk = PdfColor.fromInt(0xFF141E23);
    final border = PdfColor.fromInt(0xFFD2DCE0);
    final pageBg = PdfColor.fromInt(0xFFF8FAFC);
    final greenBadge = PdfColor.fromInt(0xFF22C55E);
    final redBadge = PdfColor.fromInt(0xFFDC2626);
    final rowGreenBg = PdfColor.fromInt(0xFFF0FCF4);
    final rowRedBg = PdfColor.fromInt(0xFFFFF3F3);
    final rowInfoBg = PdfColor.fromInt(0xFFF8FCFD);

    final generatedStr = DateFormat('dd/MM/yyyy, hh:mm:ss a').format(DateTime.now());

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(20),
        build: (ctx) => pw.Container(
          color: pageBg,
          padding: const pw.EdgeInsets.all(8),
          child: pw.Container(
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              border: pw.Border.all(color: border, width: 0.8),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                // ── HEADER BAND (identical to web fees/page.js) ──
                pw.Container(
                  padding: const pw.EdgeInsets.fromLTRB(20, 18, 20, 16),
                  decoration: pw.BoxDecoration(
                    color: headerTeal,
                    borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(10)),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Row(
                        children: [
                          if (logoImage != null) ...[
                            pw.Image(logoImage, height: 34),
                            pw.SizedBox(width: 10),
                          ],
                          pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                'CODEAT INFOTECH',
                                style: pw.TextStyle(
                                  color: PdfColors.white,
                                  fontSize: 18,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                              pw.SizedBox(height: 3),
                              pw.Text(
                                'Internship Management System',
                                style: pw.TextStyle(color: softAqua, fontSize: 9),
                              ),
                              pw.Text(
                                'Surat, Gujarat, India',
                                style: pw.TextStyle(color: softAqua, fontSize: 9),
                              ),
                            ],
                          ),
                        ],
                      ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text(
                            'RECEIPT',
                            style: pw.TextStyle(
                              color: PdfColors.white,
                              fontSize: 26,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.SizedBox(height: 4),
                          pw.Text(
                            'No: ${r.receiptNumber}',
                            style: pw.TextStyle(color: softAqua, fontSize: 9),
                          ),
                          pw.Text(
                            'Date: ${r.formattedPayDate}',
                            style: pw.TextStyle(color: softAqua, fontSize: 9),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                pw.Container(height: 3, color: cyanAccent),

                // ── BODY ──
                pw.Padding(
                  padding: const pw.EdgeInsets.fromLTRB(20, 18, 20, 14),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      // BILLED TO (left) & RECEIPT DETAILS (right)
                      pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Expanded(
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'BILLED TO',
                                  style: pw.TextStyle(
                                    color: slateLabel,
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                                pw.SizedBox(height: 6),
                                pw.Text(
                                  r.internName,
                                  style: pw.TextStyle(
                                    color: darkInk,
                                    fontSize: 13,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                                pw.SizedBox(height: 4),
                                pw.Text(
                                  'Employee ID: ${r.employeeId}',
                                  style: pw.TextStyle(color: slateText, fontSize: 9),
                                ),
                                if (r.email.isNotEmpty)
                                  pw.Text(
                                    'Email: ${r.email}',
                                    style: pw.TextStyle(color: slateText, fontSize: 9),
                                  ),
                                if (r.phone.isNotEmpty)
                                  pw.Text(
                                    'Phone: ${r.phone}',
                                    style: pw.TextStyle(color: slateText, fontSize: 9),
                                  ),
                              ],
                            ),
                          ),
                          pw.SizedBox(width: 16),
                          pw.Expanded(
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  'RECEIPT DETAILS',
                                  style: pw.TextStyle(
                                    color: slateLabel,
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                                pw.SizedBox(height: 6),
                                _metaLine('Receipt No:', r.receiptNumber, slateText, darkInk),
                                _metaLine('Payment Date:', r.formattedPayDate, slateText, darkInk),
                                _metaLine('Payment Method:', r.formattedMethod, slateText, darkInk),
                                if (r.transactionId.isNotEmpty)
                                  _metaLine('Transaction ID:', r.transactionId, slateText, darkInk),
                              ],
                            ),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 14),
                      pw.Divider(color: border, thickness: 0.6),
                      pw.SizedBox(height: 12),

                      // AMOUNT PAID HERO BOX
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: pw.BoxDecoration(
                          color: headerTeal,
                          borderRadius: pw.BorderRadius.circular(6),
                        ),
                        child: pw.Stack(
                          children: [
                            pw.Center(
                              child: pw.Column(
                                children: [
                                  pw.Text(
                                    'AMOUNT PAID',
                                    style: pw.TextStyle(color: softAqua, fontSize: 8.5),
                                  ),
                                  pw.SizedBox(height: 5),
                                  pw.Text(
                                    NormalizedFeeReceipt.formatWebRs(r.amount),
                                    style: pw.TextStyle(
                                      color: PdfColors.white,
                                      fontSize: 22,
                                      fontWeight: pw.FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            pw.Positioned(
                              right: 0,
                              top: 0,
                              child: pw.Container(
                                padding:
                                    const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: pw.BoxDecoration(
                                  color: r.isPaidInFull ? greenBadge : redBadge,
                                  borderRadius: pw.BorderRadius.circular(4),
                                ),
                                child: pw.Text(
                                  r.isPaidInFull ? 'PAID IN FULL' : 'PARTIAL',
                                  style: pw.TextStyle(
                                    color: PdfColors.white,
                                    fontSize: 7.5,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      pw.SizedBox(height: 18),

                      // FEES BREAKDOWN TABLE
                      pw.Text(
                        'FEES BREAKDOWN',
                        style: pw.TextStyle(
                          color: slateLabel,
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      pw.Container(
                        decoration: pw.BoxDecoration(border: pw.Border.all(color: border)),
                        child: pw.Column(
                          children: [
                            pw.Container(
                              color: PdfColor.fromInt(0xFFF0F5F8),
                              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              child: pw.Row(
                                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                                children: [
                                  pw.Text('DESCRIPTION',
                                      style: pw.TextStyle(
                                          color: slateText,
                                          fontSize: 8.5,
                                          fontWeight: pw.FontWeight.bold)),
                                  pw.Text('AMOUNT',
                                      style: pw.TextStyle(
                                          color: slateText,
                                          fontSize: 8.5,
                                          fontWeight: pw.FontWeight.bold)),
                                ],
                              ),
                            ),
                            _breakdownRow(
                              'Total Course Fees',
                              NormalizedFeeReceipt.formatWebRs(r.totalFees),
                              bg: rowInfoBg,
                              border: border,
                              textColor: slateText,
                            ),
                            _breakdownRow(
                              'Amount Paid (This Receipt)',
                              NormalizedFeeReceipt.formatWebRs(r.amount),
                              bg: rowGreenBg,
                              border: border,
                              textColor: darkInk,
                            ),
                            _breakdownRow(
                              'Total Paid to Date',
                              NormalizedFeeReceipt.formatWebRs(r.paidAmount),
                              bg: rowGreenBg,
                              border: border,
                              textColor: darkInk,
                            ),
                            _breakdownRow(
                              'Balance Remaining',
                              NormalizedFeeReceipt.formatWebRs(r.remainingAmount),
                              bg: r.isPaidInFull ? rowGreenBg : rowRedBg,
                              border: border,
                              textColor: r.isPaidInFull
                                  ? PdfColor.fromInt(0xFF16823C)
                                  : PdfColor.fromInt(0xFFB41E1E),
                              boldLabel: true,
                            ),
                          ],
                        ),
                      ),

                      if (r.paymentHistory.isNotEmpty) ...[
                        pw.SizedBox(height: 18),
                        pw.Text(
                          'PAYMENT HISTORY',
                          style: pw.TextStyle(
                            color: slateLabel,
                            fontSize: 8.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 6),
                        pw.Container(
                          decoration: pw.BoxDecoration(border: pw.Border.all(color: border)),
                          child: pw.Column(
                            children: [
                              pw.Container(
                                color: headerTeal,
                                padding:
                                    const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                child: pw.Row(
                                  children: [
                                    pw.SizedBox(
                                      width: 20,
                                      child: pw.Text('#',
                                          style: pw.TextStyle(
                                              color: softAqua,
                                              fontSize: 8,
                                              fontWeight: pw.FontWeight.bold)),
                                    ),
                                    pw.Expanded(
                                      flex: 3,
                                      child: pw.Text('Receipt No',
                                          style: pw.TextStyle(
                                              color: softAqua,
                                              fontSize: 8,
                                              fontWeight: pw.FontWeight.bold)),
                                    ),
                                    pw.Expanded(
                                      flex: 2,
                                      child: pw.Text('Date',
                                          style: pw.TextStyle(
                                              color: softAqua,
                                              fontSize: 8,
                                              fontWeight: pw.FontWeight.bold)),
                                    ),
                                    pw.Expanded(
                                      flex: 2,
                                      child: pw.Text('Method',
                                          style: pw.TextStyle(
                                              color: softAqua,
                                              fontSize: 8,
                                              fontWeight: pw.FontWeight.bold)),
                                    ),
                                    pw.Expanded(
                                      flex: 2,
                                      child: pw.Text('Amount',
                                          textAlign: pw.TextAlign.right,
                                          style: pw.TextStyle(
                                              color: softAqua,
                                              fontSize: 8,
                                              fontWeight: pw.FontWeight.bold)),
                                    ),
                                  ],
                                ),
                              ),
                              for (var i = 0; i < r.paymentHistory.length; i++)
                                _historyRow(
                                  i + 1,
                                  r.paymentHistory[i],
                                  bg: i % 2 == 0
                                      ? PdfColor.fromInt(0xFFFAFCFD)
                                      : PdfColor.fromInt(0xFFF5F9FB),
                                  border: border,
                                  slateText: slateText,
                                  headerTeal: headerTeal,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                pw.Spacer(),

                // DOTTED TEAR LINE & FOOTER STUB
                pw.Padding(
                  padding: const pw.EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Container(
                        decoration: pw.BoxDecoration(
                          border: pw.Border(
                            top: pw.BorderSide(
                              color: PdfColor.fromInt(0xFFB4C3C8),
                              width: 0.7,
                              style: pw.BorderStyle.dashed,
                            ),
                          ),
                        ),
                        padding: const pw.EdgeInsets.only(top: 10),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              'CODEAT INFOTECH',
                              style: pw.TextStyle(
                                color: headerTeal,
                                fontSize: 9,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(height: 3),
                            pw.Text(
                              'Receipt: ${r.receiptNumber}  |  ${r.internName}  |  ${NormalizedFeeReceipt.formatWebRs(r.amount)}',
                              style: pw.TextStyle(color: slateText, fontSize: 8),
                            ),
                            pw.SizedBox(height: 8),
                            pw.Center(
                              child: pw.Text(
                                'This is a computer-generated receipt and does not require a physical signature.',
                                style: pw.TextStyle(
                                  color: slateLabel,
                                  fontSize: 7.5,
                                  fontStyle: pw.FontStyle.italic,
                                ),
                              ),
                            ),
                            pw.SizedBox(height: 2),
                            pw.Center(
                              child: pw.Text(
                                'Generated: $generatedStr',
                                style: pw.TextStyle(color: slateLabel, fontSize: 7.5),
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
        ),
      ),
    );

    return doc.save();
  }

  static pw.Widget _metaLine(String k, String v, PdfColor labelColor, PdfColor valColor) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: 82,
            child: pw.Text(k, style: pw.TextStyle(color: labelColor, fontSize: 8.5)),
          ),
          pw.Expanded(
            child: pw.Text(
              v,
              style: pw.TextStyle(color: valColor, fontSize: 8.5, fontWeight: pw.FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _breakdownRow(
    String label,
    String value, {
    required PdfColor bg,
    required PdfColor border,
    required PdfColor textColor,
    bool boldLabel = false,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: pw.BoxDecoration(
        color: bg,
        border: pw.Border(top: pw.BorderSide(color: border, width: 0.5)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              color: textColor,
              fontSize: 9,
              fontWeight: boldLabel ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              color: textColor,
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _historyRow(
    int index,
    Map<String, dynamic> p, {
    required PdfColor bg,
    required PdfColor border,
    required PdfColor slateText,
    required PdfColor headerTeal,
  }) {
    final amt = Formatters.toDouble(p['amount']);
    return pw.Container(
      decoration: pw.BoxDecoration(
        color: bg,
        border: pw.Border(top: pw.BorderSide(color: border, width: 0.4)),
      ),
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: 20,
            child: pw.Text('$index', style: pw.TextStyle(color: slateText, fontSize: 8)),
          ),
          pw.Expanded(
            flex: 3,
            child: pw.Text(
              (p['receiptNumber'] ?? p['receipt_number'] ?? '-').toString(),
              style: pw.TextStyle(color: slateText, fontSize: 8),
            ),
          ),
          pw.Expanded(
            flex: 2,
            child: pw.Text(
              Formatters.date(p['paymentDate'] ?? p['payment_date']),
              style: pw.TextStyle(color: slateText, fontSize: 8),
            ),
          ),
          pw.Expanded(
            flex: 2,
            child: pw.Text(
              Formatters.label((p['paymentMethod'] ?? p['payment_method'])?.toString()),
              style: pw.TextStyle(color: slateText, fontSize: 8),
            ),
          ),
          pw.Expanded(
            flex: 2,
            child: pw.Text(
              NormalizedFeeReceipt.formatWebRs(amt),
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(
                color: headerTeal,
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> openPreview(BuildContext context, NormalizedFeeReceipt receipt) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.navyDark,
            title: Text('Receipt-${receipt.receiptNumber}'),
          ),
          body: PdfPreview(
            canChangeOrientation: false,
            canChangePageFormat: false,
            pdfFileName: 'Receipt-${receipt.receiptNumber}.pdf',
            build: (_) => buildFeeReceiptPdf(receipt),
          ),
        ),
      ),
    );
  }

  static Future<String> downloadAndShare(NormalizedFeeReceipt receipt) async {
    final safeNo = receipt.receiptNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final bytes = await buildFeeReceiptPdf(receipt);
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/Receipt-$safeNo.pdf');
    await file.writeAsBytes(bytes, flush: true);
    await Printing.sharePdf(bytes: bytes, filename: 'Receipt-$safeNo.pdf');
    return file.path;
  }
}
