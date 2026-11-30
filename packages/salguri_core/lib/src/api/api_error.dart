/// A call the backend refused, in its error format:
/// `{status, code, message, request_id, errors}`.
///
/// [message] is already in the person's language and fit to show as it
/// is; [code] is stable and is what the app should decide things on.
class ApiError implements Exception {
  const ApiError({
    required this.status,
    required this.code,
    required this.message,
    this.requestId,
    this.fieldErrors = const {},
    this.args = const {},
  });

  final int status;
  final String code;
  final String message;

  /// Quote this when reporting a problem; it finds the request in the logs.
  final String? requestId;

  /// Validation failures per request field (snake_case, as sent), e.g.
  /// {"email": [FieldProblem("INVALID_FORMAT", "Enter a valid email")]}.
  final Map<String, List<FieldProblem>> fieldErrors;

  /// What to show under [field], if anything is wrong with it.
  String? fieldMessage(String field) => fieldErrors[field]?.firstOrNull?.message;

  /// Extra details some errors carry, e.g. the current status in a conflict.
  final Map<String, dynamic> args;

  /// No answer at all: no connection, or the server couldn't be reached.
  static const offlineCode = 'OFFLINE';

  /// Not an error as such: the action was saved on the phone to be sent
  /// once back online ([Outbox.run]).
  static const queuedCode = 'QUEUED';

  bool get isOffline => code == offlineCode;

  /// The action was saved to be sent later; show [message], nothing went wrong.
  bool get isQueued => code == queuedCode;

  factory ApiError.fromJson(int status, Map<String, dynamic> json) => ApiError(
        status: status,
        code: json['code'] as String? ?? 'UNKNOWN',
        message: json['message'] as String? ?? '',
        requestId: json['request_id'] as String?,
        fieldErrors: {
          for (final e in (json['errors'] as Map<String, dynamic>? ?? {}).entries)
            e.key: [for (final v in e.value as List) FieldProblem.fromJson(v)],
        },
        args: json['args'] as Map<String, dynamic>? ?? const {},
      );

  factory ApiError.offline(String message) => ApiError(status: 0, code: offlineCode, message: message);

  @override
  String toString() => 'ApiError($status $code: $message${requestId == null ? '' : ', request $requestId'})';
}

/// Codes the apps act on, from the backend's ErrorCodes and module errors.
abstract final class ApiErrorCodes {
  static const upgradeRequired = 'UPGRADE_REQUIRED';
  static const emailNotVerified = 'EMAIL_NOT_VERIFIED';
  static const registrationRequired = 'REGISTRATION_REQUIRED';
  static const wrongApp = 'WRONG_APP';
  static const accountSuspended = 'ACCOUNT_SUSPENDED';
  static const sessionRevoked = 'SESSION_REVOKED';
  static const mfaRequired = 'MFA_REQUIRED';
  static const unauthenticated = 'UNAUTHENTICATED';
  static const validationFailed = 'VALIDATION_FAILED';
  static const jobReassigned = 'JOB_REASSIGNED';
  static const membershipRequired = 'BUSINESS_MEMBERSHIP_REQUIRED';
  static const permissionRequired = 'BUSINESS_PERMISSION_REQUIRED';

  /// The business is deactivated or waiting to be deleted: only its owner
  /// can reactivate it.
  static const businessInactive = 'BUSINESS_INACTIVE';
  static const contractRequired = 'CONTRACT_REQUIRED';
  static const propertyArchived = 'PROPERTY_ARCHIVED';
  static const propertyInUse = 'PROPERTY_IN_USE';
  static const warningsExhausted = 'WARNINGS_EXHAUSTED';
  static const ownerIdNotApproved = 'OWNER_ID_NOT_APPROVED';
  static const inspectionSignoffRequired = 'INSPECTION_SIGNOFF_REQUIRED';
  static const leaseActionRequired = 'LEASE_ACTION_REQUIRED';
  static const invoiceLocked = 'INVOICE_LOCKED';
  static const invoiceStatusConflict = 'INVOICE_STATUS_CONFLICT';
  static const offerStatusConflict = 'OFFER_STATUS_CONFLICT';
  static const dealStatusConflict = 'DEAL_STATUS_CONFLICT';
}

/// One thing wrong with one field: a stable [code] (REQUIRED, TOO_LONG,
/// INVALID_FORMAT, WEAK_PASSWORD...) and the [message] to show.
class FieldProblem {
  const FieldProblem(this.code, this.message);

  final String code;
  final String message;

  factory FieldProblem.fromJson(Object? json) => json is Map<String, dynamic>
      ? FieldProblem(json['code'] as String? ?? 'INVALID_VALUE', json['message'] as String? ?? '')
      : FieldProblem('$json', '$json');

  @override
  String toString() => code;
}
