import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/registration_models.dart';

class RegistrationsRepository {
  RegistrationsRepository(this._client);

  final SupabaseClient _client;

  Future<void> openRegistration(String eventId) async {
    await _client.rpc('open_registration', params: {'p_event_id': eventId});
  }

  Future<void> endEvent(String eventId) async {
    await _client.rpc('end_event', params: {'p_event_id': eventId});
  }

  Future<int> issueAttestations(String eventId) async {
    final res = await _client.rpc('issue_attestations', params: {'p_event_id': eventId});
    return (res as num?)?.toInt() ?? 0;
  }

  Future<List<RegistrationCategoryItem>> fetchCategories(String eventId) async {
    final res = await _client
        .from('registration_categories')
        .select('id, event_id, code, name_fr, name_en, price, currency')
        .eq('event_id', eventId)
        .order('sort_order');
    final rows = res as List<dynamic>;
    return rows
        .map((e) => RegistrationCategoryItem.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList(growable: false);
  }

  Future<RegistrationDetails?> fetchRegistrationByToken(String token) async {
    final res = await _client.rpc(
      'rpc_document_data',
      params: {'p_access_token': token.trim()},
    );
    if (res == null) return null;
    return RegistrationDetails.fromMap(Map<String, dynamic>.from(res as Map));
  }

  Future<String?> retryPaymentByToken(String token) async {
    final res = await _client.rpc(
      'retry_payment_by_token',
      params: {'p_access_token': token.trim()},
    );
    final rows = res as List<dynamic>? ?? const [];
    if (rows.isEmpty) return null;
    final map = Map<String, dynamic>.from(rows.first as Map);
    return map['attempt_id'] as String?;
  }

  Future<CheckInOutcome> checkIn(String code, {String? eventId}) async {
    final res = await _client.rpc(
      'check_in',
      params: {
        'p_code': code.trim(),
        'p_event_id': eventId,
      },
    );
    final rows = res as List<dynamic>? ?? const [];
    if (rows.isEmpty) {
      return const CheckInOutcome(result: 'invalid');
    }
    return CheckInOutcome.fromMap(Map<String, dynamic>.from(rows.first as Map));
  }

  Future<List<AttendeeRow>> fetchEventAttendees(String eventId) async {
    final res = await _client.rpc(
      'rpc_event_attendees',
      params: {'p_event_id': eventId},
    );
    final rows = res as List<dynamic>? ?? const [];
    return rows
        .map((e) => AttendeeRow.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList(growable: false);
  }

  Future<List<ApprovedEventOption>> fetchApprovedEvents() async {
    final res = await _client
        .from('events')
        .select('id, title_fr, slug, phase, registration_status')
        .eq('status', 'approved')
        .order('starts_at');
    final rows = res as List<dynamic>;
    return rows
        .map((e) => ApprovedEventOption.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList(growable: false);
  }
}
