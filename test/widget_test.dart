import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:codeat_employee_app/core/api_client.dart';
import 'package:codeat_employee_app/core/receipt_pdf.dart';
import 'package:codeat_employee_app/core/session_store.dart';
import 'package:codeat_employee_app/main.dart';

void main() {
  testWidgets('CodeatEmployeeApp renders Codeat ERP LoginScreen when signed out',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionStore();
    await session.init();
    expect(session.baseUrl, 'https://erp.codeatinfotech.com');
    final api = ApiClient(session);

    await tester.pumpWidget(CodeatEmployeeApp(session: session, api: api));
    await tester.pumpAndSettle();

    expect(find.text('Codeat ERP'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });

  test('NormalizedFeeReceipt parses nested /api/fees/receipt/[id] JSON accurately', () {
    final raw = <String, dynamic>{
      'receiptNumber': 'REC-12345',
      'paymentDate': '2026-11-10T00:00:00.000Z',
      'paymentId': 9,
      'intern': {
        'name': 'Vishwa Rabari',
        'employeeId': 'EMP735802356',
        'email': 'vishwarabari057@gmail.com',
        'phone': '7861824790',
      },
      'payment': {
        'amount': 2500,
        'paymentMethod': 'upi_qr',
        'transactionId': 'TXN9988',
      },
      'fees': {
        'totalFees': 5000,
        'paidAmount': 2500,
        'remainingAmount': 2500,
      },
      'paymentHistory': [
        {
          'id': 9,
          'amount': 2500,
          'paymentDate': '2026-11-10T00:00:00.000Z',
          'paymentMethod': 'upi_qr',
          'receiptNumber': 'REC-12345',
        }
      ],
    };

    final parsed = NormalizedFeeReceipt.fromApi(
      raw,
      fallbackName: 'Fallback',
      fallbackCode: 'EMP000',
    );

    expect(parsed.receiptNumber, 'REC-12345');
    expect(parsed.internName, 'Vishwa Rabari');
    expect(parsed.employeeId, 'EMP735802356');
    expect(parsed.amount, 2500);
    expect(parsed.totalFees, 5000);
    expect(parsed.paidAmount, 2500);
    expect(parsed.remainingAmount, 2500);
    expect(parsed.isPaidInFull, isFalse);
    expect(parsed.paymentHistory.length, 1);
    expect(NormalizedFeeReceipt.formatWebRs(parsed.amount), 'Rs. 2,500.00');
    expect(NormalizedFeeReceipt.formatWebRs(parsed.totalFees), 'Rs. 5,000.00');
    expect(NormalizedFeeReceipt.formatWebRs(0), 'Rs. 0.00');
  });
}
