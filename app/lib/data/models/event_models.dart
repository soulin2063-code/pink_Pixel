class EventTypeItem {
  const EventTypeItem({
    required this.id,
    required this.code,
    required this.nameFr,
    required this.nameEn,
    required this.hasCallForPapers,
    required this.requiresPeerReview,
    required this.defaultReviewersCount,
    required this.hasPaidRegistration,
    this.scopeFr,
    this.circuitFr,
    this.minDelayDays,
  });

  final String id;
  final String code;
  final String nameFr;
  final String nameEn;
  final bool hasCallForPapers;
  final bool requiresPeerReview;
  final int defaultReviewersCount;
  final bool hasPaidRegistration;
  final String? scopeFr;
  final String? circuitFr;
  final int? minDelayDays;

  factory EventTypeItem.fromMap(Map<String, dynamic> map) {
    return EventTypeItem(
      id: map['id'] as String,
      code: map['code'] as String,
      nameFr: map['name_fr'] as String,
      nameEn: map['name_en'] as String,
      hasCallForPapers: map['has_call_for_papers'] as bool? ?? true,
      requiresPeerReview: map['requires_peer_review'] as bool? ?? true,
      defaultReviewersCount: (map['default_reviewers_count'] as num?)?.toInt() ?? 2,
      hasPaidRegistration: map['has_paid_registration'] as bool? ?? true,
      scopeFr: map['scope_fr'] as String?,
      circuitFr: map['circuit_fr'] as String?,
      minDelayDays: (map['min_delay_days'] as num?)?.toInt(),
    );
  }
}

class InstitutionItem {
  const InstitutionItem({
    required this.id,
    this.code,
    required this.name,
    this.parentId,
    required this.kind,
  });

  final String id;
  final String? code;
  final String name;
  final String? parentId;
  final String kind;

  factory InstitutionItem.fromMap(Map<String, dynamic> map) {
    return InstitutionItem(
      id: map['id'] as String,
      code: map['code'] as String?,
      name: map['name'] as String,
      parentId: map['parent_id'] as String?,
      kind: map['kind'] as String? ?? 'university',
    );
  }
}

class EventItem {
  const EventItem({
    required this.id,
    required this.eventTypeId,
    required this.eventTypeFr,
    required this.institutionId,
    required this.institutionName,
    required this.titleFr,
    this.titleEn,
    required this.slug,
    required this.objectives,
    required this.venue,
    required this.startsAt,
    required this.endsAt,
    required this.plannedBudget,
    this.allocatedBudget,
    this.budgetCode,
    required this.currency,
    required this.status,
    required this.callStatus,
    required this.registrationStatus,
    required this.phase,
    this.submittedAt,
    this.approvedAt,
    this.latestReturnReason,
  });

  final String id;
  final String eventTypeId;
  final String eventTypeFr;
  final String institutionId;
  final String institutionName;
  final String titleFr;
  final String? titleEn;
  final String slug;
  final String objectives;
  final String venue;
  final DateTime startsAt;
  final DateTime endsAt;
  final int plannedBudget;
  final int? allocatedBudget;
  final String? budgetCode;
  final String currency;
  final String status;
  final String callStatus;
  final String registrationStatus;
  final String phase;
  final DateTime? submittedAt;
  final DateTime? approvedAt;
  final String? latestReturnReason;

  factory EventItem.fromMap(Map<String, dynamic> map) {
    return EventItem(
      id: map['id'] as String,
      eventTypeId: map['event_type_id'] as String,
      eventTypeFr: map['event_type_fr'] as String? ?? '',
      institutionId: map['institution_id'] as String,
      institutionName: map['institution_name'] as String? ?? '',
      titleFr: map['title_fr'] as String,
      titleEn: map['title_en'] as String?,
      slug: map['slug'] as String,
      objectives: map['objectives'] as String? ?? '',
      venue: map['venue'] as String? ?? '',
      startsAt: DateTime.parse(map['starts_at'] as String),
      endsAt: DateTime.parse(map['ends_at'] as String),
      plannedBudget: (map['planned_budget'] as num?)?.toInt() ?? 0,
      allocatedBudget: (map['allocated_budget'] as num?)?.toInt(),
      budgetCode: map['budget_code'] as String?,
      currency: map['currency'] as String? ?? 'DZD',
      status: map['status'] as String,
      callStatus: map['call_status'] as String? ?? 'not_open',
      registrationStatus: map['registration_status'] as String? ?? 'not_open',
      phase: map['phase'] as String? ?? 'upcoming',
      submittedAt: map['submitted_at'] != null
          ? DateTime.tryParse(map['submitted_at'] as String)
          : null,
      approvedAt: map['approved_at'] != null
          ? DateTime.tryParse(map['approved_at'] as String)
          : null,
      latestReturnReason: map['latest_return_reason'] as String?,
    );
  }
}

class ValidationInboxItem {
  const ValidationInboxItem({
    required this.id,
    required this.eventTypeFr,
    required this.institutionId,
    required this.institutionName,
    required this.organizerName,
    required this.titleFr,
    required this.slug,
    required this.venue,
    required this.startsAt,
    required this.endsAt,
    required this.plannedBudget,
    this.allocatedBudget,
    this.budgetCode,
    required this.status,
    this.submittedAt,
    required this.canValidateN2,
    required this.canValidateN3,
  });

  final String id;
  final String eventTypeFr;
  final String institutionId;
  final String institutionName;
  final String organizerName;
  final String titleFr;
  final String slug;
  final String venue;
  final DateTime startsAt;
  final DateTime endsAt;
  final int plannedBudget;
  final int? allocatedBudget;
  final String? budgetCode;
  final String status;
  final DateTime? submittedAt;
  final bool canValidateN2;
  final bool canValidateN3;

  factory ValidationInboxItem.fromMap(Map<String, dynamic> map) {
    return ValidationInboxItem(
      id: map['id'] as String,
      eventTypeFr: map['event_type_fr'] as String? ?? '',
      institutionId: map['institution_id'] as String,
      institutionName: map['institution_name'] as String? ?? '',
      organizerName: map['organizer_name'] as String? ?? '',
      titleFr: map['title_fr'] as String,
      slug: map['slug'] as String,
      venue: map['venue'] as String? ?? '',
      startsAt: DateTime.parse(map['starts_at'] as String),
      endsAt: DateTime.parse(map['ends_at'] as String),
      plannedBudget: (map['planned_budget'] as num?)?.toInt() ?? 0,
      allocatedBudget: (map['allocated_budget'] as num?)?.toInt(),
      budgetCode: map['budget_code'] as String?,
      status: map['status'] as String,
      submittedAt: map['submitted_at'] != null
          ? DateTime.tryParse(map['submitted_at'] as String)
          : null,
      canValidateN2: map['can_validate_n2'] as bool? ?? false,
      canValidateN3: map['can_validate_n3'] as bool? ?? false,
    );
  }
}

class EventTimelineItem {
  const EventTimelineItem({
    required this.entryId,
    required this.entrySource,
    required this.title,
    this.actorName,
    this.details,
    required this.isError,
    required this.isSuccess,
    required this.createdAt,
  });

  final String entryId;
  final String entrySource;
  final String title;
  final String? actorName;
  final String? details;
  final bool isError;
  final bool isSuccess;
  final DateTime createdAt;

  factory EventTimelineItem.fromMap(Map<String, dynamic> map) {
    return EventTimelineItem(
      entryId: map['entry_id'] as String,
      entrySource: map['entry_source'] as String? ?? 'audit',
      title: map['title'] as String,
      actorName: map['actor_name'] as String?,
      details: map['details'] as String?,
      isError: map['is_error'] as bool? ?? false,
      isSuccess: map['is_success'] as bool? ?? false,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class CommitteeMemberItem {
  const CommitteeMemberItem({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.isExternal,
    this.institutionId,
    this.institutionName,
    required this.affiliationText,
    this.invitedAt,
    this.acceptedAt,
  });

  final String id;
  final String fullName;
  final String email;
  final String role;
  final bool isExternal;
  final String? institutionId;
  final String? institutionName;
  final String affiliationText;
  final DateTime? invitedAt;
  final DateTime? acceptedAt;

  factory CommitteeMemberItem.fromMap(Map<String, dynamic> map) {
    return CommitteeMemberItem(
      id: map['id'] as String,
      fullName: map['full_name'] as String,
      email: map['email'] as String,
      role: map['role'] as String,
      isExternal: map['is_external'] as bool? ?? false,
      institutionId: map['institution_id'] as String?,
      institutionName: map['institution_name'] as String?,
      affiliationText: map['affiliation_text'] as String? ?? '',
      invitedAt: map['invited_at'] != null
          ? DateTime.tryParse(map['invited_at'] as String)
          : null,
      acceptedAt: map['accepted_at'] != null
          ? DateTime.tryParse(map['accepted_at'] as String)
          : null,
    );
  }
}

class AppNotificationItem {
  const AppNotificationItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.payload,
    this.readAt,
    required this.createdAt,
  });

  final String id;
  final String kind;
  final String title;
  final String body;
  final Map<String, dynamic> payload;
  final DateTime? readAt;
  final DateTime createdAt;

  factory AppNotificationItem.fromMap(Map<String, dynamic> map) {
    return AppNotificationItem(
      id: map['id'] as String,
      kind: map['kind'] as String,
      title: map['title'] as String,
      body: map['body'] as String,
      payload: Map<String, dynamic>.from(map['payload'] as Map? ?? const {}),
      readAt: map['read_at'] != null
          ? DateTime.tryParse(map['read_at'] as String)
          : null,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class DemoMailboxItem {
  const DemoMailboxItem({
    required this.id,
    required this.recipientName,
    required this.recipientEmail,
    required this.kind,
    required this.title,
    required this.body,
    required this.payload,
    required this.outboxStatus,
    required this.createdAt,
  });

  final String id;
  final String recipientName;
  final String recipientEmail;
  final String kind;
  final String title;
  final String body;
  final Map<String, dynamic> payload;
  final String outboxStatus;
  final DateTime createdAt;

  factory DemoMailboxItem.fromMap(Map<String, dynamic> map) {
    return DemoMailboxItem(
      id: map['id'] as String,
      recipientName: map['recipient_name'] as String,
      recipientEmail: map['recipient_email'] as String,
      kind: map['kind'] as String,
      title: map['title'] as String,
      body: map['body'] as String,
      payload: Map<String, dynamic>.from(map['payload'] as Map? ?? const {}),
      outboxStatus: map['outbox_status'] as String? ?? 'queued',
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class EventDetailItem {
  const EventDetailItem({
    required this.id,
    required this.eventTypeId,
    required this.eventTypeFr,
    required this.institutionId,
    required this.institutionName,
    required this.organizerName,
    required this.titleFr,
    this.titleEn,
    required this.slug,
    required this.objectives,
    required this.venue,
    required this.startsAt,
    required this.endsAt,
    this.callOpensAt,
    this.callClosesAt,
    required this.plannedBudget,
    this.allocatedBudget,
    this.budgetCode,
    required this.reviewersPerPaper,
    required this.status,
    required this.callStatus,
    required this.registrationStatus,
    required this.phase,
    this.submittedAt,
    this.approvedAt,
    required this.themes,
    this.latestReturnReason,
    required this.canValidateN2,
    required this.canValidateN3,
    required this.isOrganizer,
  });

  final String id;
  final String eventTypeId;
  final String eventTypeFr;
  final String institutionId;
  final String institutionName;
  final String organizerName;
  final String titleFr;
  final String? titleEn;
  final String slug;
  final String objectives;
  final String venue;
  final DateTime startsAt;
  final DateTime endsAt;
  final DateTime? callOpensAt;
  final DateTime? callClosesAt;
  final int plannedBudget;
  final int? allocatedBudget;
  final String? budgetCode;
  final int reviewersPerPaper;
  final String status;
  final String callStatus;
  final String registrationStatus;
  final String phase;
  final DateTime? submittedAt;
  final DateTime? approvedAt;
  final List<String> themes;
  final String? latestReturnReason;
  final bool canValidateN2;
  final bool canValidateN3;
  final bool isOrganizer;

  factory EventDetailItem.fromMap(Map<String, dynamic> map) {
    final rawThemes = map['themes'] as List<dynamic>? ?? const <dynamic>[];
    return EventDetailItem(
      id: map['id'] as String,
      eventTypeId: map['event_type_id'] as String,
      eventTypeFr: map['event_type_fr'] as String? ?? '',
      institutionId: map['institution_id'] as String,
      institutionName: map['institution_name'] as String? ?? '',
      organizerName: map['organizer_name'] as String? ?? '',
      titleFr: map['title_fr'] as String,
      titleEn: map['title_en'] as String?,
      slug: map['slug'] as String,
      objectives: map['objectives'] as String? ?? '',
      venue: map['venue'] as String? ?? '',
      startsAt: DateTime.parse(map['starts_at'] as String),
      endsAt: DateTime.parse(map['ends_at'] as String),
      callOpensAt: map['call_opens_at'] != null
          ? DateTime.tryParse(map['call_opens_at'] as String)
          : null,
      callClosesAt: map['call_closes_at'] != null
          ? DateTime.tryParse(map['call_closes_at'] as String)
          : null,
      plannedBudget: (map['planned_budget'] as num?)?.toInt() ?? 0,
      allocatedBudget: (map['allocated_budget'] as num?)?.toInt(),
      budgetCode: map['budget_code'] as String?,
      reviewersPerPaper: (map['reviewers_per_paper'] as num?)?.toInt() ?? 2,
      status: map['status'] as String,
      callStatus: map['call_status'] as String? ?? 'not_open',
      registrationStatus: map['registration_status'] as String? ?? 'not_open',
      phase: map['phase'] as String? ?? 'upcoming',
      submittedAt: map['submitted_at'] != null
          ? DateTime.tryParse(map['submitted_at'] as String)
          : null,
      approvedAt: map['approved_at'] != null
          ? DateTime.tryParse(map['approved_at'] as String)
          : null,
      themes: rawThemes.map((e) => e.toString()).toList(growable: false),
      latestReturnReason: map['latest_return_reason'] as String?,
      canValidateN2: map['can_validate_n2'] as bool? ?? false,
      canValidateN3: map['can_validate_n3'] as bool? ?? false,
      isOrganizer: map['is_organizer'] as bool? ?? false,
    );
  }
}
