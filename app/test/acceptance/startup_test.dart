// Akzeptanztests: Nutzerszenarien aus specs/features als Widget-Tests.
// Jeder Test nennt die REQ-ID, die er abdeckt.
import 'package:digiro/src/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Startbildschirm ist ohne Fehler erreichbar', (tester) async {
    await tester.pumpWidget(const DigiroApp());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(DigiroApp.title), findsOneWidget);
  });
}
