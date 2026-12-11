import 'package:digiro/src/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App startet und zeigt den Namen', (tester) async {
    await tester.pumpWidget(const DigiroApp());
    expect(find.text(DigiroApp.title), findsOneWidget);
  });
}
