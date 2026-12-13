import 'package:digiro/src/konto/biometrie.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'hilfen.dart';

/// Speicher, der wie ein defekter Schlüsselbund wirft (REQ-003 K12).
class KaputterSpeicher extends Geraetespeicher {
  int geloescht = 0;

  @override
  Future<String?> token() =>
      Future.error(PlatformException(code: 'kaputt', message: 'Keystore'));

  @override
  Future<void> loeschen() async => geloescht++;
}

Sitzung neueSitzung(
  FakeKontoApi api, {
  DateTime Function()? jetzt,
  FakeBiometrie? biometrie,
}) => Sitzung(
  api: api,
  speicher: Geraetespeicher(),
  biometrie: biometrie ?? FakeBiometrie(),
  jetzt: jetzt ?? () => DateTime.utc(2026, 12, 11, 10),
);

Future<void> falscheEingaben(Sitzung s, int n) async {
  for (var i = 0; i < n; i++) {
    await s.pinPruefen('999998');
  }
}

void main() {
  late FakeKontoApi api;

  setUp(() {
    api = FakeKontoApi();
    speicherMitKonto();
  });

  group('REQ-002 K1: Start', () {
    test(
      'REQ-002 K1: ohne gespeichertes Konto gibt es keinen Zustand mit Konto',
      () async {
        FlutterSecureStorage.setMockInitialValues({});
        final s = neueSitzung(api);
        await s.starten();
        expect(s.zustand, isA<OhneKonto>());
      },
    );

    test(
      'REQ-002 K1: mit Token und PIN ist die App gesperrt, kein API-Aufruf',
      () async {
        final s = neueSitzung(api);
        await s.starten();
        expect(s.zustand, isA<Gesperrt>());
        expect(api.aufrufe, isEmpty);
      },
    );

    test('REQ-003 K12: wirft der geschützte Speicher, werden Daten gelöscht, '
        'die Sitzung ist ohne Konto', () async {
      final speicher = KaputterSpeicher();
      final s = Sitzung(
        api: api,
        speicher: speicher,
        biometrie: FakeBiometrie(),
        jetzt: DateTime.now,
      );
      await s.starten();
      expect(s.zustand, isA<OhneKonto>());
      expect(speicher.geloescht, greaterThan(0));
    });
  });

  group('REQ-002 K9-K12: PIN', () {
    test(
      'REQ-002 K1: richtige PIN entsperrt und lädt die Kontodaten',
      () async {
        final s = neueSitzung(api);
        await s.starten();
        await s.pinPruefen(testPin);
        expect(s.zustand, isA<Entsperrt>());
        expect((s.zustand as Entsperrt).offline, isFalse);
        expect(api.aufrufe, contains('konto:tok-1'));
        expect((await speicherInhalt())[schluesselFehlversuche], '0');
      },
    );

    test(
      'REQ-002 K12: ohne Verbindung wird trotzdem entsperrt (offline)',
      () async {
        api.kontoAntwort = const KeineVerbindung();
        final s = neueSitzung(api);
        await s.starten();
        await s.pinPruefen(testPin);
        expect(s.zustand, isA<Entsperrt>());
        expect((s.zustand as Entsperrt).offline, isTrue);
        // die zuletzt geladenen Kontodaten bleiben erhalten
        expect(
          (await speicherInhalt())[schluesselKontodaten],
          contains('anna@example.org'),
        );
      },
    );

    test(
      'REQ-002 K9, K11: falsche PIN zählt persistent, Zustand bleibt gesperrt',
      () async {
        final s = neueSitzung(api);
        await s.starten();
        await s.pinPruefen('999998');
        expect(s.zustand, isA<Gesperrt>());
        expect((await speicherInhalt())[schluesselFehlversuche], '1');
        await s.pinPruefen('999998');
        expect((await speicherInhalt())[schluesselFehlversuche], '2');
        expect(api.aufrufe, isEmpty);
      },
    );

    test(
      'REQ-002 K11: eine richtige Eingabe setzt den Zähler zurück',
      () async {
        final s = neueSitzung(api);
        await s.starten();
        await falscheEingaben(s, 3);
        await s.pinPruefen(testPin);
        expect((await speicherInhalt())[schluesselFehlversuche], '0');
      },
    );

    test('REQ-002 K11: der Zähler überlebt einen Neustart der App', () async {
      final erste = neueSitzung(api);
      await erste.starten();
      await falscheEingaben(erste, 3);

      final zweite = neueSitzung(api);
      await zweite.starten();
      expect((await speicherInhalt())[schluesselFehlversuche], '3');
      await falscheEingaben(zweite, 1);
      expect(api.selbstSperrenAufrufe, 0);
      await falscheEingaben(zweite, 1);
      expect(
        api.selbstSperrenAufrufe,
        1,
        reason: 'fünfter Fehlversuch insgesamt',
      );
    });

    test(
      'REQ-003 K12: antwortet das Backend 401, werden alle Daten gelöscht',
      () async {
        api.kontoAntwort = const NichtGebunden();
        final s = neueSitzung(api);
        await s.starten();
        await s.pinPruefen(testPin);
        expect(s.zustand, isA<OhneKonto>());
        expect(await speicherInhalt(), isEmpty);
      },
    );

    test(
      'REQ-002 K9: ein PIN-Prüfwert mit falschem Format löscht die Daten',
      () async {
        speicherMitKonto(zusaetzlich: {schluesselPin: 'kaputt'});
        final s = neueSitzung(api);
        await s.starten();
        await s.pinPruefen(testPin);
        expect(s.zustand, isA<OhneKonto>());
        expect(await speicherInhalt(), isEmpty);
      },
    );
  });

  group('REQ-002 K10: Selbstsperre nach fünf falschen PINs', () {
    test(
      'REQ-002 K10: ruft die Sperre auf und löscht nach 204 alles',
      () async {
        final s = neueSitzung(api);
        await s.starten();
        await falscheEingaben(s, 5);
        expect(
          api.aufrufe.where((a) => a == 'selbstSperren:tok-1'),
          hasLength(1),
        );
        expect(s.zustand, isA<OhneKonto>());
        expect(await speicherInhalt(), isEmpty);
      },
    );

    test(
      'REQ-002 K10: nach 401 (schon gesperrt) wird ebenfalls alles gelöscht',
      () async {
        api.selbstSperrenAntworten = [const NichtGebunden<void>()];
        final s = neueSitzung(api);
        await s.starten();
        await falscheEingaben(s, 5);
        expect(s.zustand, isA<OhneKonto>());
        expect(await speicherInhalt(), isEmpty);
      },
    );

    test('REQ-002 K10: ohne Netz bleiben nur Token und Merker, der Zustand '
        'wartet auf die Bestätigung', () async {
      api.selbstSperrenAntworten = [const KeineVerbindung<void>()];
      final s = neueSitzung(api);
      await s.starten();
      await falscheEingaben(s, 5);
      expect(s.zustand, isA<SelbstsperreAusstehend>());
      expect(await speicherInhalt(), {
        schluesselToken: 'tok-1',
        schluesselSelbstsperre: 'true',
      });
    });

    test(
      'REQ-002 K10: beim nächsten Start wird die Sperre nachgeholt',
      () async {
        api.selbstSperrenAntworten = [
          const KeineVerbindung<void>(),
          const KeineVerbindung<void>(),
          const Erfolg<void>(null),
        ];
        final s1 = neueSitzung(api);
        await s1.starten();
        await falscheEingaben(s1, 5);

        final s2 = neueSitzung(api);
        await s2.starten();
        expect(
          s2.zustand,
          isA<SelbstsperreAusstehend>(),
          reason: 'weiter offline',
        );
        expect(await speicherInhalt(), containsPair(schluesselToken, 'tok-1'));

        final s3 = neueSitzung(api);
        await s3.starten();
        expect(s3.zustand, isA<OhneKonto>());
        expect(await speicherInhalt(), isEmpty);
        expect(api.selbstSperrenAufrufe, 3);
      },
    );

    test('REQ-002 K10: ein Serverfehler bestätigt die Sperre nicht', () async {
      api.selbstSperrenAntworten = [const ApiFehler<void>('nicht_verfuegbar')];
      final s = neueSitzung(api);
      await s.starten();
      await falscheEingaben(s, 5);
      expect(s.zustand, isA<SelbstsperreAusstehend>());
      expect(await speicherInhalt(), containsPair(schluesselToken, 'tok-1'));
    });
  });

  group('REQ-002 K2, K3: Hintergrund', () {
    for (final (dauer, gesperrt) in [
      (const Duration(minutes: 5), false),
      (const Duration(minutes: 5, seconds: 1), true),
      (const Duration(seconds: 1), false),
      (const Duration(hours: 3), true),
    ]) {
      testWidgets(
        'REQ-002 K${gesperrt ? 2 : 3}: nach $dauer im Hintergrund ist die App '
        '${gesperrt ? 'gesperrt' : 'weiter entsperrt'}',
        (tester) async {
          var jetzt = DateTime.utc(2026, 12, 11, 10);
          final s = neueSitzung(api, jetzt: () => jetzt);
          await s.starten();
          await s.pinPruefen(testPin);
          expect(s.zustand, isA<Entsperrt>());

          inHintergrund(tester.binding);
          jetzt = jetzt.add(dauer);
          zurueck(tester.binding);
          await tester.pump();

          expect(s.zustand, gesperrt ? isA<Gesperrt>() : isA<Entsperrt>());
        },
      );
    }

    testWidgets('REQ-002 K2: ist die App gesperrt, bleibt sie es', (
      tester,
    ) async {
      final s = neueSitzung(api);
      await s.starten();
      inHintergrund(tester.binding);
      zurueck(tester.binding);
      expect(s.zustand, isA<Gesperrt>());
    });
  });

  group('REQ-002 K14: Dienst nicht erreichbar beim Entsperren', () {
    test('REQ-002 K14: ein Serverfehler entsperrt mit den gespeicherten Daten '
        'und eigenem Hinweis, nicht "Keine Verbindung"', () async {
      api.kontoAntwort = const ApiFehler('nicht_verfuegbar');
      final s = neueSitzung(api);
      await s.starten();
      await s.pinPruefen(testPin);
      expect(s.zustand, isA<Entsperrt>());
      expect(s.kontodaten?.email, 'anna@example.org');
      expect(s.hinweis, isNotNull);
      expect(s.hinweis, isNot(SitzungsHinweis.keineVerbindung));
      expect(s.hinweis?.name, 'dienstNichtErreichbar');
      expect(
        (await speicherInhalt())[schluesselKontodaten],
        contains('anna@example.org'),
      );
    });

    test('REQ-002 K12: ohne Verbindung bleibt es beim Hinweis "keine '
        'Verbindung"', () async {
      api.kontoAntwort = const KeineVerbindung();
      final s = neueSitzung(api);
      await s.starten();
      await s.pinPruefen(testPin);
      expect(s.hinweis, SitzungsHinweis.keineVerbindung);
    });
  });

  group('REQ-002 K15: Biometrie einschalten zählt als PIN-Eingabe', () {
    Future<Sitzung> entsperrt(FakeBiometrie bio) async {
      final s = neueSitzung(api, biometrie: bio);
      await s.starten();
      await s.pinPruefen(testPin);
      expect(s.zustand, isA<Entsperrt>());
      return s;
    }

    test('REQ-002 K15: falsche PINs im Dialog werden persistent gezählt, eine '
        'richtige setzt zurück', () async {
      final bio = FakeBiometrie();
      final s = await entsperrt(bio);
      expect(await s.biometrieEinschalten('999998'), isNull);
      expect(await s.biometrieEinschalten('999998'), isNull);
      expect((await speicherInhalt())[schluesselFehlversuche], '2');
      expect(bio.aufrufe, isEmpty);
      expect(await s.biometrieEinschalten(testPin), BioErgebnis.erfolg);
      expect((await speicherInhalt())[schluesselFehlversuche], '0');
    });

    test('REQ-002 K10, K15: fünf falsche PINs beim Einschalten lösen die '
        'Selbstsperre aus', () async {
      final bio = FakeBiometrie();
      final s = await entsperrt(bio);
      for (var i = 0; i < 4; i++) {
        expect(await s.biometrieEinschalten('999998'), isNull);
      }
      expect(api.selbstSperrenAufrufe, 0);
      expect(await s.biometrieEinschalten('999998'), isNull);
      expect(api.selbstSperrenAufrufe, 1);
      expect(s.zustand, isA<OhneKonto>());
      expect(await speicherInhalt(), isEmpty);
      expect(bio.aufrufe, isEmpty);
    });

    test('REQ-002 K11, K15: Fehlversuche beim Einschalten und beim Entsperren '
        'zählen gemeinsam', () async {
      final s = await entsperrt(FakeBiometrie());
      await s.biometrieEinschalten('999998');
      await s.biometrieEinschalten('999998');
      await s.biometrieEinschalten('999998');
      final neu = neueSitzung(api);
      await neu.starten();
      expect((await speicherInhalt())[schluesselFehlversuche], '3');
    });

    test('REQ-002 K10, K15: ohne Netz bleibt die Selbstsperre ausstehend, '
        'Token und Merker bleiben', () async {
      api.selbstSperrenAntworten = [const KeineVerbindung<void>()];
      final s = await entsperrt(FakeBiometrie());
      for (var i = 0; i < 5; i++) {
        await s.biometrieEinschalten('999998');
      }
      expect(s.zustand, isA<SelbstsperreAusstehend>());
      expect(await speicherInhalt(), {
        schluesselToken: 'tok-1',
        schluesselSelbstsperre: 'true',
      });
    });
  });
}
