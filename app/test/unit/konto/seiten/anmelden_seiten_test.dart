import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/seiten/anmelden_seite.dart';
import 'package:digiro/src/konto/seiten/codes_seite.dart';
import 'package:digiro/src/konto/seiten/geraet_verloren_seite.dart';
import 'package:digiro/src/konto/seiten/willkommen_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../hilfen.dart';
import 'seiten_hilfen.dart';

void main() {
  late FakeKontoApi api;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    api = FakeKontoApi();
  });

  group('Willkommen', () {
    testWidgets('REQ-001 K1: bietet Registrieren und Anmelden an', (
      tester,
    ) async {
      final s = await startSitzung(api);
      await zeige(tester, WillkommenSeite(api: api, sitzung: s));
      expect(find.byKey(const Key('registrieren')), findsOneWidget);
      expect(find.byKey(const Key('anmelden')), findsOneWidget);
      expect(find.byKey(const Key('meldung')), findsNothing);
    });

    testWidgets('REQ-003 K12: nach gelöschten Daten: Hinweis "Bitte neu '
        'anmelden"', (tester) async {
      speicherMitKonto();
      api.kontoAntwort = const NichtGebunden();
      final s = await startSitzung(api);
      await s.pinPruefen(testPin);
      expect(s.hinweis, SitzungsHinweis.bitteNeuAnmelden);
      await zeige(tester, WillkommenSeite(api: api, sitzung: s));
      expect(inMeldung('Bitte neu anmelden'), findsOneWidget);
    });

    testWidgets('REQ-003 K12: defekter geschützter Speicher: Willkommensseite '
        'mit Hinweis "Bitte neu anmelden"', (tester) async {
      final speicher = DefekterSpeicher();
      final s = Sitzung(
        api: api,
        speicher: speicher,
        biometrie: FakeBiometrie(),
        jetzt: () => testJetzt,
      );
      await s.starten();
      addTearDown(s.dispose);
      expect(s.zustand, isA<OhneKonto>());
      expect(s.hinweis, SitzungsHinweis.bitteNeuAnmelden);
      await zeige(tester, WillkommenSeite(api: api, sitzung: s));
      expect(inMeldung('Bitte neu anmelden'), findsOneWidget);
    });
  });

  group('Anmelden', () {
    Future<void> oeffne(WidgetTester tester) async {
      final s = await startSitzung(api);
      await zeige(tester, AnmeldenSeite(api: api, sitzung: s));
    }

    testWidgets('REQ-019 K1: E-Mail eingeben: Codes werden abgefragt', (
      tester,
    ) async {
      await oeffne(tester);
      await tippe(tester, 'email', 'anna@example.org');
      await druecke(tester, 'weiter');
      expect(api.anmeldungen, ['anna@example.org']);
      expect(find.byType(CodesSeite), findsOneWidget);
    });

    testWidgets('REQ-019 K6: die Seite verhält sich unabhängig vom Ergebnis '
        'gleich (Antwort der API ist dieselbe)', (tester) async {
      await oeffne(tester);
      await tippe(tester, 'email', 'unbekannt@example.org');
      await druecke(tester, 'weiter');
      expect(find.byType(CodesSeite), findsOneWidget);
      expect(find.byKey(const Key('meldung')), findsNothing);
    });

    testWidgets('REQ-019 K1: ungültige E-Mail: Feldfehler, kein API-Aufruf', (
      tester,
    ) async {
      await oeffne(tester);
      await tippe(tester, 'email', 'kein-email');
      await druecke(tester, 'weiter');
      expect(fehlerVon('email'), findsOneWidget);
      expect(api.anmeldungen, isEmpty);
    });

    testWidgets('REQ-019 K10: keine Verbindung: Meldung, Eingabe bleibt, '
        'erneut versuchen', (tester) async {
      api.anmeldenAntwort = const KeineVerbindung();
      await oeffne(tester);
      await tippe(tester, 'email', 'anna@example.org');
      await druecke(tester, 'weiter');
      expect(inMeldung('Keine Verbindung'), findsOneWidget);
      expect(find.text('anna@example.org'), findsOneWidget);
      expect(find.byType(CodesSeite), findsNothing);
      api.anmeldenAntwort = const Erfolg('vorgang-2');
      await druecke(tester, 'erneut');
      expect(find.byType(CodesSeite), findsOneWidget);
    });

    testWidgets('REQ-019 K10: Code nicht versendbar: Meldung, erneut '
        'versuchen', (tester) async {
      api.anmeldenAntwort = const ApiFehler(
        'versand_fehlgeschlagen',
        details: {'kanal': 'sms', 'vorgangId': 'v-3'},
      );
      await oeffne(tester);
      await tippe(tester, 'email', 'anna@example.org');
      await druecke(tester, 'weiter');
      expect(find.byKey(const Key('meldung')), findsOneWidget);
      expect(find.byKey(const Key('erneut')), findsOneWidget);
    });

    testWidgets('REQ-019 K8: zu früh angefordert: Wartezeit wird genannt', (
      tester,
    ) async {
      api.anmeldenAntwort = ApiFehler(
        'warten',
        details: {
          'kanal': 'email',
          'grund': 'frist',
          'wartenBis': testJetzt
              .add(const Duration(seconds: 21))
              .toIso8601String(),
        },
      );
      await oeffne(tester);
      await tippe(tester, 'email', 'anna@example.org');
      await druecke(tester, 'weiter');
      expect(inMeldung('21'), findsOneWidget);
    });

    testWidgets('REQ-003 K2: "Gerät verloren?" führt zur Sperr-Link-Seite', (
      tester,
    ) async {
      await oeffne(tester);
      expect(find.textContaining('Gerät verloren?'), findsOneWidget);
      await druecke(tester, 'geraet-verloren');
      expect(find.byType(GeraetVerlorenSeite), findsOneWidget);
    });
  });

  group('Gerät verloren', () {
    Future<void> oeffne(WidgetTester tester) =>
        zeige(tester, GeraetVerlorenSeite(api: api));

    testWidgets('REQ-003 K2: sendet die Anforderung und bestätigt', (
      tester,
    ) async {
      await oeffne(tester);
      await tippe(tester, 'email', 'anna@example.org');
      await druecke(tester, 'senden');
      expect(api.aufrufe, contains('sperrLinkAnfordern:anna@example.org'));
      expect(find.byKey(const Key('bestaetigung')), findsOneWidget);
    });

    testWidgets('REQ-003 K8, K15: gleiche Bestätigung unabhängig davon, ob '
        'ein Konto existiert (die Seite unterscheidet nicht)', (tester) async {
      await oeffne(tester);
      await tippe(tester, 'email', 'niemand@example.org');
      await druecke(tester, 'senden');
      final text = tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('bestaetigung')),
              matching: find.byType(Text),
            ),
          )
          .data;
      expect(text, isNotEmpty);
    });

    testWidgets('REQ-003 K14: keine Verbindung: Meldung, nicht als erledigt '
        'angezeigt, erneut versuchen', (tester) async {
      api.sperrLinkAntwort = const KeineVerbindung();
      await oeffne(tester);
      await tippe(tester, 'email', 'anna@example.org');
      await druecke(tester, 'senden');
      expect(inMeldung('Keine Verbindung'), findsOneWidget);
      expect(find.byKey(const Key('bestaetigung')), findsNothing);
      api.sperrLinkAntwort = const Erfolg<void>(null);
      await druecke(tester, 'erneut');
      expect(find.byKey(const Key('bestaetigung')), findsOneWidget);
    });

    testWidgets('REQ-003 K11: zu viele Anforderungen: Wartezeit statt '
        'Bestätigung', (tester) async {
      api.sperrLinkAntwort = ApiFehler(
        'warten',
        details: {
          'kanal': 'email',
          'grund': 'limit',
          'wartenBis': DateTime(2026, 12, 11, 11, 7).toUtc().toIso8601String(),
        },
      );
      await oeffne(tester);
      await tippe(tester, 'email', 'anna@example.org');
      await druecke(tester, 'senden');
      expect(inMeldung('11:07'), findsOneWidget);
      expect(find.byKey(const Key('bestaetigung')), findsNothing);
    });

    testWidgets('REQ-003 K2: ungültige E-Mail: Feldfehler, kein Aufruf', (
      tester,
    ) async {
      await oeffne(tester);
      await tippe(tester, 'email', 'kaputt');
      await druecke(tester, 'senden');
      expect(fehlerVon('email'), findsOneWidget);
      expect(api.aufrufe.where((a) => a.startsWith('sperrLink')), isEmpty);
    });
  });
}
