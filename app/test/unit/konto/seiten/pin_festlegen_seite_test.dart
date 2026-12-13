import 'package:digiro/src/konto/eingaben.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/pin_hash.dart';
import 'package:digiro/src/konto/seiten/pin_festlegen_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../hilfen.dart';
import 'seiten_hilfen.dart';

const _bindung = Bindung(geraeteToken: 't-neu', konto: testKonto);

void main() {
  late FakeKontoApi api;
  late Sitzung sitzung;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    api = FakeKontoApi();
  });

  Future<void> oeffne(WidgetTester tester) async {
    sitzung = await startSitzung(api);
    await zeige(tester, PinFestlegenSeite(sitzung: sitzung, bindung: _bindung));
  }

  testWidgets('REQ-001 K6, K7: PIN zweimal gleich: Konto wird gebunden, '
      'Gerät entsperrt', (tester) async {
    await oeffne(tester);
    await legePinFest(tester, '135790');
    expect(sitzung.zustand, isA<Entsperrt>());
    final roh = await speicherInhalt();
    expect(roh[schluesselToken], 't-neu');
    expect(PinHash.pruefen('135790', roh[schluesselPin]!), isTrue);
    expect(roh[schluesselPin], isNot(contains('135790')));
  });

  testWidgets('REQ-001 K19: weniger oder mehr als 6 Ziffern: Regel genannt', (
    tester,
  ) async {
    await oeffne(tester);
    await tippe(tester, 'pin', '12345');
    await druecke(tester, 'weiter');
    expect(inMeldung(Eingaben.pinLaenge), findsOneWidget);
    expect(find.byKey(const Key('pin-wiederholung')), findsNothing);
  });

  testWidgets('REQ-001 K20: sechs gleiche Ziffern: Regel genannt', (
    tester,
  ) async {
    await oeffne(tester);
    await tippe(tester, 'pin', '111111');
    await druecke(tester, 'weiter');
    expect(inMeldung(Eingaben.pinGleich), findsOneWidget);
  });

  testWidgets('REQ-001 K21: lückenlose Folge: Regel genannt', (tester) async {
    await oeffne(tester);
    await tippe(tester, 'pin', '654321');
    await druecke(tester, 'weiter');
    expect(inMeldung(Eingaben.pinFolge), findsOneWidget);
  });

  testWidgets('REQ-001 K22: abweichende zweite Eingabe: beide verworfen, neu '
      'festlegen, nichts gebunden', (tester) async {
    await oeffne(tester);
    await legePinFest(tester, '135790', '135791');
    expect(find.byKey(const Key('meldung')), findsOneWidget);
    expect(sitzung.zustand, isA<OhneKonto>());
    expect(await speicherInhalt(), isEmpty);
    // wieder im ersten Schritt, Felder leer
    final feld = tester.widget<TextField>(find.byKey(const Key('pin')));
    expect(feld.controller?.text ?? '', isEmpty);
    await legePinFest(tester, '246813');
    expect(sitzung.zustand, isA<Entsperrt>());
  });

  testWidgets('REQ-001 K19: die PIN-Eingabe ist verdeckt', (tester) async {
    await oeffne(tester);
    final feld = tester.widget<TextField>(find.byKey(const Key('pin')));
    expect(feld.obscureText, isTrue);
  });
}
