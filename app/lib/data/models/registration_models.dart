class RegistrationCategoryItem {
  const RegistrationCategoryItem({
    required this.id,
    required this.eventId,
    required this.code,
    required this.nameFr,
    required this.nameEn,
    required this.price,
    required this.currency,
  });

  final String id;
  final String eventId;
  final String code;
  final String nameFr;
  final String nameEn;
  final int price;
  final String currency;

  factory RegistrationCategoryItem.fromMap(Map<String, dynamic> map) {
    return RegistrationCategoryItem(
      id: map['id'] as String,
      eventId: map['event_id'] as String,
      code: map['code'] as String,
      nameFr: map['name_fr'] as String,
      nameEn: map['name_en'] as String? ?? map['name_fr'] as String,
      price: (map['price'] as num).toInt(),
      currency: map['currency'] as String? ?? 'DZD',
    );
  }
}

class RegistrationDocumentItem {
  const RegistrationDocumentItem({
    required this.id,
    required this.type,
    required this.verificationCode,
    required this.metadata,
    required this.createdAt,
  });

  final String id;
  final String type; // receipt | badge | attestation
  final String verificationCode;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;

  factory RegistrationDocumentItem.fromMap(Map<String, dynamic> map) {
    return RegistrationDocumentItem(
      id: map['id'] as String,
      type: map['type'] as String,
      verificationCode: map['verification_code'] as String,
      metadata: Map<String, dynamic>.from(map['metadata'] as Map? ?? const {}),
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class RegistrationDetails {
  const RegistrationDetails({
    required this.registrationId,
    required this.status,
    required this.fullName,
    required this.categoryName,
    required this.amountDue,
    required this.currency,
    this.checkedInAt,
    required this.eventTitle,
    required this.eventVenue,
    required this.eventStartsAt,
    required this.eventEndsAt,
    required this.institutionName,
    required this.documents,
  });

  final String registrationId;
  final String status;
  final String fullName;
  final String categoryName;
  final int amountDue;
  final String currency;
  final DateTime? checkedInAt;
  final String eventTitle;
  final String eventVenue;
  final DateTime eventStartsAt;
  final DateTime eventEndsAt;
  final String institutionName;
  final List<RegistrationDocumentItem> documents;

  RegistrationDocumentItem? docOfType(String type) {
    for (final d in documents) {
      if (d.type == type) return d;
    }
    return null;
  }

  factory RegistrationDetails.fromMap(Map<String, dynamic> map) {
    final docsRaw = map['documents'] as List<dynamic>? ?? const [];
    return RegistrationDetails(
      registrationId: map['registration_id'] as String,
      status: map['status'] as String,
      fullName: map['full_name'] as String,
      categoryName: map['category_name'] as String,
      amountDue: (map['amount_due'] as num).toInt(),
      currency: map['currency'] as String? ?? 'DZD',
      checkedInAt: map['checked_in_at'] != null
          ? DateTime.tryParse(map['checked_in_at'] as String)
          : null,
      eventTitle: map['event_title'] as String,
      eventVenue: map['event_venue'] as String? ?? '',
      eventStartsAt: DateTime.parse(map['event_starts_at'] as String),
      eventEndsAt: DateTime.parse(map['event_ends_at'] as String),
      institutionName: map['institution_name'] as String? ?? '',
      documents: docsRaw
          .map((d) => RegistrationDocumentItem.fromMap(Map<String, dynamic>.from(d as Map)))
          .toList(growable: false),
    );
  }
}

class CheckInOutcome {
  const CheckInOutcome({
    required this.result,
    this.participantName,
    this.categoryName,
    this.eventTitle,
  });

  final String result; // ok | already_checked_in | not_paid | invalid | wrong_event
  final String? participantName;
  final String? categoryName;
  final String? eventTitle;

  factory CheckInOutcome.fromMap(Map<String, dynamic> map) {
    return CheckInOutcome(
      result: map['result'] as String,
      participantName: map['participant_name'] as String?,
      categoryName: map['category_name'] as String?,
      eventTitle: map['event_title'] as String?,
    );
  }
}

class AttendeeRow {
  const AttendeeRow({
    required this.registrationId,
    required this.fullName,
    required this.email,
    required this.categoryName,
    required this.status,
    this.checkedInAt,
    this.badgeCode,
    required this.hasAttestation,
  });

  final String registrationId;
  final String fullName;
  final String email;
  final String categoryName;
  final String status;
  final DateTime? checkedInAt;
  final String? badgeCode;
  final bool hasAttestation;

  factory AttendeeRow.fromMap(Map<String, dynamic> map) {
    return AttendeeRow(
      registrationId: map['registration_id'] as String,
      fullName: map['full_name'] as String,
      email: map['email'] as String? ?? '',
      categoryName: map['category_name'] as String,
      status: map['status'] as String,
      checkedInAt: map['checked_in_at'] != null
          ? DateTime.tryParse(map['checked_in_at'] as String)
          : null,
      badgeCode: map['badge_code'] as String?,
      hasAttestation: map['has_attestation'] as bool? ?? false,
    );
  }
}

class ApprovedEventOption {
  const ApprovedEventOption({
    required this.id,
    required this.titleFr,
    required this.slug,
    required this.phase,
    required this.registrationStatus,
  });

  final String id;
  final String titleFr;
  final String slug;
  final String phase;
  final String registrationStatus;

  factory ApprovedEventOption.fromMap(Map<String, dynamic> map) {
    return ApprovedEventOption(
      id: map['id'] as String,
      titleFr: map['title_fr'] as String,
      slug: map['slug'] as String,
      phase: map['phase'] as String? ?? 'upcoming',
      registrationStatus: map['registration_status'] as String? ?? 'not_open',
    );
  }
}
