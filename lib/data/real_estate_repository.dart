import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:salguri_core/salguri_core.dart';

import '../core/models/document_template.dart';

/// Every write goes through the outbox: sent now when online, kept on the
/// phone and sent once back online otherwise (then this throws an ApiError
/// that isQueued, whose message says so). A refusal comes back at once.
Future<dynamic> _send(String method, String path, {Object? body, String label = ''}) =>
    Salguri.instance.outbox.run(method: method, path: path, body: body, kind: 'action', label: label);

/// The days and times a listing can be viewed (`/public/listings/{id}/viewing-slots`).
class ViewingSlots {
  const ViewingSlots({required this.usesSlots, required this.days});

  /// False when the business hasn't set its hours: any day and time can be asked for.
  final bool usesSlots;

  /// Free times ("10:30", 24-hour) by day.
  final Map<DateTime, List<String>> days;

  List<String> timesOn(DateTime day) => days[DateTime(day.year, day.month, day.day)] ?? const [];
}

/// A viewing the customer asked for (`/me/viewings`).
class Viewing {
  const Viewing({
    required this.id,
    required this.listingId,
    required this.listingTitle,
    required this.date,
    required this.time,
    required this.people,
    required this.status,
    this.businessNote,
    this.businessId,
  });

  final String id;
  final String listingId;

  /// The business showing the listing (to message its agent).
  final String? businessId;
  final String listingTitle;
  final DateTime date;
  final String time;
  final int people;

  /// requested | confirmed | declined | cancelled | completed | no_show
  final String status;
  final String? businessNote;

  factory Viewing.fromJson(Map<String, dynamic> j) => Viewing(
        id: j['id'] as String,
        listingId: j['listing_id'] as String,
        listingTitle: j['listing_title'] as String? ?? '',
        date: DateTime.parse(j['date'] as String),
        time: j['time'] as String,
        people: j['people'] as int? ?? 1,
        status: j['status'] as String,
        businessNote: j['business_note'] as String?,
        businessId: j['business_id'] as String?,
      );
}

/// Viewings, rental applications, leases and inspections for the customer
/// app. Reads keep an offline copy; asking for a viewing, applying, signing
/// and answering need a connection, since the server decides.
class RealEstateRepository {
  RealEstateRepository._();
  static final RealEstateRepository instance = RealEstateRepository._();

  Salguri get _salguri => Salguri.instance;
  ApiClient get _api => _salguri.api;

  // ── Viewings ──

  Future<ViewingSlots> viewingSlots(String listingId, {int days = 14}) async {
    final json = await _api.get('/public/listings/$listingId/viewing-slots', query: {'days': days}) as Map<String, dynamic>;
    return ViewingSlots(
      usesSlots: json['uses_slots'] as bool? ?? false,
      days: {
        for (final d in json['days'] as List? ?? const [])
          _day(DateTime.parse((d as Map<String, dynamic>)['date'] as String)): [for (final t in d['times'] as List) t as String],
      },
    );
  }

  /// Asks for a viewing; [time] is 24-hour ("10:30"). [contactMethod]: app, phone or email.
  Future<Viewing> requestViewing({
    required String listingId,
    required DateTime date,
    required String time,
    int people = 1,
    String? notes,
    String contactMethod = 'app',
  }) async =>
      Viewing.fromJson(await _send('POST', '/me/viewings', body: {
        'listing_id': listingId,
        // The day itself, at midnight UTC, so the server sees the date that was picked.
        'date': DateTime.utc(date.year, date.month, date.day).toIso8601String(),
        'time': time,
        'people': people,
        'notes': notes,
        'contact_method': contactMethod,
      }) as Map<String, dynamic>);

  Future<Cached<List<Viewing>>> myViewings() async {
    final cached = await _salguri.cache.load('my_viewings', () => _api.get('/me/viewings', query: {'limit': 100}));
    final items = (cached.value as Map<String, dynamic>)['items'] as List;
    return Cached([for (final i in items) Viewing.fromJson(i as Map<String, dynamic>)], cached.savedAt, fromCache: cached.fromCache);
  }

  Future<Viewing> cancelViewing(String id) async =>
      Viewing.fromJson(await _send('POST', '/me/viewings/$id/cancel') as Map<String, dynamic>);

  // ── Applications ──

  Future<MyApplicationSummary> apply({
    required String listingId,
    num? monthlyIncome,
    String? message,
    String? phone,
    int? occupants,
    DateTime? moveInDate,
  }) async =>
      MyApplicationSummary.fromApi(await _send('POST', '/me/applications', body: {
        'listing_id': listingId,
        'monthly_income': monthlyIncome,
        'message': message,
        'phone': phone,
        'occupants': occupants,
        'move_in_date': moveInDate?.toUtc().toIso8601String(),
      }) as Map<String, dynamic>);

  Future<Cached<List<MyApplicationSummary>>> myApplications() async {
    final cached = await _salguri.cache.load('my_applications', () => _api.get('/me/applications', query: {'limit': 100}));
    final items = (cached.value as Map<String, dynamic>)['items'] as List;
    return Cached([for (final i in items) MyApplicationSummary.fromApi(i as Map<String, dynamic>)], cached.savedAt,
        fromCache: cached.fromCache);
  }

  Future<MyApplicationSummary> withdraw(String id) async =>
      MyApplicationSummary.fromApi(await _send('POST', '/me/applications/$id/withdraw') as Map<String, dynamic>);

  // ── Leases ──

  /// Leases sent to this person (as the main or a joint tenant), newest first.
  Future<Cached<List<MyLeaseSummary>>> myLeases() async {
    final cached = await _salguri.cache.load('my_leases', () => _api.get('/me/leases', query: {'limit': 100}));
    final items = (cached.value as Map<String, dynamic>)['items'] as List;
    return Cached([for (final i in items) MyLeaseSummary.fromApi(i as Map<String, dynamic>)], cached.savedAt,
        fromCache: cached.fromCache);
  }

  Future<MyLeaseSummary> lease(String id) async =>
      MyLeaseSummary.fromApi(await _api.get('/me/leases/$id') as Map<String, dynamic>);

  /// Accepting drafts the renewed lease, which the business then sends to sign.
  Future<MyLeaseSummary> answerRenewal(String leaseId, {required bool accept, String? note}) async =>
      MyLeaseSummary.fromApi(await _send('POST', '/me/leases/$leaseId/renewal/answer', body: {
        'accept': accept,
        'note': _text(note),
      }) as Map<String, dynamic>);

  /// Before signing: asks management to change the lease ([kind]: clause,
  /// rent, dates, reject_terms or other). Signing stops while they review it.
  /// Queued offline like the other answers.
  Future<MyLeaseSummary> requestChange(String leaseId, {required String kind, required String message}) async =>
      MyLeaseSummary.fromApi(await _send('POST', '/me/leases/$leaseId/change-request', body: {
        'kind': kind,
        'message': message.trim(),
      }) as Map<String, dynamic>);

  /// Asks the business to end the lease early on [endDate].
  Future<MyLeaseSummary> requestEarlyEnd(String leaseId, {required String reason, required DateTime endDate}) async =>
      MyLeaseSummary.fromApi(await _send('POST', '/me/leases/$leaseId/termination', body: {
        'reason': reason.trim(),
        'end_date': DateTime.utc(endDate.year, endDate.month, endDate.day).toIso8601String(),
      }) as Map<String, dynamic>);

  /// Answers the business's request to end the lease early.
  Future<MyLeaseSummary> answerEarlyEnd(String leaseId, {required bool accept, String? note}) async =>
      MyLeaseSummary.fromApi(await _send('POST', '/me/leases/$leaseId/termination/answer', body: {
        'accept': accept,
        'note': _text(note),
      }) as Map<String, dynamic>);

  // ── Inspections ──

  Future<Cached<List<MyInspectionSummary>>> myInspections() async {
    final cached = await _salguri.cache.load('my_inspections', () => _api.get('/me/inspections', query: {'limit': 100}));
    final items = (cached.value as Map<String, dynamic>)['items'] as List;
    return Cached([for (final i in items) MyInspectionSummary.fromApi(i as Map<String, dynamic>)], cached.savedAt,
        fromCache: cached.fromCache);
  }

  // ── Signing ──

  /// The API paths for a lease's document, and for signing it.
  static String leaseDocumentPath(String id) => '/me/leases/$id/document';
  static String leaseSignaturePath(String id) => '/me/leases/$id/signature';

  /// The same for an inspection's report.
  static String inspectionReportPath(String id) => '/me/inspections/$id/report';
  static String inspectionSignaturePath(String id) => '/me/inspections/$id/signature';

  /// The document to read and sign at [linkPath].
  Future<SigningDocument> document(String linkPath) async =>
      SigningDocument.fromApi(await _api.get(linkPath) as Map<String, dynamic>);

  /// Signs at [signPath]. When this is the last signature, the backend seals the document.
  Future<SubmitSignatureResult> sign({required String signPath, required String signerName, required Uint8List signaturePng}) async =>
      SubmitSignatureResult.fromApi(await _send('POST', signPath, body: {
        'signer_name': signerName,
        'signature_image': base64Encode(signaturePng),
        'consent': true,
      }) as Map<String, dynamic>);

  static String? _text(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// "10:30" as the person's clock shows it, e.g. "10:30 AM".
  static String displayTime(String time) {
    final parts = time.split(':');
    final at = DateTime(2000, 1, 1, int.parse(parts[0]), int.parse(parts[1]));
    return DateFormat.jm().format(at);
  }
}
