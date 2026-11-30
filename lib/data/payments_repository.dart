import 'dart:typed_data';

import 'package:salguri_core/salguri_core.dart';

import '../core/models/document_template.dart';
import '../core/models/invoice.dart';
import '../core/models/payments.dart';
import '../core/models/rental.dart';
import 'real_estate_repository.dart';

/// The tenant's rent and the payments they record. Salguri doesn't take
/// rent or deposits: the tenant records what they paid elsewhere (EVC Plus,
/// a bank, cash), with a photo of the receipt, and the business confirms
/// it. Recording works offline: it waits in the outbox, photo included,
/// and goes once the phone is back online.
class PaymentsRepository {
  PaymentsRepository._();
  static final PaymentsRepository instance = PaymentsRepository._();

  Salguri get _salguri => Salguri.instance;
  ApiClient get _api => _salguri.api;

  static const outboxKind = 'payment_receipt';

  /// The tenant's current rental: their signed lease (the most recent),
  /// with where its rent stands. Null when they rent nothing right now.
  Future<Rental?> activeRental() async {
    final leases = (await RealEstateRepository.instance.myLeases()).value;
    final lease = leases.where((l) => l.status == 'signed').firstOrNull;
    if (lease == null) return null;
    RentLedger? ledger;
    try {
      ledger = await rent(lease.id);
    } on ApiError catch (e) {
      if (!e.isOffline) rethrow;
    }
    return Rental.fromLease(lease, ledger);
  }

  /// The lease's rent month by month (this device's copy offline).
  Future<RentLedger> rent(String leaseId) async {
    final cached = await _salguri.cache.load('rent/$leaseId', () => _api.get('/me/leases/$leaseId/rent'));
    return RentLedger.fromApi(cached.value as Map<String, dynamic>);
  }

  /// Everything recorded, newest first: what still waits on this phone,
  /// then what the server has. [leaseId] keeps one lease's.
  Future<List<PaymentReceipt>> receipts({String? leaseId}) async {
    final cached = await _salguri.cache.load('my_receipts', () => _api.get('/me/payment-receipts', query: {'limit': 100}));
    final sent = [
      for (final r in (cached.value as Map<String, dynamic>)['items'] as List) PaymentReceipt.fromApi(r as Map<String, dynamic>),
    ];
    final all = [...queued(), ...sent];
    return leaseId == null ? all : [for (final r in all) if (r.leaseId == leaseId) r];
  }

  /// Receipts recorded offline that haven't gone yet (or were refused and wait to be retried).
  List<PaymentReceipt> queued() => [
        for (final item in _salguri.outbox.items.reversed)
          if (item.kind == outboxKind && item.status != OutboxStatus.sent)
            PaymentReceipt.queued(item.id, item.body as Map<String, dynamic>, item.createdAt.toLocal()),
      ];

  /// The business's name, to suggest as who was paid.
  Future<String?> businessName(String businessId) async {
    try {
      final cached = await _salguri.cache.load('business/$businessId', () => _api.get('/public/businesses/$businessId'));
      return (cached.value as Map<String, dynamic>)['name'] as String?;
    } on ApiError {
      return null;
    }
  }

  /// Records a payment for rent ([period] yyyy-MM) or the deposit of
  /// [lease]. The receipt photo, if any, goes up first. Returns once it's
  /// saved on the phone; it's sent straight away when online.
  Future<OutboxItem> record({
    required MyLeaseSummary lease,
    required String kind,
    String? period,
    required double amount,
    required DateTime paidAt,
    required String recipient,
    String? method,
    String? reference,
    Uint8List? receipt,
    String receiptExtension = 'jpg',
    String? invoiceId,
  }) {
    String? text(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    final uid = _salguri.account?.uid ?? (throw StateError('Not signed in'));
    return _salguri.outbox.add(
      method: 'POST',
      path: '/me/payment-receipts',
      kind: outboxKind,
      label: lease.propertyTitle,
      body: {
        'invoice_id': ?invoiceId,
        'kind': kind,
        'lease_id': lease.id,
        'period': kind == 'rent' ? period : null,
        'amount': amount,
        'paid_at': paidAt.toUtc().toIso8601String(),
        'recipient': recipient.trim(),
        'method': text(method),
        'reference': text(reference),
      },
      file: receipt == null
          ? null
          : OutboxFile(
              folder: 'receipts/$uid',
              extension: receiptExtension,
              contentType: FileUploads.contentTypeFor(receiptExtension),
              field: 'file_path',
            ),
      fileBytes: receipt,
    );
  }

  /// Records what the customer paid a provider for a service request,
  /// outside Salguri; the provider confirms it arrived. Queued like rent.
  Future<OutboxItem> recordService({
    required String requestId,
    required String label,
    required double amount,
    required DateTime paidAt,
    required String recipient,
    String? method,
    String? reference,
    Uint8List? receipt,
    String receiptExtension = 'jpg',
    String? invoiceId,
  }) {
    String? text(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    final uid = _salguri.account?.uid ?? (throw StateError('Not signed in'));
    return _salguri.outbox.add(
      method: 'POST',
      path: '/me/payment-receipts',
      kind: outboxKind,
      label: label,
      body: {
        'invoice_id': ?invoiceId,
        'kind': 'service',
        'service_request_id': requestId,
        'amount': amount,
        'paid_at': paidAt.toUtc().toIso8601String(),
        'recipient': recipient.trim(),
        'method': text(method),
        'reference': text(reference),
      },
      file: receipt == null
          ? null
          : OutboxFile(
              folder: 'receipts/$uid',
              extension: receiptExtension,
              contentType: FileUploads.contentTypeFor(receiptExtension),
              field: 'file_path',
            ),
      fileBytes: receipt,
    );
  }

  /// What was recorded for one service request, newest first.
  Future<List<PaymentReceipt>> serviceReceipts(String requestId) async {
    final all = await receipts();
    return [for (final r in all) if (r.serviceRequestId == requestId) r];
  }

  // ── Invoices ──

  /// The customer's invoices, newest first (this device's copy offline).
  Future<Cached<List<Invoice>>> invoices() async {
    final cached = await _salguri.cache.load('my_invoices', () => _api.get('/me/invoices', query: {'limit': 100}));
    final items = (cached.value as Map<String, dynamic>)['items'] as List;
    return Cached([for (final i in items) Invoice.fromApi(i as Map<String, dynamic>)], cached.savedAt,
        fromCache: cached.fromCache);
  }

  /// One invoice (this device's copy offline).
  Future<Invoice> invoice(String id) async {
    final cached = await _salguri.cache.load('invoice/$id', () => _api.get('/me/invoices/$id'));
    return Invoice.fromApi(cached.value as Map<String, dynamic>);
  }

  /// The receipts uploaded against an invoice, newest first, with what
  /// still waits on this phone for it.
  Future<List<PaymentReceipt>> invoiceReceipts(String id) async {
    final cached = await _salguri.cache.load('invoice/$id/receipts', () => _api.get('/me/invoices/$id/receipts'));
    final sent = [for (final r in cached.value as List? ?? const []) PaymentReceipt.fromApi(r as Map<String, dynamic>)];
    return [...queued().where((r) => r.invoiceId == id), ...sent];
  }

  /// A 15-minute link to the invoice as a PDF. Needs the connection.
  Future<String> invoicePdf(String id) async {
    final json = await _api.get('/me/invoices/$id/pdf') as Map<String, dynamic>;
    return json['url'] as String;
  }

  /// The open invoice for a lease's rent month or deposit, or a service
  /// request, from the saved list; null when there is none (yet). Receipts
  /// without one still go: the server finds or makes the invoice.
  Future<Invoice?> findInvoice({String? leaseId, String? kind, String? period, String? serviceRequestId}) async {
    try {
      final list = (await invoices()).value;
      return list.where((i) {
        if (!i.payable) return false;
        if (serviceRequestId != null) return i.serviceRequestId == serviceRequestId;
        return i.leaseId == leaseId && i.kind == kind && (kind != 'rent' || i.period == period);
      }).firstOrNull;
    } on ApiError {
      return null;
    }
  }

  /// Records a payment of [invoice] made outside Salguri, with the receipt
  /// photo if there is one. Queued like rent: it goes once online.
  Future<OutboxItem> recordInvoice({
    required Invoice invoice,
    required double amount,
    required DateTime paidAt,
    required String recipient,
    String? method,
    String? reference,
    Uint8List? receipt,
    String receiptExtension = 'jpg',
  }) {
    String? text(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    final uid = _salguri.account?.uid ?? (throw StateError('Not signed in'));
    return _salguri.outbox.add(
      method: 'POST',
      path: '/me/payment-receipts',
      kind: outboxKind,
      label: invoice.number.isEmpty ? invoice.title : invoice.number,
      body: {
        'invoice_id': invoice.id,
        'kind': invoice.kind,
        'lease_id': invoice.leaseId,
        'service_request_id': invoice.serviceRequestId,
        'period': invoice.kind == 'rent' ? invoice.period : null,
        'amount': amount,
        'paid_at': paidAt.toUtc().toIso8601String(),
        'recipient': recipient.trim(),
        'method': text(method),
        'reference': text(reference),
      },
      file: receipt == null
          ? null
          : OutboxFile(
              folder: 'receipts/$uid',
              extension: receiptExtension,
              contentType: FileUploads.contentTypeFor(receiptExtension),
              field: 'file_path',
            ),
      fileBytes: receipt,
    );
  }
}
