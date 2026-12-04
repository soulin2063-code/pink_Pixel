import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/login_screen.dart';
import '../features/home/home_screen.dart';
import 'auth_provider.dart';
import 'strings_fr.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider);

  return GoRouter(
    initialLocation: '/',
    redirect: (BuildContext context, GoRouterState state) {
      final session = authState.valueOrNull;
      final isLoggingIn = state.matchedLocation == '/login';
      if (session == null && !isLoggingIn) {
        return '/login';
      }
      if (session != null && isLoggingIn) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/events',
        builder: (context, state) => const ModulePlaceholderScreen(
          title: StringsFr.navEvents,
          route: '/events',
        ),
      ),
      GoRoute(
        path: '/validations',
        builder: (context, state) => const ModulePlaceholderScreen(
          title: StringsFr.navValidations,
          route: '/validations',
        ),
      ),
      GoRoute(
        path: '/submissions',
        builder: (context, state) => const ModulePlaceholderScreen(
          title: StringsFr.navSubmissions,
          route: '/submissions',
        ),
      ),
      GoRoute(
        path: '/reviews',
        builder: (context, state) => const ModulePlaceholderScreen(
          title: StringsFr.navReviews,
          route: '/reviews',
        ),
      ),
      GoRoute(
        path: '/chair',
        builder: (context, state) => const ModulePlaceholderScreen(
          title: StringsFr.navChair,
          route: '/chair',
        ),
      ),
      GoRoute(
        path: '/checkin',
        builder: (context, state) => const ModulePlaceholderScreen(
          title: StringsFr.navCheckin,
          route: '/checkin',
        ),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const ModulePlaceholderScreen(
          title: StringsFr.navNotifications,
          route: '/notifications',
        ),
      ),
      GoRoute(
        path: '/demo-mailbox',
        builder: (context, state) => const ModulePlaceholderScreen(
          title: StringsFr.navDemoMailbox,
          route: '/demo-mailbox',
        ),
      ),
    ],
  );
});
