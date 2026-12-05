import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/models/event_models.dart';
import '../data/models/submission_models.dart';
import '../features/auth/login_screen.dart';
import '../features/call/call_settings_screen.dart';
import '../features/chair/chair_dashboard_screen.dart';
import '../features/checkin/checkin_screen.dart';
import '../features/committee/accept_invite_screen.dart';
import '../features/committee/committee_screen.dart';
import '../features/demo/demo_mailbox_screen.dart';
import '../features/demo/gallery_screen.dart';
import '../features/events/event_form_screen.dart';
import '../features/events/my_events_screen.dart';
import '../features/home/home_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/public_portal/public_portal_screen.dart';
import '../features/registration/event_control_screen.dart';
import '../features/registration/my_registration_screen.dart';
import '../features/verification/verification_screen.dart';
import '../features/review/reviewer_submissions_screen.dart';
import '../features/submissions/my_submissions_screen.dart';
import '../features/submissions/submit_paper_screen.dart';
import '../features/validation/event_file_screen.dart';
import '../features/validation/validation_inbox_screen.dart';
import 'auth_provider.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider);

  return GoRouter(
    initialLocation: '/public',
    redirect: (BuildContext context, GoRouterState state) {
      final session = authState.valueOrNull;
      final loc = state.matchedLocation;
      final isLoggingIn = loc == '/login';
      final isPublic =
          loc == '/public' || loc == '/verify' || loc == '/registration';
      if (isPublic) return null;
      if (session == null && !isLoggingIn) {
        if (loc == '/') return '/public';
        final nextUri = Uri.encodeComponent(state.uri.toString());
        return '/login?next=$nextUri';
      }
      if (session != null && isLoggingIn) {
        final next = state.uri.queryParameters['next'];
        if (next != null && next.startsWith('/') && !next.startsWith('//')) {
          return next;
        }
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/public',
        builder: (context, state) => const PublicPortalScreen(),
      ),
      GoRoute(
        path: '/verify',
        builder: (context, state) => const VerificationScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
      GoRoute(
        path: '/events',
        builder: (context, state) => const MyEventsScreen(),
      ),
      GoRoute(
        path: '/events/new',
        builder: (context, state) => const EventFormScreen(),
      ),
      GoRoute(
        path: '/events/:id',
        builder: (context, state) =>
            EventFileScreen(eventId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/events/:id/edit',
        builder: (context, state) =>
            EventFormScreen(existingEvent: state.extra as EventItem?),
      ),
      GoRoute(
        path: '/events/:id/committee',
        builder: (context, state) =>
            CommitteeScreen(eventId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/events/:id/call',
        builder: (context, state) =>
            CallSettingsScreen(eventId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/events/:id/control',
        builder: (context, state) =>
            EventControlScreen(eventId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/validations',
        builder: (context, state) => const ValidationInboxScreen(),
      ),
      GoRoute(
        path: '/validations/:id',
        builder: (context, state) => EventFileScreen(
          eventId: state.pathParameters['id']!,
          inboxItem: state.extra as ValidationInboxItem?,
        ),
      ),
      GoRoute(
        path: '/invite',
        builder: (context, state) => AcceptInviteScreen(
          initialToken: state.uri.queryParameters['token'],
        ),
      ),
      GoRoute(
        path: '/submissions',
        builder: (context, state) => const MySubmissionsScreen(),
      ),
      GoRoute(
        path: '/submissions/new',
        builder: (context, state) => const SubmitPaperScreen(),
      ),
      GoRoute(
        path: '/reviews',
        builder: (context, state) => const ReviewerSubmissionsScreen(),
      ),
      GoRoute(
        path: '/reviews/:assignmentId',
        builder: (context, state) => ReviewFormScreen(
          assignmentId: state.pathParameters['assignmentId']!,
          item: state.extra as ReviewerSubmissionItem?,
        ),
      ),
      GoRoute(
        path: '/chair',
        builder: (context, state) => const ChairDashboardScreen(),
      ),
      GoRoute(
        path: '/checkin',
        builder: (context, state) => const CheckinScreen(),
      ),
      GoRoute(
        path: '/registration',
        builder: (context, state) => MyRegistrationScreen(
          initialToken: state.uri.queryParameters['token'],
        ),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/demo-mailbox',
        builder: (context, state) => const DemoMailboxScreen(),
      ),
      GoRoute(
        path: '/dev/gallery',
        builder: (context, state) => const GalleryScreen(),
      ),
    ],
  );
});
