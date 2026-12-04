import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth_provider.dart';
import '../models/submission_models.dart';

final submissionsRepositoryProvider = Provider<SubmissionsRepository>((ref) {
  return SubmissionsRepository(ref.watch(supabaseClientProvider));
});

class SubmissionsRepository {
  SubmissionsRepository(this._client);

  final SupabaseClient _client;

  Future<List<OpenCallEventItem>> fetchOpenCalls() async {
    final rows = await _client.rpc('rpc_open_calls');
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => OpenCallEventItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<void> openCall({
    required String eventId,
    DateTime? callOpensAt,
    DateTime? callClosesAt,
    List<String>? formats,
    List<String>? themes,
  }) async {
    await _client.rpc(
      'open_call',
      params: {
        'p_event_id': eventId,
        'p_call_opens_at': callOpensAt?.toUtc().toIso8601String(),
        'p_call_closes_at': callClosesAt?.toUtc().toIso8601String(),
        'p_submission_formats': formats,
        'p_themes': themes,
      },
    );
  }

  Future<Map<String, dynamic>> closeCall({
    required String eventId,
    bool confirmAllAnonymized = false,
  }) async {
    final rows = await _client.rpc(
      'close_call',
      params: {
        'p_event_id': eventId,
        'p_confirm_all_anonymized': confirmAllAnonymized,
      },
    );
    final list = rows as List<dynamic>? ?? const <dynamic>[];
    if (list.isEmpty) return const {};
    return Map<String, dynamic>.from(list.first as Map);
  }

  Future<String> uploadSubmissionPdf({
    required String randomUuidName,
    required Uint8List bytes,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw StateError('Non authentifié');
    }
    final path = '$uid/$randomUuidName.pdf';
    await _client.storage.from('submissions').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'application/pdf', upsert: false),
        );
    return path;
  }

  Future<String> submitPaper({
    required String eventId,
    String? themeId,
    required String title,
    required String abstractText,
    required List<String> keywords,
    required List<Map<String, dynamic>> authors,
    required String originalObjectPath,
    String? anonymizedObjectPath,
  }) async {
    final rows = await _client.rpc(
      'submit_paper',
      params: {
        'p_event_id': eventId,
        'p_theme_id': themeId,
        'p_title': title,
        'p_abstract': abstractText,
        'p_keywords': keywords,
        'p_authors': authors,
        'p_original_object_path': originalObjectPath,
        'p_anonymized_object_path': anonymizedObjectPath,
      },
    );
    final list = rows as List<dynamic>? ?? const <dynamic>[];
    final first = Map<String, dynamic>.from(list.first as Map);
    return first['submission_number'] as String;
  }

  Future<List<MySubmissionItem>> fetchMySubmissions() async {
    final rows = await _client.rpc('rpc_my_submissions');
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => MySubmissionItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<List<ReviewCriterionItem>> fetchReviewCriteria(String eventId) async {
    final rows = await _client
        .from('review_criteria')
        .select('id, event_id, label, weight, sort_order')
        .eq('event_id', eventId)
        .order('sort_order');
    return (rows as List<dynamic>)
        .map((r) => ReviewCriterionItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<List<ReviewerSubmissionItem>> fetchReviewerSubmissions() async {
    final rows = await _client.rpc('rpc_reviewer_submissions');
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => ReviewerSubmissionItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<String> getSignedFileUrl(String fileId) async {
    final res = await _client.functions.invoke(
      'signed-file-url',
      body: {'file_id': fileId},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    final url = data['signedUrl'] as String?;
    if (url == null || url.isEmpty) {
      throw StateError('Impossible de générer le lien PDF');
    }
    return url;
  }

  Future<double> submitReview({
    required String assignmentId,
    required Map<String, double> scores,
    required String commentToAuthors,
    String confidentialComment = '',
  }) async {
    final res = await _client.rpc(
      'rpc_submit_review',
      params: {
        'p_assignment_id': assignmentId,
        'p_scores': scores,
        'p_comment_to_authors': commentToAuthors,
        'p_confidential_comment': confidentialComment,
      },
    );
    return (res as num).toDouble();
  }

  Future<List<ChairEventItem>> fetchMyChairEvents() async {
    final rows = await _client.rpc('rpc_my_chair_events');
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => ChairEventItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<List<ChairSubmissionRow>> fetchChairDashboard(String eventId) async {
    final rows = await _client.rpc('rpc_chair_dashboard', params: {'p_event_id': eventId});
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => ChairSubmissionRow.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<List<ReviewerOption>> fetchEventReviewers(String eventId) async {
    final rows =
        await _client.rpc('rpc_event_reviewers_for_chair', params: {'p_event_id': eventId});
    return (rows as List<dynamic>? ?? const <dynamic>[])
        .map((r) => ReviewerOption.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList(growable: false);
  }

  Future<void> confirmAnonymized(String submissionId) async {
    await _client.rpc('confirm_anonymized', params: {'p_submission_id': submissionId});
  }

  Future<int> confirmAllAnonymized(String eventId) async {
    final res = await _client.rpc('confirm_all_anonymized', params: {'p_event_id': eventId});
    return (res as num).toInt();
  }

  Future<void> manualAssign({
    required String submissionId,
    required String memberId,
  }) async {
    await _client.rpc(
      'rpc_manual_assign',
      params: {'p_submission_id': submissionId, 'p_member_id': memberId},
    );
  }

  Future<int> sendReminders(String eventId) async {
    final res = await _client.rpc('send_reminders', params: {'p_event_id': eventId});
    return (res as num).toInt();
  }

  Future<void> decideSubmission({
    required String submissionId,
    required String decision,
    String comment = '',
  }) async {
    await _client.rpc(
      'decide_submission',
      params: {
        'p_submission_id': submissionId,
        'p_decision': decision,
        'p_comment': comment,
      },
    );
  }

  Future<void> releaseReport(String submissionId) async {
    await _client.rpc('release_report', params: {'p_submission_id': submissionId});
  }

  Future<Map<String, dynamic>> fetchAuthorReviews(String submissionId) async {
    final res = await _client.rpc('rpc_author_reviews', params: {'p_submission_id': submissionId});
    return Map<String, dynamic>.from(res as Map);
  }
}
