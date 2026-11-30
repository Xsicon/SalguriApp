/// Leases, inspections, their signing and rental applications as the API
/// (`/api/v1/me/...`) returns them to a tenant.
library;

DateTime? _date(Object? raw) => raw is String && raw.isNotEmpty ? DateTime.tryParse(raw)?.toLocal() : null;

/// One place on a template page: a party's signature, the signing date or
/// their name. Positions are fractions of the page (0 to 1).
class DocumentField {
  final String id;
  final String fieldType; // signature | date | text
  final String assignedRole; // tenant | business
  final int pageNumber;
  final double xPercent;
  final double yPercent;
  final double widthPercent;
  final double heightPercent;

  const DocumentField({
    required this.id,
    required this.fieldType,
    required this.assignedRole,
    required this.pageNumber,
    required this.xPercent,
    required this.yPercent,
    required this.widthPercent,
    required this.heightPercent,
  });

  factory DocumentField.fromApi(Map<String, dynamic> j) => DocumentField(
        id: j['id'] as String? ?? '',
        fieldType: j['type'] as String? ?? 'signature',
        assignedRole: j['role'] as String? ?? 'tenant',
        pageNumber: (j['page'] as num?)?.toInt() ?? 1,
        xPercent: (j['x'] as num?)?.toDouble() ?? 0,
        yPercent: (j['y'] as num?)?.toDouble() ?? 0,
        widthPercent: (j['width'] as num?)?.toDouble() ?? 0.3,
        heightPercent: (j['height'] as num?)?.toDouble() ?? 0.06,
      );
}

/// The document to read: the sealed copy, or before that the file to sign
/// with its template's fields and who has signed so far.
class SigningDocument {
  final String url;
  final List<DocumentField> fields;

  /// Roles that have signed: tenant, business, co_tenant_{uid}.
  final List<String> signedBy;

  /// True for the sealed copy (nothing left to sign).
  final bool sealed;

  const SigningDocument({required this.url, required this.fields, required this.signedBy, required this.sealed});

  factory SigningDocument.fromApi(Map<String, dynamic> j) => SigningDocument(
        url: j['url'] as String,
        fields: [for (final f in j['fields'] as List? ?? const []) DocumentField.fromApi(f as Map<String, dynamic>)],
        signedBy: [for (final r in j['signed_by'] as List? ?? const []) r as String],
        sealed: j['signed_by'] == null,
      );
}

class SubmitSignatureResult {
  /// True when this signature completed the document and it was sealed.
  final bool sealed;
  final List<String> signedBy;

  const SubmitSignatureResult({required this.sealed, required this.signedBy});

  factory SubmitSignatureResult.fromApi(Map<String, dynamic> j) => SubmitSignatureResult(
        sealed: j['sealed'] as bool? ?? false,
        signedBy: [for (final r in j['signed_by'] as List? ?? const []) r as String],
      );
}

/// New terms the business offered before the lease ends; status offered, accepted or declined.
class LeaseRenewalOffer {
  final DateTime endDate;
  final double monthlyRent;
  final String? note;
  final String status;

  const LeaseRenewalOffer({required this.endDate, required this.monthlyRent, required this.status, this.note});

  factory LeaseRenewalOffer.fromApi(Map<String, dynamic> j) => LeaseRenewalOffer(
        endDate: _date(j['end_date']) ?? DateTime.now(),
        monthlyRent: (j['monthly_rent'] as num?)?.toDouble() ?? 0,
        note: j['note'] as String?,
        status: j['status'] as String? ?? 'offered',
      );
}

/// A request to end the lease early; requestedBy tenant or business, status requested, accepted or declined.
class LeaseEarlyEnd {
  final String requestedBy;
  final String reason;
  final DateTime endDate;
  final String status;
  final String? responseNote;

  const LeaseEarlyEnd({required this.requestedBy, required this.reason, required this.endDate, required this.status, this.responseNote});

  factory LeaseEarlyEnd.fromApi(Map<String, dynamic> j) => LeaseEarlyEnd(
        requestedBy: j['requested_by'] as String? ?? 'business',
        reason: j['reason'] as String? ?? '',
        endDate: _date(j['end_date']) ?? DateTime.now(),
        status: j['status'] as String? ?? 'requested',
        responseNote: j['response_note'] as String?,
      );
}

/// A lease sent to this tenant (main or joint): to sign, active, or past.
class MyLeaseSummary {
  final String id;
  final String businessId;
  final String? listingId;
  final String unitLabel;
  final String propertyTitle;
  final String propertyAddress;

  /// pending_signature | signed | ended | terminated
  final String status;
  final String? statusReason;
  final String tenantUid;
  final String tenantName;
  final List<String> coTenantUids;
  final List<String> coTenantNames;
  final double monthlyRent;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool businessSigned;
  final bool tenantSigned;
  final bool hasDocument;
  final bool sealed;
  final String depositStatus;
  final double? depositAmount;
  final LeaseRenewalOffer? renewal;
  final LeaseEarlyEnd? earlyEnd;

  /// The full state: draft | pending_signature | action_required | signed |
  /// active | ended | terminated | archived ([status] is the older, coarser name).
  final String? state;

  /// While action_required: tenant_change_request | prerequisite_failed |
  /// signature_expired | countersign_pending.
  final String? actionReason;

  /// For prerequisite_failed: deposit | insurance | guarantor | other.
  final String? actionItem;
  final String? actionNote;

  /// The tenant's latest change request before signing, if any.
  final LeaseChangeRequestInfo? changeRequest;

  /// Taken back by the business before it was signed.
  bool get withdrawn => state == 'withdrawn';

  /// Signing is held: see [actionReason].
  bool get actionRequired => state == 'action_required';

  const MyLeaseSummary({
    required this.id,
    required this.businessId,
    required this.unitLabel,
    required this.propertyTitle,
    required this.propertyAddress,
    required this.status,
    required this.tenantUid,
    required this.tenantName,
    required this.monthlyRent,
    required this.businessSigned,
    required this.tenantSigned,
    this.listingId,
    this.statusReason,
    this.coTenantUids = const [],
    this.coTenantNames = const [],
    this.startDate,
    this.endDate,
    this.hasDocument = false,
    this.sealed = false,
    this.depositStatus = 'unpaid',
    this.depositAmount,
    this.renewal,
    this.earlyEnd,
    this.state,
    this.actionReason,
    this.actionItem,
    this.actionNote,
    this.changeRequest,
  });

  /// The role [uid] signs with: tenant for the main tenant, co_tenant_{uid} for a joint one.
  String signerRoleFor(String uid) => uid == tenantUid ? 'tenant' : 'co_tenant_$uid';

  factory MyLeaseSummary.fromApi(Map<String, dynamic> j) {
    final coTenants = [for (final c in j['co_tenants'] as List? ?? const []) c as Map<String, dynamic>];
    return MyLeaseSummary(
      id: j['id'] as String,
      businessId: j['business_id'] as String? ?? '',
      listingId: j['listing_id'] as String?,
      unitLabel: j['unit_label'] as String? ?? '',
      propertyTitle: j['property_title'] as String? ?? '',
      propertyAddress: j['property_address'] as String? ?? '',
      status: j['status'] as String? ?? 'pending_signature',
      statusReason: j['status_reason'] as String?,
      tenantUid: j['tenant_uid'] as String? ?? '',
      tenantName: j['tenant_name'] as String? ?? '',
      coTenantUids: [for (final c in coTenants) c['uid'] as String],
      coTenantNames: [for (final c in coTenants) c['name'] as String? ?? ''],
      monthlyRent: (j['monthly_rent'] as num?)?.toDouble() ?? 0,
      startDate: _date(j['start_date']),
      endDate: _date(j['end_date']),
      businessSigned: j['business_signed_at'] != null,
      tenantSigned: j['tenant_signed_at'] != null,
      hasDocument: j['has_document'] as bool? ?? false,
      sealed: j['sealed'] as bool? ?? false,
      depositStatus: j['deposit_status'] as String? ?? 'unpaid',
      depositAmount: (j['security_deposit'] as num?)?.toDouble(),
      renewal: j['renewal'] == null ? null : LeaseRenewalOffer.fromApi(j['renewal'] as Map<String, dynamic>),
      earlyEnd: j['termination'] == null ? null : LeaseEarlyEnd.fromApi(j['termination'] as Map<String, dynamic>),
      state: j['state'] as String?,
      actionReason: j['action_reason'] as String?,
      actionItem: j['action_item'] as String?,
      actionNote: j['action_note'] as String?,
      changeRequest: j['change_request'] is Map<String, dynamic>
          ? LeaseChangeRequestInfo.fromApi(j['change_request'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// A tenant's request to change a lease before signing it.
class LeaseChangeRequestInfo {
  /// clause | rent | dates | reject_terms | other
  final String kind;
  final String message;

  /// open | declined | accepted (the business's answer).
  final String status;
  final String? responseNote;
  final DateTime? requestedAt;

  const LeaseChangeRequestInfo({
    required this.kind,
    required this.message,
    required this.status,
    this.responseNote,
    this.requestedAt,
  });

  factory LeaseChangeRequestInfo.fromApi(Map<String, dynamic> j) => LeaseChangeRequestInfo(
        kind: j['kind'] as String? ?? 'other',
        message: j['message'] as String? ?? '',
        status: j['status'] as String? ?? 'open',
        responseNote: j['response_note'] as String?,
        requestedAt: _date(j['requested_at']),
      );
}

/// An inspection of the tenant's home: seen from when it's scheduled, its report once done.
class MyInspectionSummary {
  final String id;
  final String propertyTitle;
  final String title;

  /// move_in | move_out | routine | annual | other
  final String type;

  /// scheduled | in_progress | published | signature_required | signed | archived
  final String status;
  final DateTime? scheduledAt;
  final bool signOffRequired;
  final bool hasReport;
  final bool sealed;

  const MyInspectionSummary({
    required this.id,
    required this.propertyTitle,
    required this.title,
    required this.type,
    required this.status,
    required this.signOffRequired,
    this.scheduledAt,
    this.hasReport = false,
    this.sealed = false,
  });

  factory MyInspectionSummary.fromApi(Map<String, dynamic> j) => MyInspectionSummary(
        id: j['id'] as String,
        propertyTitle: j['property_title'] as String? ?? '',
        title: j['title'] as String? ?? '',
        type: j['type'] as String? ?? 'routine',
        status: j['status'] as String? ?? 'scheduled',
        scheduledAt: _date(j['scheduled_at']),
        signOffRequired: j['sign_off_required'] as bool? ?? false,
        hasReport: j['has_report'] as bool? ?? false,
        sealed: j['sealed'] as bool? ?? false,
      );
}

class MyApplicationSummary {
  final String id;
  final String? propertyId;
  final String propertyTitle;
  final String status;
  final double? monthlyIncome;
  final String? notes;
  final DateTime submittedAt;
  final DateTime? reviewedAt;
  final String? reviewerNotes;

  const MyApplicationSummary({
    required this.id,
    required this.propertyTitle,
    required this.status,
    required this.submittedAt,
    this.propertyId,
    this.monthlyIncome,
    this.notes,
    this.reviewedAt,
    this.reviewerNotes,
  });

  /// From the new API (`/me/applications`): what the business said is in
  /// [reviewerNotes] (their reasons, then their note).
  factory MyApplicationSummary.fromApi(Map<String, dynamic> j) {
    final reasons = [for (final r in j['public_reasons'] as List? ?? const []) r as String];
    final note = j['public_note'] as String?;
    final said = [...reasons, if (note != null && note.isNotEmpty) note].join(' · ');
    return MyApplicationSummary(
      id: j['id'] as String,
      propertyId: j['listing_id'] as String?,
      propertyTitle: j['listing_title'] as String? ?? '',
      status: j['status'] as String? ?? 'under_review',
      monthlyIncome: (j['monthly_income'] as num?)?.toDouble(),
      notes: j['message'] as String?,
      submittedAt: DateTime.tryParse(j['submitted_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      reviewedAt: DateTime.tryParse(j['reviewed_at'] as String? ?? '')?.toLocal(),
      reviewerNotes: said.isEmpty ? null : said,
    );
  }

  factory MyApplicationSummary.fromJson(Map<String, dynamic> j) => MyApplicationSummary(
        id: j['id'] as String,
        propertyId: j['property_id'] as String?,
        propertyTitle: (j['property_title'] as String?) ?? '',
        status: (j['status'] as String?) ?? 'under_review',
        monthlyIncome: (j['monthly_income'] as num?)?.toDouble(),
        notes: j['notes'] as String?,
        submittedAt: DateTime.tryParse(j['submitted_at'] as String? ?? '') ?? DateTime.now(),
        reviewedAt: j['reviewed_at'] == null ? null : DateTime.tryParse(j['reviewed_at'] as String),
        reviewerNotes: j['reviewer_notes'] as String?,
      );
}
