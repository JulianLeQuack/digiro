import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiri_check/kiri_check.dart';

import 'hilfen.dart';

enum Antwort { keineVerbindung, serverfehler, erfolg204, nichtGebunden }

Ergebnis<void> alsErgebnis(Antwort a) => switch (a) {
  Antwort.keineVerbindung => const KeineVerbindung<void>(),
  Antwort.serverfehler => const ApiFehler<void>('nicht_verfuegbar'),
  Antwort.erfolg204 => const Erfolg<void>(null),
  Antwort.nichtGebunden => const NichtGebunden<void>(),
};

Sitzung sitzung(FakeKontoApi api, [DateTime Function()? jetzt]) => Sitzung(
  api: api,
  speicher: Geraetespeicher(),
  biometrie: FakeBiometrie(),
  jetzt: jetzt ?? () => DateTime.utc(2026, 12, 11, 10),
);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  property(
    'REQ-002 K2, K3: Eigenschaft 9: Entsperren genau dann, wenn d > 5 min',
    () {
      forAll(integer(min: 0, max: 600000), (millis) async {
        speicherMitKonto();
        var jetzt = DateTime.utc(2026, 12, 11, 10);
        final s = sitzung(FakeKontoApi(), () => jetzt);
        await s.starten();
        await s.pinPruefen(testPin);
        expect(s.zustand, isA<Entsperrt>());

        inHintergrund(binding);
        jetzt = jetzt.add(Duration(milliseconds: millis));
        zurueck(binding);

        expect(
          s.zustand is Gesperrt,
          millis > const Duration(minutes: 5).inMilliseconds,
          reason: '$millis ms',
        );
      }, maxExamples: 60);
    },
  );

  property('REQ-002 K2, K3: Eigenschaft 9: Grenzwerte um 5 Minuten', () {
    forAll(constantFrom([299999, 300000, 300001]), (millis) async {
      speicherMitKonto();
      var jetzt = DateTime.utc(2026, 12, 11, 10);
      final s = sitzung(FakeKontoApi(), () => jetzt);
      await s.starten();
      await s.pinPruefen(testPin);
      inHintergrund(binding);
      jetzt = jetzt.add(Duration(milliseconds: millis));
      zurueck(binding);
      expect(s.zustand is Gesperrt, millis > 300000);
    }, maxExamples: 9);
  });

  property(
    'REQ-002 K9-K11: Eigenschaft 10: Zähler = Fehlversuche seit der letzten '
    'richtigen Eingabe, gesperrt genau beim fünften in Folge',
    () {
      forAll(
        list(combine2(boolean(), boolean()), minLength: 1, maxLength: 14),
        (schritte) async {
          speicherMitKonto();
          final api = FakeKontoApi();
          var erwartet = 0;
          var s = sitzung(api);
          await s.starten();
          for (final (richtig, neustart) in schritte) {
            if (neustart || s.zustand is! Gesperrt) {
              s = sitzung(api);
              await s.starten();
            }
            await s.pinPruefen(richtig ? testPin : '999998');
            if (richtig) {
              erwartet = 0;
              expect(s.zustand, isA<Entsperrt>());
            } else {
              erwartet++;
            }
            if (erwartet >= 5) {
              expect(api.selbstSperrenAufrufe, 1);
              expect(s.zustand, isA<OhneKonto>());
              return;
            }
            expect(api.selbstSperrenAufrufe, 0);
            if (!richtig) {
              expect(s.zustand, isA<Gesperrt>());
              expect(
                (await speicherInhalt())[schluesselFehlversuche],
                '$erwartet',
              );
            }
          }
        },
        maxExamples: 80,
      );
    },
  );

  property(
    'REQ-002 K10: Eigenschaft 10: Token und Merker sind genau dann gelöscht, '
    'wenn eine Antwort 204 oder 401 war',
    () {
      forAll(list(constantFrom(Antwort.values), minLength: 1, maxLength: 6), (
        antworten,
      ) async {
        speicherMitKonto();
        final api = FakeKontoApi()
          ..selbstSperrenAntworten = antworten.map(alsErgebnis).toList();
        final erste = sitzung(api);
        await erste.starten();
        for (var i = 0; i < 5; i++) {
          await erste.pinPruefen('999998');
        }
        // je weiterer Antwort ein Neustart der App
        for (var i = 1; i < antworten.length; i++) {
          await sitzung(api).starten();
        }
        final rest = await speicherInhalt();
        final bestaetigt = antworten.any(
          (a) => a == Antwort.erfolg204 || a == Antwort.nichtGebunden,
        );
        expect(rest.isEmpty, bestaetigt, reason: '$antworten -> $rest');
        if (!bestaetigt) {
          expect(rest.keys, {schluesselToken, schluesselSelbstsperre});
        }
      }, maxExamples: 60);
    },
  );
}
