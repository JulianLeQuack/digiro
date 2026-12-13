// Szenarien REQ-003 und REQ-019: Abmelden, Sperre, Anmeldung auf neuem Gerät
// (T19a).
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/seiten/anmelden_seite.dart';
import 'package:digiro/src/konto/seiten/start_seite.dart';
import 'package:digiro/src/konto/seiten/willkommen_seite.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'szenario_hilfen.dart';

void main() {
  late FakeKontoApi api;

  setUp(() => api = FakeKontoApi());

  testWidgets('REQ-003 K1: Abmelden löscht die Daten, die Willkommensseite '
      'erscheint', (tester) async {
    speicherMitKonto();
    final s = await startSitzung(api);
    await zeigeApp(tester, s, api);
    await tippe(tester, 'pin', testPin);
    await druecke(tester, 'entsperren');
    expect(find.byType(StartSeite), findsOneWidget);

    await druecke(tester, 'einstellungen');
    await druecke(tester, 'abmelden');
    expect(find.byType(WillkommenSeite), findsOneWidget);
    expect(await speicherInhalt(), isEmpty);
    expect(text('Anna-Lena'), findsNothing);
  });

  testWidgets('REQ-003 K12: 401 bei einer Aktion: Daten gelöscht, Anmeldung '
      'mit Hinweis', (tester) async {
    speicherMitKonto();
    api.kontoAntwort = const NichtGebunden();
    final s = await startSitzung(api);
    await zeigeApp(tester, s, api);
    await tippe(tester, 'pin', testPin);
    await druecke(tester, 'entsperren');
    expect(find.byType(WillkommenSeite), findsOneWidget);
    expect(inMeldung('Bitte neu anmelden'), findsOneWidget);
    expect(await speicherInhalt(), isEmpty);
  });

  testWidgets('REQ-019 K1, K2: Anmeldung auf neuem Gerät: E-Mail, Codes, '
      'neue PIN, Startseite', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final s = await startSitzung(api);
    await zeigeApp(tester, s, api);
    await druecke(tester, 'anmelden');
    expect(find.byType(AnmeldenSeite), findsOneWidget);
    await tippe(tester, 'email', 'anna@example.org');
    await druecke(tester, 'weiter');
    await gibCodesEin(tester);
    await legePinFest(tester, '246813');

    expect(find.byType(StartSeite), findsOneWidget);
    expect(api.anmeldungen, ['anna@example.org']);
    expect(api.abschluesse, [null]);
    expect((await speicherInhalt())[schluesselToken], 't-neu');
  });

  testWidgets('REQ-003 K2: "Gerät verloren?" von der Anmeldeseite sendet den '
      'Sperr-Link', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final s = await startSitzung(api);
    await zeigeApp(tester, s, api);
    await druecke(tester, 'anmelden');
    await druecke(tester, 'geraet-verloren');
    await tippe(tester, 'email', 'anna@example.org');
    await druecke(tester, 'senden');
    expect(api.aufrufe, contains('sperrLinkAnfordern:anna@example.org'));
    expect(find.byKey(const Key('bestaetigung')), findsOneWidget);
  });

  testWidgets('REQ-003 K14: Abmelden ohne Verbindung: Meldung, noch '
      'angemeldet', (tester) async {
    speicherMitKonto();
    api.abmeldenAntwort = const KeineVerbindung();
    final s = await startSitzung(api);
    await zeigeApp(tester, s, api);
    await tippe(tester, 'pin', testPin);
    await druecke(tester, 'entsperren');
    await druecke(tester, 'einstellungen');
    await druecke(tester, 'abmelden');
    expect(inMeldung('Keine Verbindung'), findsOneWidget);
    expect(find.byType(WillkommenSeite), findsNothing);
    expect((await speicherInhalt())[schluesselToken], 'tok-1');
  });
}
