class RoleAssignment {
  const RoleAssignment({
    required this.personId,
    required this.fullName,
    required this.email,
    this.personInstitutionId,
    this.role,
    this.institutionId,
    this.institutionName,
    this.validFrom,
    this.validTo,
  });

  final String personId;
  final String fullName;
  final String email;
  final String? personInstitutionId;
  final String? role;
  final String? institutionId;
  final String? institutionName;
  final DateTime? validFrom;
  final DateTime? validTo;

  factory RoleAssignment.fromMap(Map<String, dynamic> map) {
    return RoleAssignment(
      personId: map['person_id'] as String,
      fullName: map['full_name'] as String,
      email: map['email'] as String,
      personInstitutionId: map['person_institution_id'] as String?,
      role: map['role'] as String?,
      institutionId: map['institution_id'] as String?,
      institutionName: map['institution_name'] as String?,
      validFrom: map['valid_from'] != null
          ? DateTime.tryParse(map['valid_from'] as String)
          : null,
      validTo: map['valid_to'] != null
          ? DateTime.tryParse(map['valid_to'] as String)
          : null,
    );
  }
}
