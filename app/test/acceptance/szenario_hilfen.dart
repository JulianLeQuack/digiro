import 'package:digiro/src/app.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../unit/konto/hilfen.dart';

export '../unit/konto/hilfen.dart';
export '../unit/konto/seiten/seiten_hilfen.dart' hide zeige;

/// Startet die ganze App mit [sitzung] und [api] in einem schmalen Fenster.
Future<void> zeigeApp(
  WidgetTester tester,
  Sitzung sitzung,
  FakeKontoApi api,
) async {
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(DigiroApp(sitzung: sitzung, api: api));
  await tester.pumpAndSettle();
}

/// Ob ein Text irgendwo in der App steht.
Finder text(String t) => find.textContaining(t);
