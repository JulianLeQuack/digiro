// REQ-020: Eigenschaften E1, E2, E4 der DemoKontoApi (design.md,
// "Test-Eigenschaften").
import 'package:digiro/src/demo/demo_konto_api.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiri_check/kiri_check.dart';

import 'demo_hilfen.dart';

enum _Schritt { richtig, falsch, neu }

const _buchstaben = ['a', 'Z', 'ä', 'Ö', 'ß', 'é', 'ñ', '世'];

void main() {
  property('REQ-020 K14: Eigenschaft E1: jeder andere Code als 123456 ist '
      'falsch, 4 Versuche bleiben', () {
    final codes = oneOf([
      string(maxLength: 12),
      list(
        integer(min: 0, max: 9),
        minLength: 6,
        maxLength: 6,
      ).map((z) => z.join()),
      constantFrom(['', ' 123456', '123456 ', '１２３４５６', '12345', '1234567']),
    ]);
    forAll(combine2(codes, constantFrom(Kanal.values)), (p) async {
      final code = p.$1 as String;
      if (code == DemoKontoApi.code) return;
      final api = neueDemo();
      final id = await neuerVorgang(api);
      final e = await api.bestaetige(id, p.$2, code);
      expect(e, isA<ApiFehler<Bestaetigt>>(), reason: code);
      final f = e as ApiFehler<Bestaetigt>;
      expect(f.code, 'code_falsch', reason: code);
      expect(f.details['verbleibendeVersuche'], 4, reason: code);
      // der Kanal bleibt unbestätigt, auch wenn der andere bestätigt wird
      final anderer = p.$2 == Kanal.email ? Kanal.sms : Kanal.email;
      final ok = wertVon(await api.bestaetige(id, anderer, DemoKontoApi.code));
      expect(
        p.$2 == Kanal.email ? ok.emailBestaetigt : ok.smsBestaetigt,
        isFalse,
        reason: code,
      );
      expect(
        (await api.abschliessen(id) as ApiFehler<Bindung>).code,
        'nicht_bestaetigt',
      );
    }, maxExamples: 300);
  });

  property('REQ-020 K13-K16: Eigenschaft E2: Antworten folgen dem Modell '
      'der Fehlversuche', () {
    final schritte = list(
      combine2(constantFrom(_Schritt.values), constantFrom(Kanal.values)),
      maxLength: 25,
    );
    forAll(schritte, (folge) async {
      final api = neueDemo();
      final id = await neuerVorgang(api);
      final fehl = {for (final k in Kanal.values) k: 0};
      final ok = {for (final k in Kanal.values) k: false};
      for (final (schritt, k) in folge) {
        final n = fehl[k]!;
        switch (schritt) {
          case _Schritt.neu:
            expect(await api.neuerCode(id, k), isA<Erfolg<void>>());
            fehl[k] = 0;
          case _Schritt.richtig || _Schritt.falsch:
            final e = await api.bestaetige(
              id,
              k,
              schritt == _Schritt.richtig ? DemoKontoApi.code : '000000',
            );
            if (n >= DemoKontoApi.maxFehlversuche) {
              expect((e as ApiFehler<Bestaetigt>).code, 'code_ungueltig');
              expect(e.details['grund'], 'zu_viele_versuche');
            } else if (schritt == _Schritt.falsch) {
              final f = e as ApiFehler<Bestaetigt>;
              expect(f.code, 'code_falsch');
              expect(f.details['verbleibendeVersuche'], 5 - (n + 1));
              fehl[k] = n + 1;
            } else {
              ok[k] = true;
              final b = wertVon(e);
              expect(b.emailBestaetigt, ok[Kanal.email]);
              expect(b.smsBestaetigt, ok[Kanal.sms]);
            }
        }
      }
    }, maxExamples: 200);
  });

  property('REQ-020 K18: Eigenschaft E4: jede gültige Registrierung ergibt '
      'genau die eingegebenen Kontodaten', () {
    final name = list(
      constantFrom(_buchstaben),
      minLength: 1,
      maxLength: 20,
    ).map((l) => l.join());
    final lokal = list(
      constantFrom(['a', 'b', 'x', '1', '.', '_']),
      minLength: 1,
      maxLength: 10,
    ).map((l) => 'p${l.join()}');
    final mobil = list(
      integer(min: 0, max: 9),
      minLength: 8,
      maxLength: 9,
    ).map((z) => '+4915${z.join()}');
    forAll(combine4(name, name, lokal, mobil), (p) async {
      final api = neueDemo();
      final d = Registrierungsdaten(
        vorname: p.$1,
        nachname: p.$2,
        email: '${p.$3}@example.org',
        mobilnummer: p.$4,
        volljaehrig: true,
        zustimmungNutzungsbedingungen: true,
        zustimmungDatenschutz: true,
        zugestimmt: const Versionen(
          nutzungsbedingungen: 'demo',
          datenschutz: 'demo',
        ),
      );
      final id = wertVon(await api.registrieren(d));
      await api.bestaetige(id, Kanal.email, DemoKontoApi.code);
      await api.bestaetige(id, Kanal.sms, DemoKontoApi.code);
      final b = wertVon(await api.abschliessen(id));
      expect(b.geraeteToken, DemoKontoApi.geraeteToken);
      expect(b.konto.vorname, d.vorname);
      expect(b.konto.nachname, d.nachname);
      expect(b.konto.email, d.email);
      expect(b.konto.mobilnummer, d.mobilnummer);
    }, maxExamples: 150);
  });
}
