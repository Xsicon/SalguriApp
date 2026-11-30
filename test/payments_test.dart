import 'package:flutter_test/flutter_test.dart';
import 'package:salguri/core/models/document_template.dart';
import 'package:salguri/core/models/payments.dart';
import 'package:salguri/core/models/rental.dart';

void main() {
  String period(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';
  final now = DateTime.now();
  final lastMonth = DateTime(now.year, now.month - 1);

  final ledger = RentLedger.fromApi({
    'lease_id': 'l1',
    'property_title': 'Sea view flat',
    'monthly_rent': 650,
    'deposit_status': 'unpaid',
    'months': [
      {'period': period(lastMonth), 'due_date': '${period(lastMonth)}-05T00:00:00Z', 'rent': 650, 'paid': 650, 'waiting': 0, 'status': 'paid', 'receipt_ids': ['r1']},
      {'period': period(now), 'due_date': '${period(now)}-05T00:00:00Z', 'rent': 650, 'paid': 0, 'waiting': 300, 'status': 'overdue', 'receipt_ids': ['r2']},
    ],
  });

  test('the next month to pay is the first not paid, with what is still to pay', () {
    expect(ledger.nextToPay?.period, period(now));
    expect(ledger.nextToPay?.stillToPay, 350);
    expect(ledger.current?.status, 'overdue');
  });

  test('the current rental is the signed lease with this month\'s rent status', () {
    final lease = MyLeaseSummary.fromApi({
      'id': 'l1',
      'business_id': 'b1',
      'listing_id': 'p1',
      'property_title': 'Sea view flat',
      'unit_label': '3B',
      'property_address': 'Lido, Mogadishu',
      'status': 'signed',
      'tenant_uid': 'u1',
      'tenant_name': 'Ayaan Warsame',
      'monthly_rent': 650,
      'security_deposit': 650,
      'start_date': '2026-01-05T00:00:00Z',
      'end_date': '2027-01-05T00:00:00Z',
    });
    final rental = Rental.fromLease(lease, ledger);
    expect(rental.id, 'l1');
    expect(rental.address, 'Sea view flat — 3B');
    expect(rental.businessId, 'b1');
    expect(rental.rentStatus, 'overdue');
    expect(rental.isPaid, isFalse);
    expect(rental.leaseTerm, '12');
    expect(rental.securityDeposit, 650);
  });

  test('a receipt still on the phone reads from the body it will be sent with', () {
    final receipt = PaymentReceipt.queued('q1', {'kind': 'rent', 'lease_id': 'l1', 'period': '2026-10', 'amount': 650, 'recipient': 'Hodan Homes'},
        DateTime(2026, 10, 28));
    expect(receipt.queued, isTrue);
    expect(receipt.status, 'submitted');
    expect(receipt.amount, 650);
  });
}
