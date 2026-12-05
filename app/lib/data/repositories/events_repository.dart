import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth_provider.dart';
import '../models/event_models.dart';

final eventsRepositoryProvider = Provider<EventsRepository>((ref) {
  return EventsRepository(ref.watch(supabaseClientProvider));
});

class EventsRepository {
  EventsRepository(this._client);

  final SupabaseClient _client;

  Future<List<EventTypeItem>> fetchEventTypes() async {
    dynamic rows;
    try {
      rows = await _client
          .from('event_types')
          .select(
            'id, code, name_fr, name_en, has_call_for_papers, '
            'requires_peer_review, default_reviewers_count, '
            'has_paid_registration, scope_fr, circuit_fr, min_delay_days',
          )
          .order('name_fr');
    } on PostgrestException {
      // Fallback when column-level SELECT on 0016 columns hasn't been granted yet.
      rows = await _client
          .from('event_types')
          .select(
            'id, code, name_fr, name_en, has_call_for_papers, '
            'requires_peer_review, default_reviewers_count, '
            'has_paid_registration',
          )
          .order('name_fr');
    }
    return (rows as List<dynamic>)
        .map((r) => EventTypeItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<List<InstitutionItem>> fetchInstitutions() async {
    final rows = await _client
        .from('institutions')
        .select('id, code, name, parent_id, kind')
        .order('name');
    return (rows as List<dynamic>)
        .map((r) => InstitutionItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<List<EventItem>> fetchMyEvents() async {
    final rows = await _client.rpc('rpc_my_events');
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => EventItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<String> upsertEventDraft({
    String? eventId,
    required String eventTypeId,
    required String institutionId,
    required String titleFr,
    String? titleEn,
    required String objectives,
    required String venue,
    required DateTime startsAt,
    required DateTime endsAt,
    required int plannedBudget,
    int reviewersPerPaper = 2,
    List<String>? themes,
  }) async {
    final res = await _client.rpc(
      'upsert_event_draft',
      params: {
        'p_event_id': eventId,
        'p_event_type_id': eventTypeId,
        'p_institution_id': institutionId,
        'p_title_fr': titleFr,
        'p_title_en': titleEn,
        'p_objectives': objectives,
        'p_venue': venue,
        'p_starts_at': startsAt.toUtc().toIso8601String(),
        'p_ends_at': endsAt.toUtc().toIso8601String(),
        'p_planned_budget': plannedBudget,
        'p_reviewers_per_paper': reviewersPerPaper,
        'p_themes': themes,
      },
    );
    return res as String;
  }

  Future<Map<String, dynamic>> submitEvent(String eventId) async {
    final rows = await _client.rpc('submit_event', params: {'p_event_id': eventId});
    final list = rows as List<dynamic>? ?? const <dynamic>[];
    return Map<String, dynamic>.from(list.first as Map);
  }

  Future<List<ValidationInboxItem>> fetchValidationInbox() async {
    final rows = await _client.rpc('rpc_validation_inbox');
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => ValidationInboxItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<List<EventTimelineItem>> fetchEventTimeline(String eventId) async {
    final rows = await _client.rpc('rpc_event_timeline', params: {'p_event_id': eventId});
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => EventTimelineItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<String> validateEvent({
    required String eventId,
    required String decision,
    String? opinion,
    String? reason,
    int? allocatedAmount,
    String? allocatedResources,
    String? budgetCode,
  }) async {
    final res = await _client.rpc(
      'validate_event',
      params: {
        'p_event_id': eventId,
        'p_decision': decision,
        'p_opinion': opinion,
        'p_reason': reason,
        'p_allocated_amount': allocatedAmount,
        'p_allocated_resources': allocatedResources,
        'p_budget_code': budgetCode,
      },
    );
    return res as String;
  }

  Future<List<CommitteeMemberItem>> fetchCommitteeMembers(String eventId) async {
    final rows = await _client.rpc('rpc_committee_members', params: {'p_event_id': eventId});
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => CommitteeMemberItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<void> addCommitteeMember({
    required String eventId,
    required String fullName,
    required String email,
    required String role,
    required bool isExternal,
    String? institutionId,
    String affiliationText = '',
  }) async {
    await _client.rpc(
      'add_committee_member',
      params: {
        'p_event_id': eventId,
        'p_full_name': fullName,
        'p_email': email,
        'p_role': role,
        'p_is_external': isExternal,
        'p_institution_id': institutionId,
        'p_affiliation_text': affiliationText,
      },
    );
  }

  Future<Map<String, dynamic>> acceptInvitation(String token) async {
    final rows = await _client.rpc('accept_invitation', params: {'p_token': token});
    final list = rows as List<dynamic>? ?? const <dynamic>[];
    return Map<String, dynamic>.from(list.first as Map);
  }

  Future<List<AppNotificationItem>> fetchMyNotifications() async {
    final rows = await _client.rpc('rpc_my_notifications');
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => AppNotificationItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<void> markNotificationRead(String notificationId) async {
    await _client.rpc('mark_notification_read', params: {'p_notification_id': notificationId});
  }

  Future<List<DemoMailboxItem>> fetchDemoMailbox() async {
    final rows = await _client.rpc('rpc_demo_mailbox');
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => DemoMailboxItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<EventDetailItem?> fetchEventDetails(String eventId) async {
    final rows = await _client.rpc('rpc_event_details', params: {'p_event_id': eventId});
    final list = rows as List<dynamic>? ?? const <dynamic>[];
    if (list.isEmpty) return null;
    return EventDetailItem.fromMap(Map<String, dynamic>.from(list.first as Map));
  }
}
