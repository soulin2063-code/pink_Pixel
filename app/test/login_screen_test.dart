import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:r6_events/core/theme.dart';
import 'package:r6_events/features/auth/login_screen.dart';

void main() {
  testWidgets('Login form fits phone and desktop viewports', (tester) async {
    for (final size in [const Size(360, 800), const Size(1366, 768)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Se connecter'), findsOneWidget);
      expect(find.text('Adresse e-mail'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
