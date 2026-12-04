import 'package:flutter_test/flutter_test.dart';
import 'package:r6_events/main.dart';

void main() {
  testWidgets('R6 placeholder app renders title', (WidgetTester tester) async {
    await tester.pumpWidget(const R6PlaceholderApp());
    expect(find.text('R6 Manifestations Scientifiques'), findsOneWidget);
  });
}
