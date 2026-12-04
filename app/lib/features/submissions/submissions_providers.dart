import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/submission_models.dart';
import '../../data/repositories/submissions_repository.dart';

final openCallsProvider = FutureProvider<List<OpenCallEventItem>>((ref) async {
  return ref.watch(submissionsRepositoryProvider).fetchOpenCalls();
});

final mySubmissionsProvider = FutureProvider<List<MySubmissionItem>>((ref) async {
  return ref.watch(submissionsRepositoryProvider).fetchMySubmissions();
});

final reviewerSubmissionsProvider =
    FutureProvider<List<ReviewerSubmissionItem>>((ref) async {
  return ref.watch(submissionsRepositoryProvider).fetchReviewerSubmissions();
});

final reviewCriteriaProvider =
    FutureProvider.family<List<ReviewCriterionItem>, String>((ref, eventId) async {
  return ref.watch(submissionsRepositoryProvider).fetchReviewCriteria(eventId);
});

final myChairEventsProvider = FutureProvider<List<ChairEventItem>>((ref) async {
  return ref.watch(submissionsRepositoryProvider).fetchMyChairEvents();
});

final chairDashboardProvider =
    FutureProvider.family<List<ChairSubmissionRow>, String>((ref, eventId) async {
  return ref.watch(submissionsRepositoryProvider).fetchChairDashboard(eventId);
});

final eventReviewersProvider =
    FutureProvider.family<List<ReviewerOption>, String>((ref, eventId) async {
  return ref.watch(submissionsRepositoryProvider).fetchEventReviewers(eventId);
});

final authorReviewsProvider =
    FutureProvider.family<Map<String, dynamic>, String>((ref, submissionId) async {
  return ref.watch(submissionsRepositoryProvider).fetchAuthorReviews(submissionId);
});
