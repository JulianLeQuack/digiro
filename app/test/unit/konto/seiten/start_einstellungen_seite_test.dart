import 'package:digiro/src/konto/biometrie.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/pin_hash.dart';
import 'package:digiro/src/konto/seiten/einstellungen_seite.dart';
import 'package:digiro/src/konto/seiten/start_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../hilfen.dart';
import 'seiten_hilfen.dart';

void main() {
  late FakeKontoApi api;
  late FakeBiometrie bio;

  setUp(() {
    api = FakeKontoApi();
    bio = FakeBiometrie();
    speicherMitKonto();
  });

  group('Startseite', () {
    testWidgets('REQ-002 K1: zeigt die Kontodaten nach dem Entsperren', (
      tester,
    ) async {
      final s = await entsperrteSitzung(api);
      await zeige(tester, StartSeite(sitzung: s));
      expect(find.textContaining('Anna-Lena'), findsWidgets);
      expect(find.textContaining('anna@example.org'), findsWidgets);
      expect(find.textContaining('+4915112345678'), findsWidgets);
      expect(find.textContaining('Keine Verbindung'), findsNothing);
    });

    testWidgets('REQ-002 K12: ohne Netz: zuletzt geladene Daten mit Hinweis '
        '"Keine Verbindung"', (tester) async {
      api.kontoAntwort = const KeineVerbindung();
      final s = await entsperrteSitzung(api);
      await zeige(tester, StartSeite(sitzung: s));
      expect(find.textContaining('Anna-Lena'), findsWidgets);
      expect(find.textContaining('Keine Verbindung'), findsOneWidget);
    });

    testWidgets('REQ-002 K14: Dienst antwortet mit Fehler: gespeicherte Daten '
        'mit Hinweis "Dienst gerade nicht erreichbar"', (tester) async {
      api.kontoAntwort = const ApiFehler('nicht_verfuegbar');
      final s = await entsperrteSitzung(api);
      await zeige(tester, StartSeite(sitzung: s));
      expect(find.textContaining('Anna-Lena'), findsWidgets);
      expect(
        find.textContaining('Dienst gerade nicht erreichbar'),
        findsOneWidget,
      );
      expect(find.textContaining('Keine Verbindung'), findsNothing);
    });

    testWidgets('REQ-002 K12: ohne Netz und ohne gespeicherte Daten: nur der '
        'Hinweis', (tester) async {
      speicherMitKonto(mitKontodaten: false);
      api.kontoAntwort = const KeineVerbindung();
      final s = await entsperrteSitzung(api);
      await zeige(tester, StartSeite(sitzung: s));
      expect(find.textContaining('Keine Verbindung'), findsOneWidget);
      expect(find.textContaining('Anna-Lena'), findsNothing);
    });
  });

  group('Einstellungen', () {
    Future<Sitzung> oeffne(WidgetTester tester) async {
      final s = await entsperrteSitzung(api, biometrie: bio);
      await zeige(tester, EinstellungenSeite(sitzung: s));
      return s;
    }

    testWidgets('REQ-002 K5: Biometrie einschalten verlangt zuerst die PIN', (
      tester,
    ) async {
      await oeffne(tester);
      await druecke(tester, 'biometrie');
      expect(find.byKey(const Key('pin')), findsOneWidget);
      expect(bio.aufrufe, isEmpty);
      await tippe(tester, 'pin', testPin);
      await druecke(tester, 'bestaetigen');
      expect(bio.aufrufe, ['einschalten']);
      expect((await speicherInhalt())[schluesselBiometrie], 'true');
    });

    testWidgets('REQ-002 K5: falsche PIN: Biometrie bleibt aus', (
      tester,
    ) async {
      await oeffne(tester);
      await druecke(tester, 'biometrie');
      await tippe(tester, 'pin', '999998');
      await druecke(tester, 'bestaetigen');
      expect(bio.aufrufe, isEmpty);
      expect(await speicherInhalt(), isNot(contains(schluesselBiometrie)));
      expect(find.byKey(const Key('meldung')), findsOneWidget);
    });

    testWidgets('REQ-002 K10, K15: fünf falsche PINs im Dialog sperren das '
        'Gerät', (tester) async {
      final s = await oeffne(tester);
      for (var i = 0; i < 5; i++) {
        await druecke(tester, 'biometrie');
        await tippe(tester, 'pin', '999998');
        await druecke(tester, 'bestaetigen');
        if (i < 4) {
          expect((await speicherInhalt())[schluesselFehlversuche], '${i + 1}');
        }
      }
      expect(api.selbstSperrenAufrufe, 1);
      expect(s.zustand, isA<OhneKonto>());
      expect(await speicherInhalt(), isEmpty);
      expect(bio.aufrufe, isEmpty);
    });

    testWidgets('REQ-002 K5: Biometrie abgebrochen: bleibt aus', (
      tester,
    ) async {
      bio.einschaltenErgebnis = BioErgebnis.abgebrochen;
      await oeffne(tester);
      await druecke(tester, 'biometrie');
      await tippe(tester, 'pin', testPin);
      await druecke(tester, 'bestaetigen');
      expect(await speicherInhalt(), isNot(contains(schluesselBiometrie)));
    });

    testWidgets('REQ-002 K6: Biometrie ausschalten', (tester) async {
      speicherMitKonto(zusaetzlich: {schluesselBiometrie: 'true'});
      await oeffne(tester);
      await druecke(tester, 'biometrie');
      expect(bio.aufrufe, contains('ausschalten'));
      expect(await speicherInhalt(), isNot(contains(schluesselBiometrie)));
    });

    testWidgets('REQ-003 K1: Abmelden löscht alle Daten und führt zur '
        'Anmeldung', (tester) async {
      final s = await oeffne(tester);
      await druecke(tester, 'abmelden');
      expect(api.aufrufe, contains('abmelden:tok-1'));
      expect(s.zustand, isA<OhneKonto>());
      expect(await speicherInhalt(), isEmpty);
    });

    testWidgets('REQ-003 K1: war das Gerät schon gesperrt (401), gilt Abmelden '
        'als erledigt', (tester) async {
      api.abmeldenAntwort = const NichtGebunden();
      final s = await oeffne(tester);
      await druecke(tester, 'abmelden');
      expect(s.zustand, isA<OhneKonto>());
      expect(await speicherInhalt(), isEmpty);
    });

    testWidgets('REQ-003 K14, REQ-002 K13: Abmelden ohne Verbindung: Meldung '
        'mit Grund, nicht erledigt, Daten bleiben', (tester) async {
      api.abmeldenAntwort = const KeineVerbindung();
      final s = await oeffne(tester);
      await druecke(tester, 'abmelden');
      expect(inMeldung('Keine Verbindung'), findsOneWidget);
      expect(s.zustand, isA<Entsperrt>());
      final roh = await speicherInhalt();
      expect(roh[schluesselToken], 'tok-1');
      expect(PinHash.pruefen(testPin, roh[schluesselPin]!), isTrue);
    });
  });
}
