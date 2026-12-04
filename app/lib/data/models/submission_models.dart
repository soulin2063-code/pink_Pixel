class OpenCallEventItem {
  const OpenCallEventItem({
    required this.id,
    required this.slug,
    required this.titleFr,
    this.titleEn,
    required this.institutionName,
    required this.venue,
    required this.startsAt,
    required this.endsAt,
    this.callClosesAt,
    required this.themes,
  });

  final String id;
  final String slug;
  final String titleFr;
  final String? titleEn;
  final String institutionName;
  final String venue;
  final DateTime startsAt;
  final DateTime endsAt;
  final DateTime? callClosesAt;
  final List<EventThemeOption> themes;

  factory OpenCallEventItem.fromMap(Map<String, dynamic> map) {
    final rawThemes = map['themes'] as List<dynamic>? ?? const [];
    return OpenCallEventItem(
      id: map['id'] as String,
      slug: map['slug'] as String,
      titleFr: map['title_fr'] as String,
      titleEn: map['title_en'] as String?,
      institutionName: map['institution_name'] as String? ?? '',
      venue: map['venue'] as String? ?? '',
      startsAt: DateTime.parse(map['starts_at'] as String),
      endsAt: DateTime.parse(map['ends_at'] as String),
      callClosesAt: map['call_closes_at'] != null
          ? DateTime.tryParse(map['call_closes_at'] as String)
          : null,
      themes: rawThemes
          .map((t) => EventThemeOption.fromMap(Map<String, dynamic>.from(t as Map)))
          .toList(growable: false),
    );
  }
}

class EventThemeOption {
  const EventThemeOption({required this.id, required this.title});
  final String id;
  final String title;

  factory EventThemeOption.fromMap(Map<String, dynamic> map) {
    return EventThemeOption(
      id: map['id'] as String,
      title: map['title'] as String,
    );
  }
}

class MySubmissionItem {
  const MySubmissionItem({
    required this.id,
    required this.eventId,
    required this.eventTitle,
    this.themeTitle,
    required this.number,
    required this.title,
    required this.abstractText,
    required this.keywords,
    required this.status,
    this.decision,
    this.decisionComment,
    this.reportReleasedAt,
    required this.version,
    required this.createdAt,
  });

  final String id;
  final String eventId;
  final String eventTitle;
  final String? themeTitle;
  final String number;
  final String title;
  final String abstractText;
  final List<String> keywords;
  final String status;
  final String? decision;
  final String? decisionComment;
  final DateTime? reportReleasedAt;
  final int version;
  final DateTime createdAt;

  factory MySubmissionItem.fromMap(Map<String, dynamic> map) {
    return MySubmissionItem(
      id: map['id'] as String,
      eventId: map['event_id'] as String,
      eventTitle: map['event_title'] as String? ?? '',
      themeTitle: map['theme_title'] as String?,
      number: map['number'] as String,
      title: map['title'] as String,
      abstractText: map['abstract'] as String? ?? '',
      keywords: (map['keywords'] as List<dynamic>? ?? const []).cast<String>(),
      status: map['status'] as String,
      decision: map['decision'] as String?,
      decisionComment: map['decision_comment'] as String?,
      reportReleasedAt: map['report_released_at'] != null
          ? DateTime.tryParse(map['report_released_at'] as String)
          : null,
      version: (map['version'] as num?)?.toInt() ?? 1,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class ReviewCriterionItem {
  const ReviewCriterionItem({
    required this.id,
    required this.eventId,
    required this.label,
    required this.weight,
    required this.sortOrder,
  });

  final String id;
  final String eventId;
  final String label;
  final int weight;
  final int sortOrder;

  factory ReviewCriterionItem.fromMap(Map<String, dynamic> map) {
    return ReviewCriterionItem(
      id: map['id'] as String,
      eventId: map['event_id'] as String,
      label: map['label'] as String,
      weight: (map['weight'] as num).toInt(),
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
    );
  }
}

class ReviewerSubmissionItem {
  const ReviewerSubmissionItem({
    required this.assignmentId,
    required this.submissionId,
    required this.eventId,
    required this.eventTitle,
    required this.submissionNumber,
    this.themeTitle,
    required this.title,
    required this.abstractText,
    required this.keywords,
    this.dueAt,
    required this.assignmentStatus,
    this.anonymizedFileId,
    this.myScores,
    this.myOverallScore,
    this.myCommentToAuthors,
    this.myConfidentialComment,
  });

  final String assignmentId;
  final String submissionId;
  final String eventId;
  final String eventTitle;
  final String submissionNumber;
  final String? themeTitle;
  final String title;
  final String abstractText;
  final List<String> keywords;
  final DateTime? dueAt;
  final String assignmentStatus;
  final String? anonymizedFileId;
  final Map<String, dynamic>? myScores;
  final double? myOverallScore;
  final String? myCommentToAuthors;
  final String? myConfidentialComment;

  factory ReviewerSubmissionItem.fromMap(Map<String, dynamic> map) {
    return ReviewerSubmissionItem(
      assignmentId: map['assignment_id'] as String,
      submissionId: map['submission_id'] as String,
      eventId: map['event_id'] as String,
      eventTitle: map['event_title'] as String? ?? '',
      submissionNumber: map['submission_number'] as String,
      themeTitle: map['theme_title'] as String?,
      title: map['title'] as String,
      abstractText: map['abstract'] as String? ?? '',
      keywords: (map['keywords'] as List<dynamic>? ?? const []).cast<String>(),
      dueAt: map['due_at'] != null ? DateTime.tryParse(map['due_at'] as String) : null,
      assignmentStatus: map['assignment_status'] as String,
      anonymizedFileId: map['anonymized_file_id'] as String?,
      myScores: map['my_scores'] != null
          ? Map<String, dynamic>.from(map['my_scores'] as Map)
          : null,
      myOverallScore: (map['my_overall_score'] as num?)?.toDouble(),
      myCommentToAuthors: map['my_comment_to_authors'] as String?,
      myConfidentialComment: map['my_confidential_comment'] as String?,
    );
  }
}

class ChairEventItem {
  const ChairEventItem({
    required this.id,
    required this.titleFr,
    required this.slug,
    required this.status,
    required this.callStatus,
    required this.registrationStatus,
    required this.phase,
    this.callClosesAt,
    required this.startsAt,
    required this.isOrganizer,
    required this.isChair,
  });

  final String id;
  final String titleFr;
  final String slug;
  final String status;
  final String callStatus;
  final String registrationStatus;
  final String phase;
  final DateTime? callClosesAt;
  final DateTime startsAt;
  final bool isOrganizer;
  final bool isChair;

  factory ChairEventItem.fromMap(Map<String, dynamic> map) {
    return ChairEventItem(
      id: map['id'] as String,
      titleFr: map['title_fr'] as String,
      slug: map['slug'] as String,
      status: map['status'] as String,
      callStatus: map['call_status'] as String? ?? 'not_open',
      registrationStatus: map['registration_status'] as String? ?? 'not_open',
      phase: map['phase'] as String? ?? 'upcoming',
      callClosesAt: map['call_closes_at'] != null
          ? DateTime.tryParse(map['call_closes_at'] as String)
          : null,
      startsAt: DateTime.parse(map['starts_at'] as String),
      isOrganizer: map['is_organizer'] as bool? ?? false,
      isChair: map['is_chair'] as bool? ?? false,
    );
  }
}

class ChairSubmissionRow {
  const ChairSubmissionRow({
    required this.submissionId,
    required this.number,
    required this.title,
    this.themeTitle,
    required this.status,
    this.decision,
    this.decisionComment,
    this.reportReleasedAt,
    required this.hasVerifiedAnonFile,
    this.anonFileId,
    this.originalFileId,
    required this.assignedCount,
    required this.submittedReviewsCount,
    this.avgOverallScore,
    required this.hasUnknownAffiliation,
    required this.isCallerAuthor,
  });

  final String submissionId;
  final String number;
  final String title;
  final String? themeTitle;
  final String status;
  final String? decision;
  final String? decisionComment;
  final DateTime? reportReleasedAt;
  final bool hasVerifiedAnonFile;
  final String? anonFileId;
  final String? originalFileId;
  final int assignedCount;
  final int submittedReviewsCount;
  final double? avgOverallScore;
  final bool hasUnknownAffiliation;
  final bool isCallerAuthor;

  factory ChairSubmissionRow.fromMap(Map<String, dynamic> map) {
    return ChairSubmissionRow(
      submissionId: map['submission_id'] as String,
      number: map['number'] as String,
      title: map['title'] as String,
      themeTitle: map['theme_title'] as String?,
      status: map['status'] as String,
      decision: map['decision'] as String?,
      decisionComment: map['decision_comment'] as String?,
      reportReleasedAt: map['report_released_at'] != null
          ? DateTime.tryParse(map['report_released_at'] as String)
          : null,
      hasVerifiedAnonFile: map['has_verified_anon_file'] as bool? ?? false,
      anonFileId: map['anon_file_id'] as String?,
      originalFileId: map['original_file_id'] as String?,
      assignedCount: (map['assigned_count'] as num?)?.toInt() ?? 0,
      submittedReviewsCount: (map['submitted_reviews_count'] as num?)?.toInt() ?? 0,
      avgOverallScore: (map['avg_overall_score'] as num?)?.toDouble(),
      hasUnknownAffiliation: map['has_unknown_affiliation'] as bool? ?? false,
      isCallerAuthor: map['is_caller_author'] as bool? ?? false,
    );
  }
}

class ReviewerOption {
  const ReviewerOption({
    required this.memberId,
    required this.fullName,
    required this.affiliationText,
  });

  final String memberId;
  final String fullName;
  final String affiliationText;

  factory ReviewerOption.fromMap(Map<String, dynamic> map) {
    return ReviewerOption(
      memberId: map['member_id'] as String,
      fullName: map['full_name'] as String,
      affiliationText: map['affiliation_text'] as String? ?? '',
    );
  }
}
