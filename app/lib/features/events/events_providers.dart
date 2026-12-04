import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/event_models.dart';
import '../../data/repositories/events_repository.dart';

final eventTypesProvider = FutureProvider<List<EventTypeItem>>((ref) async {
  return ref.watch(eventsRepositoryProvider).fetchEventTypes();
});

final institutionsProvider = FutureProvider<List<InstitutionItem>>((ref) async {
  return ref.watch(eventsRepositoryProvider).fetchInstitutions();
});

final myEventsProvider = FutureProvider<List<EventItem>>((ref) async {
  return ref.watch(eventsRepositoryProvider).fetchMyEvents();
});

final validationInboxProvider = FutureProvider<List<ValidationInboxItem>>((ref) async {
  return ref.watch(eventsRepositoryProvider).fetchValidationInbox();
});

final eventTimelineProvider =
    FutureProvider.family<List<EventTimelineItem>, String>((ref, eventId) async {
  return ref.watch(eventsRepositoryProvider).fetchEventTimeline(eventId);
});

final committeeMembersProvider =
    FutureProvider.family<List<CommitteeMemberItem>, String>((ref, eventId) async {
  return ref.watch(eventsRepositoryProvider).fetchCommitteeMembers(eventId);
});

final myNotificationsProvider = FutureProvider<List<AppNotificationItem>>((ref) async {
  return ref.watch(eventsRepositoryProvider).fetchMyNotifications();
});

final demoMailboxProvider = FutureProvider<List<DemoMailboxItem>>((ref) async {
  return ref.watch(eventsRepositoryProvider).fetchDemoMailbox();
});

final eventDetailsProvider =
    FutureProvider.family<EventDetailItem?, String>((ref, eventId) async {
  return ref.watch(eventsRepositoryProvider).fetchEventDetails(eventId);
});
