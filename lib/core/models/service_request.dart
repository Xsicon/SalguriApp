class ServiceRequest {
  final String id;
  final String userId;
  final String requestNumber;
  final String category; // may be a UUID
  final String? categoryName; // human-readable name from API or local lookup
  final String status;
  final String statusMessage;
  final int? etaMinutes;
  final String? description;
  final String? scheduledTime;
  final String? assignedAgentId;
  final String? assignedAgentUserId;
  final String? assignedAgentName;
  final double? assignedAgentRating;
  final int? assignedAgentDeals;
  final String? assignedAgentPhone;
  final String? assignedAgentAvatarUrl;
  final DateTime createdAt;

  /// The rental it's a repair for, if any (it goes to the property manager).
  final String? leaseId;

  /// The technician the provider sent, once there is one.
  final String? technicianName;

  /// The server's status as it is: searching, with_manager, accepted,
  /// in_progress, completed, cancelled or unmatched.
  final String rawStatus;

  /// Where the work stands once taken: assigned, en_route, arrived,
  /// in_progress, parts_needed, on_hold, completed.
  final String? jobStatus;

  /// The technician's last note (which parts, why it's on hold).
  final String? statusNote;

  /// A rental repair the property manager's own staff do.
  final bool inHouse;

  /// customer, business or manager.
  final String? cancelledBy;

  /// Nobody took it: the customer can look again.
  bool get isUnmatched => rawStatus == 'unmatched';

  /// The customer may still cancel: until the work itself starts.
  bool get canCancel =>
      const {'searching', 'with_manager', 'accepted'}.contains(rawStatus) &&
      !const {'in_progress', 'parts_needed', 'on_hold', 'completed'}.contains(jobStatus);

  /// The customer pays the provider directly (not a rental repair, which the manager pays).
  bool get customerPays => leaseId == null && !inHouse;

  String get shortNumber {
    final digits = requestNumber.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 4) return 'SR-${digits.substring(0, 4)}';
    if (digits.isNotEmpty) return 'SR-$digits';
    return 'SR-${id.substring(0, 4).toUpperCase()}';
  }

  /// Readable category — prefers categoryName, otherwise checks if category
  /// itself is human-readable (not a UUID).
  String get displayCategory {
    if (categoryName != null && categoryName!.isNotEmpty) return categoryName!;
    // If category looks like a UUID, return a generic label
    if (RegExp(r'^[0-9a-fA-F-]{20,}$').hasMatch(category)) {
      return 'Service';
    }
    return category;
  }

  String get displayTitle {
    if (description != null && description!.isNotEmpty) return description!;
    return '$displayCategory Request';
  }

  bool get hasAssignedAgent => assignedAgentId != null && assignedAgentName != null;

  String get agentInitials {
    if (assignedAgentName == null) return '?';
    return assignedAgentName!.split(' ').map((n) => n.isNotEmpty ? n[0] : '').join();
  }

  ServiceRequest copyWith({String? categoryName}) {
    return ServiceRequest(
      id: id,
      userId: userId,
      requestNumber: requestNumber,
      category: category,
      categoryName: categoryName ?? this.categoryName,
      status: status,
      statusMessage: statusMessage,
      etaMinutes: etaMinutes,
      description: description,
      scheduledTime: scheduledTime,
      assignedAgentId: assignedAgentId,
      assignedAgentUserId: assignedAgentUserId,
      assignedAgentName: assignedAgentName,
      assignedAgentRating: assignedAgentRating,
      assignedAgentDeals: assignedAgentDeals,
      assignedAgentPhone: assignedAgentPhone,
      assignedAgentAvatarUrl: assignedAgentAvatarUrl,
      createdAt: createdAt,
      leaseId: leaseId,
      technicianName: technicianName,
      rawStatus: rawStatus,
      jobStatus: jobStatus,
      statusNote: statusNote,
      inHouse: inHouse,
      cancelledBy: cancelledBy,
    );
  }

  const ServiceRequest({
    required this.id,
    required this.userId,
    required this.requestNumber,
    required this.category,
    this.categoryName,
    required this.status,
    this.statusMessage = '',
    this.etaMinutes,
    this.description,
    this.scheduledTime,
    this.assignedAgentId,
    this.assignedAgentUserId,
    this.assignedAgentName,
    this.assignedAgentRating,
    this.assignedAgentDeals,
    this.assignedAgentPhone,
    this.assignedAgentAvatarUrl,
    required this.createdAt,
    this.leaseId,
    this.technicianName,
    this.rawStatus = 'searching',
    this.jobStatus,
    this.statusNote,
    this.inHouse = false,
    this.cancelledBy,
  });

  /// The step the tracking screen shows: pending (finding a provider, or
  /// with the property manager), assigned, in_progress (on the way),
  /// arrived (at work), completed or cancelled.
  static String trackingStatus(Map<String, dynamic> j) => switch (j['status'] as String? ?? 'searching') {
        'completed' => 'completed',
        'cancelled' => 'cancelled',
        'accepted' || 'in_progress' => switch (j['job_status'] as String?) {
            'en_route' => 'in_progress',
            'arrived' || 'in_progress' || 'parts_needed' || 'on_hold' => 'arrived',
            _ => 'assigned',
          },
        _ => 'pending',
      };

  /// From `/me/service-requests`.
  factory ServiceRequest.fromApi(Map<String, dynamic> j) {
    final eta = DateTime.tryParse(j['eta_at'] as String? ?? '')?.toLocal();
    final preferred = DateTime.tryParse(j['preferred_at'] as String? ?? '')?.toLocal();
    final minutes = eta?.difference(DateTime.now()).inMinutes;
    return ServiceRequest(
      id: j['id'] as String,
      userId: '',
      requestNumber: j['id'] as String,
      category: j['category_id'] as String? ?? '',
      categoryName: j['category_name'] as String? ?? j['item_name'] as String?,
      status: trackingStatus(j),
      statusMessage: switch (j['status']) {
        'unmatched' => 'unmatched',
        'with_manager' => 'with_manager',
        'cancelled' => j['cancel_reason'] as String? ?? '',
        _ => j['job_status'] as String? ?? '',
      },
      etaMinutes: minutes == null || minutes < 0 ? null : minutes,
      description: j['title'] as String? ?? j['description'] as String?,
      scheduledTime: preferred?.toIso8601String(),
      assignedAgentId: j['provider_id'] as String?,
      assignedAgentUserId: j['provider_id'] as String?,
      assignedAgentName: j['provider_name'] as String? ?? j['manager_name'] as String?,
      assignedAgentPhone: j['provider_phone'] as String?,
      createdAt: DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      leaseId: j['lease_id'] as String?,
      technicianName: j['technician_name'] as String?,
      rawStatus: j['status'] as String? ?? 'searching',
      jobStatus: j['job_status'] as String?,
      statusNote: j['status_note'] as String?,
      inHouse: j['in_house'] as bool? ?? false,
      cancelledBy: j['cancelled_by'] as String?,
    );
  }

  factory ServiceRequest.fromJson(Map<String, dynamic> json) {
    return ServiceRequest(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      requestNumber: json['request_number'] as String,
      category: json['category'] as String,
      categoryName: json['category_name'] as String?,
      status: json['status'] as String? ?? 'pending',
      statusMessage: json['status_message'] as String? ?? '',
      etaMinutes: json['eta_minutes'] as int?,
      description: json['description'] as String?,
      scheduledTime: json['scheduled_time'] as String?,
      assignedAgentId: json['assigned_agent_id'] as String?,
      assignedAgentUserId: json['assigned_agent_user_id'] as String?,
      assignedAgentName: json['assigned_agent_name'] as String?,
      assignedAgentRating: (json['assigned_agent_rating'] as num?)?.toDouble(),
      assignedAgentDeals: json['assigned_agent_deals'] as int?,
      assignedAgentPhone: json['assigned_agent_phone'] as String?,
      assignedAgentAvatarUrl: json['assigned_agent_avatar_url'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
