import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth_provider.dart';
import '../../data/models/registration_models.dart';
import '../../data/repositories/registrations_repository.dart';

final registrationsRepositoryProvider = Provider<RegistrationsRepository>((ref) {
  return RegistrationsRepository(ref.watch(supabaseClientProvider));
});

final approvedEventsProvider = FutureProvider<List<ApprovedEventOption>>((ref) async {
  return ref.watch(registrationsRepositoryProvider).fetchApprovedEvents();
});

final eventCategoriesProvider =
    FutureProvider.family<List<RegistrationCategoryItem>, String>((ref, eventId) async {
  return ref.watch(registrationsRepositoryProvider).fetchCategories(eventId);
});

final eventAttendeesProvider = FutureProvider.family<List<AttendeeRow>, String>((ref, eventId) async {
  return ref.watch(registrationsRepositoryProvider).fetchEventAttendees(eventId);
});

final registrationByTokenProvider =
    FutureProvider.family<RegistrationDetails?, String>((ref, token) async {
  if (token.trim().isEmpty) return null;
  return ref.watch(registrationsRepositoryProvider).fetchRegistrationByToken(token);
});
