// Szenarien REQ-002: Entsperren, Selbstsperre, ohne Netz (T17a, T18a, mit
// Seiten).
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/seiten/entsperren_seite.dart';
import 'package:digiro/src/konto/seiten/start_seite.dart';
import 'package:digiro/src/konto/seiten/willkommen_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'szenario_hilfen.dart';

void main() {
  late FakeKontoApi api;
  var jetzt = DateTime.utc(2026, 12, 11, 10);

  setUp(() {
    api = FakeKontoApi();
    jetzt = DateTime.utc(2026, 12, 11, 10);
    speicherMitKonto();
  });

  Future<Sitzung> starte(WidgetTester tester) async {
    final s = await startSitzung(api, jetzt: () => jetzt);
    await zeigeApp(tester, s, api);
    return s;
  }

  Future<void> entsperre(WidgetTester tester) async {
    await tippe(tester, 'pin', testPin);
    await druecke(tester, 'entsperren');
  }

  testWidgets('REQ-002 K1, K4: Start zeigt die Entsperrseite ohne Kontodaten, '
      'die PIN führt zur Startseite', (tester) async {
    await starte(tester);
    expect(find.byType(EntsperrenSeite), findsOneWidget);
    expect(text('Anna-Lena'), findsNothing);
    expect(text('anna@example.org'), findsNothing);
    await entsperre(tester);
    expect(find.byType(StartSeite), findsOneWidget);
    expect(text('anna@example.org'), findsWidgets);
  });

  testWidgets('REQ-002 K10: fünf falsche PINs: Selbstsperre, Anmeldeseite', (
    tester,
  ) async {
    await starte(tester);
    for (var i = 0; i < 5; i++) {
      await tippe(tester, 'pin', '999998');
      await druecke(tester, 'entsperren');
    }
    expect(find.byType(WillkommenSeite), findsOneWidget);
    expect(find.byKey(const Key('anmelden')), findsOneWidget);
    expect(await speicherInhalt(), isEmpty);
  });

  testWidgets('REQ-002 K2, K3: 5 Minuten 0 s im Hintergrund: weiter, 5 '
      'Minuten 1 s: Entsperren', (tester) async {
    await starte(tester);
    await entsperre(tester);

    inHintergrund(tester.binding);
    jetzt = jetzt.add(const Duration(minutes: 5));
    zurueck(tester.binding);
    await tester.pumpAndSettle();
    expect(find.byType(StartSeite), findsOneWidget);

    inHintergrund(tester.binding);
    jetzt = jetzt.add(const Duration(minutes: 5, seconds: 1));
    zurueck(tester.binding);
    await tester.pumpAndSettle();
    expect(find.byType(EntsperrenSeite), findsOneWidget);
    expect(text('Anna-Lena'), findsNothing);
  });

  testWidgets('REQ-002 K12: ohne Netz entsperrt die App: zuletzt geladene '
      'Kontodaten mit Hinweis', (tester) async {
    api.kontoAntwort = const KeineVerbindung();
    await starte(tester);
    await entsperre(tester);
    expect(find.byType(StartSeite), findsOneWidget);
    expect(text('Anna-Lena'), findsWidgets);
    expect(text('Keine Verbindung'), findsOneWidget);
  });

  testWidgets('REQ-002 K10, K12: Selbstsperre ohne Netz: nur Willkommen und '
      'Anmeldung, Token bleibt, wird beim nächsten Start nachgeholt', (
    tester,
  ) async {
    api.selbstSperrenAntworten = [
      const KeineVerbindung<void>(),
      const Erfolg<void>(null),
    ];
    await starte(tester);
    for (var i = 0; i < 5; i++) {
      await tippe(tester, 'pin', '999998');
      await druecke(tester, 'entsperren');
    }
    expect(find.byType(WillkommenSeite), findsOneWidget);
    expect((await speicherInhalt())[schluesselToken], 'tok-1');
    expect((await speicherInhalt())[schluesselSelbstsperre], 'true');

    // nächster Start der App
    final neu = await startSitzung(api, jetzt: () => jetzt);
    await zeigeApp(tester, neu, api);
    expect(find.byType(WillkommenSeite), findsOneWidget);
    expect(await speicherInhalt(), isEmpty);
    expect(api.selbstSperrenAufrufe, 2);
  });
}
