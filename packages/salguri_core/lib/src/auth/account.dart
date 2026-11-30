/// The signed-in person's own account (`GET /me`).
class Account {
  const Account({
    required this.uid,
    required this.accountType,
    required this.status,
    required this.language,
    required this.identityStatus,
    required this.signUpMethod,
    required this.createdAt,
    this.fullName,
    this.email,
    this.phone,
    this.avatarUrl,
    this.username,
    this.customerRoles = const [],
    this.deletionDueAt,
    this.reviewReason,
    this.statusReason,
    this.statusChangedAt,
    this.deleteAfter,
    this.welcomeBack = false,
    this.warning,
  });

  final String uid;

  /// customer | business
  final String accountType;

  /// pending_review | active | rejected | deactivated | deletion_pending |
  /// suspended | deleted. Anything else is read as pending_review, so an
  /// unknown state never lets the person in.
  final String status;
  final String? fullName;
  final String? email;
  final String? phone;
  final String? avatarUrl;
  final String? username;

  /// en | so: what notifications and emails are written in.
  final String language;
  final List<String> customerRoles;
  final String signUpMethod;
  final DateTime createdAt;

  /// none | submitted | approved | rejected: the ID check business accounts need.
  final String identityStatus;

  /// When the account will be deleted, if its owner asked (the same as [deleteAfter]).
  final DateTime? deletionDueAt;

  /// Why the team didn't approve it, when rejected.
  final String? reviewReason;

  /// Why the account is rejected or suspended.
  final String? statusReason;

  /// When [status] last changed (e.g. when the review was decided).
  final DateTime? statusChangedAt;

  /// While deletion_pending: when the account will be erased.
  final DateTime? deleteAfter;

  /// True once, on the first /me after signing in restored a deactivated
  /// or deletion-pending account: the apps say "Welcome back".
  final bool welcomeBack;

  /// The person's active warning from the Salguri team, if any.
  final AccountWarning? warning;

  static const knownStatuses = {
    'pending_review',
    'active',
    'rejected',
    'deactivated',
    'deletion_pending',
    'suspended',
    'deleted',
  };

  /// pending | approved | rejected: the team's review, derived from [status].
  String get reviewStatus => switch (status) {
        'rejected' => 'rejected',
        'active' || 'deactivated' || 'deletion_pending' => 'approved',
        _ => 'pending',
      };

  /// May use the app.
  bool get isApproved => status == 'active';
  bool get isPendingReview => status == 'pending_review';
  bool get isRejected => status == 'rejected';
  bool get isSuspended => status == 'suspended';
  bool get isDeleted => status == 'deleted';

  /// Suspended or deleted: the person can't use the app.
  bool get isBlocked => isSuspended || isDeleted;

  factory Account.fromJson(Map<String, dynamic> json) {
    final raw = json['status'] as String?;
    return Account(
      uid: json['uid'] as String,
      accountType: json['account_type'] as String,
      status: knownStatuses.contains(raw) ? raw! : 'pending_review',
      fullName: json['full_name'] as String?,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      username: json['username'] as String?,
      language: json['language'] as String? ?? 'en',
      customerRoles: [for (final r in json['customer_roles'] as List? ?? const []) r as String],
      signUpMethod: json['sign_up_method'] as String? ?? 'password',
      createdAt: DateTime.parse(json['created_at'] as String),
      identityStatus: json['identity_status'] as String? ?? 'none',
      deletionDueAt: DateTime.tryParse(json['deletion_due_at'] as String? ?? json['delete_after'] as String? ?? ''),
      reviewReason: json['review_reason'] as String? ?? (raw == 'rejected' ? json['status_reason'] as String? : null),
      statusReason: json['status_reason'] as String?,
      statusChangedAt: DateTime.tryParse(json['status_changed_at'] as String? ?? '')?.toLocal(),
      deleteAfter: DateTime.tryParse(json['delete_after'] as String? ?? json['deletion_due_at'] as String? ?? ''),
      welcomeBack: json['welcome_back'] as bool? ?? false,
      warning: AccountWarning.fromJson(json['warning'] as Map?),
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'account_type': accountType,
        'status': status,
        'full_name': fullName,
        'email': email,
        'phone': phone,
        'avatar_url': avatarUrl,
        'username': username,
        'language': language,
        'customer_roles': customerRoles,
        'sign_up_method': signUpMethod,
        'created_at': createdAt.toIso8601String(),
        'identity_status': identityStatus,
        'deletion_due_at': deletionDueAt?.toUtc().toIso8601String(),
        'review_status': reviewStatus,
        'review_reason': reviewReason,
        'status_reason': statusReason,
        'status_changed_at': statusChangedAt?.toUtc().toIso8601String(),
        'delete_after': deleteAfter?.toUtc().toIso8601String(),
        // Said once by the server; the copy on the device never repeats it.
        'welcome_back': false,
        'warning': warning?.toJson(),
      };
}

/// An active warning from the Salguri team, for a badge or banner:
/// `{level, ends_at}`. Used on the account and on businesses, listings,
/// agents, service posts and chats (`warning`, `business_warning`, ...).
class AccountWarning {
  const AccountWarning({required this.level, required this.endsAt});

  /// 1, 2 or 3.
  final int level;

  /// When the warning ends and the badge goes.
  final DateTime endsAt;

  /// Still running (the server drops ended ones, but a saved copy may be old).
  bool get isActive => endsAt.isAfter(DateTime.now());

  static AccountWarning? fromJson(Map? json) {
    if (json == null) return null;
    final ends = DateTime.tryParse(json['ends_at'] as String? ?? '');
    final level = (json['level'] as num?)?.toInt();
    if (ends == null || level == null) return null;
    return AccountWarning(level: level, endsAt: ends.toLocal());
  }

  Map<String, dynamic> toJson() => {'level': level, 'ends_at': endsAt.toUtc().toIso8601String()};
}

/// One warning in `GET /me/warnings` (or `GET /businesses/{id}/warnings`).
class WarningItem {
  const WarningItem({
    required this.id,
    required this.level,
    required this.reason,
    required this.category,
    required this.issuedAt,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    this.revokedAt,
    this.revokeReason,
  });

  final String id;
  final int level;
  final String reason;

  /// fraud | spam | harassment | fake_listing | payment_dispute | other
  final String category;
  final DateTime issuedAt;
  final DateTime startsAt;
  final DateTime endsAt;

  /// active | expired | revoked
  final String status;
  final DateTime? revokedAt;
  final String? revokeReason;

  bool get isActive => status == 'active' && endsAt.isAfter(DateTime.now());

  /// The same warning as a badge, while it runs.
  AccountWarning? get badge => isActive ? AccountWarning(level: level, endsAt: endsAt) : null;

  static DateTime _date(Object? v) =>
      (DateTime.tryParse(v as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0)).toLocal();

  factory WarningItem.fromJson(Map<String, dynamic> json) => WarningItem(
        id: json['id'] as String? ?? '',
        level: (json['level'] as num?)?.toInt() ?? 1,
        reason: json['reason'] as String? ?? '',
        category: json['category'] as String? ?? 'other',
        issuedAt: _date(json['issued_at']),
        startsAt: _date(json['starts_at'] ?? json['issued_at']),
        endsAt: _date(json['ends_at']),
        status: json['status'] as String? ?? 'expired',
        revokedAt: DateTime.tryParse(json['revoked_at'] as String? ?? '')?.toLocal(),
        revokeReason: json['revoke_reason'] as String?,
      );
}

/// `GET /me/mfa`: whether this session signed in with the authenticator
/// app, and which second factors the account has. The authenticator app is
/// optional in both apps.
class MfaStatus {
  const MfaStatus({required this.verified, required this.enrolledFactors});

  final bool verified;
  final List<String> enrolledFactors;

  bool get enrolled => enrolledFactors.isNotEmpty;

  factory MfaStatus.fromJson(Map<String, dynamic> json) => MfaStatus(
        verified: json['verified'] as bool? ?? false,
        enrolledFactors: [for (final f in json['enrolled_factors'] as List? ?? const []) f as String],
      );
}

/// Why and since when the Salguri team suspended the account that was just
/// signed out: the apps show it on their suspended screen instead of the
/// plain sign-in screen. Either field may be missing (older server).
class AccountSuspension {
  const AccountSuspension({this.reason, this.since});

  final String? reason;
  final DateTime? since;
}
