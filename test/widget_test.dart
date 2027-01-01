import 'package:flutter_test/flutter_test.dart';
import 'package:utos/app/utos_app.dart';

void main() {
  testWidgets('UTOS app loads', (WidgetTester tester) async {
    await tester.pumpWidget(const UtosApp());

    await tester.pump();
    expect(find.byType(UtosApp), findsOneWidget);
  });
}
