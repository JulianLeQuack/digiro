// REQ-020: DemoKontoApi (design.md, "DemoKontoApi implements KontoApi").
import 'package:digiro/src/demo/demo_konto_api.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'demo_hilfen.dart';

ApiFehler<T> _fehler<T>(Ergebnis<T> e) {
  expect(e, isA<ApiFehler<T>>());
  return e as ApiFehler<T>;
}

void main() {
  late DemoKontoApi api;

  setUp(() => api = neueDemo());

  test('REQ-020 K13, K18: Registrierung mit 123456 für beide Kanäle ergibt '
      'die eingegebenen Kontodaten', () async {
    final id = await neuerVorgang(api);
    final e1 = wertVon(await api.bestaetige(id, Kanal.email, '123456'));
    expect(e1.emailBestaetigt, isTrue);
    expect(e1.smsBestaetigt, isFalse);
    final e2 = wertVon(await api.bestaetige(id, Kanal.sms, '123456'));
    expect(e2.smsBestaetigt, isTrue);
    final b = wertVon(await api.abschliessen(id));
    expect(b.geraeteToken, DemoKontoApi.geraeteToken);
    expect(b.konto.vorname, 'Anna-Lena');
    expect(b.konto.nachname, "O'Brien");
    expect(b.konto.email, 'anna@example.org');
    expect(b.konto.mobilnummer, '+4915112345678');
  });

  test('REQ-020 K19: Anmeldung ergibt Erika Mustermann mit der eingegebenen '
      'E-Mail', () async {
    final id = wertVon(await api.anmelden('max@example.org'));
    await api.bestaetige(id, Kanal.email, '123456');
    await api.bestaetige(id, Kanal.sms, '123456');
    final b = wertVon(await api.abschliessen(id));
    expect(b.konto.vorname, 'Erika');
    expect(b.konto.nachname, 'Mustermann');
    expect(b.konto.email, 'max@example.org');
  });

  test('REQ-020 K14: falscher Code: code_falsch mit verbleibenden '
      'Versuchen', () async {
    final id = await neuerVorgang(api);
    final f = _fehler(await api.bestaetige(id, Kanal.sms, '654321'));
    expect(f.code, 'code_falsch');
    expect(f.details, {'kanal': 'sms', 'verbleibendeVersuche': 4});
  });

  test('REQ-020 K15, K16: fünf falsche Codes machen den Code ungültig, ein '
      'neuer Code gibt fünf neue Versuche', () async {
    final id = await neuerVorgang(api);
    for (var i = 4; i >= 0; i--) {
      final f = _fehler(await api.bestaetige(id, Kanal.email, '000000'));
      expect(f.details['verbleibendeVersuche'], i);
    }
    final u = _fehler(await api.bestaetige(id, Kanal.email, '123456'));
    expect(u.code, 'code_ungueltig');
    expect(u.details, {'kanal': 'email', 'grund': 'zu_viele_versuche'});

    expect(await api.neuerCode(id, Kanal.email), isA<Erfolg<void>>());
    final ok = wertVon(await api.bestaetige(id, Kanal.email, '123456'));
    expect(ok.emailBestaetigt, isTrue);
  });

  test('REQ-020 K11: Abschluss vor beiden Codes: nicht_bestaetigt', () async {
    final id = await neuerVorgang(api);
    await api.bestaetige(id, Kanal.email, '123456');
    expect(_fehler(await api.abschliessen(id)).code, 'nicht_bestaetigt');
  });

  test('REQ-020 K11: unbekannter Vorgang', () async {
    expect(
      _fehler(await api.bestaetige('x', Kanal.email, '123456')).code,
      'vorgang_unbekannt',
    );
    expect(
      _fehler(await api.neuerCode('x', Kanal.sms)).code,
      'vorgang_unbekannt',
    );
    expect(_fehler(await api.abschliessen('x')).code, 'vorgang_unbekannt');
    final id = await neuerVorgang(api);
    await api.bestaetige(id, Kanal.email, '123456');
    await api.bestaetige(id, Kanal.sms, '123456');
    await api.abschliessen(id);
    expect(_fehler(await api.abschliessen(id)).code, 'vorgang_unbekannt');
  });

  test(
    'REQ-020 K17: ungültige Registrierung: eingabe_ungueltig je Feld',
    () async {
      final f = _fehler(
        await api.registrieren(
          const Registrierungsdaten(
            vorname: ' ',
            nachname: 'X1',
            email: 'kein-at',
            mobilnummer: '+4930123456',
            volljaehrig: false,
            zustimmungNutzungsbedingungen: false,
            zustimmungDatenschutz: false,
            zugestimmt: Versionen(nutzungsbedingungen: 'a', datenschutz: 'b'),
          ),
        ),
      );
      expect(f.code, 'eingabe_ungueltig');
      expect(f.felder, {
        'vorname': 'leer',
        'nachname': 'ungueltig',
        'email': 'ungueltig',
        'mobilnummer': 'nicht_unterstuetzt',
        'volljaehrig': 'fehlt',
        'zustimmungNutzungsbedingungen': 'fehlt',
        'zustimmungDatenschutz': 'fehlt',
      });
    },
  );

  test(
    'REQ-020 K17, K21: ungültige E-Mail bei Anmeldung und Sperr-Link',
    () async {
      expect(_fehler(await api.anmelden('a@b')).felder, {'email': 'ungueltig'});
      expect(_fehler(await api.sperrLinkAnfordern('nix')).felder, {
        'email': 'ungueltig',
      });
      expect(
        await api.sperrLinkAnfordern('a@example.org'),
        isA<Erfolg<void>>(),
      );
    },
  );

  test(
    'REQ-020 K20: Rechtstexte sind Platzhalter unter digiro.invalid',
    () async {
      final r = wertVon(await api.rechtstexte());
      for (final t in [r.nutzungsbedingungen, r.datenschutz]) {
        expect(Uri.parse(t.url).scheme, 'https');
        expect(Uri.parse(t.url).host, 'digiro.invalid');
        expect(t.version, 'demo');
      }
    },
  );

  test('REQ-020 K24: konto liefert gespeicherte Kontodaten, ohne welche das '
      'Beispielkonto', () async {
    final k = wertVon(await api.konto(DemoKontoApi.geraeteToken));
    expect(k.vorname, 'Erika');
    await Geraetespeicher(speicher: demoPlattformSpeicher).kontodatenSetzen(
      const Kontodaten(
        vorname: 'Anna',
        nachname: 'B',
        email: 'a@example.org',
        mobilnummer: '+4915112345678',
      ),
    );
    expect(wertVon(await api.konto(DemoKontoApi.geraeteToken)).vorname, 'Anna');
  });

  test('REQ-020 K26: fremdes Token ist NichtGebunden', () async {
    expect(await api.konto('tok-echt'), isA<NichtGebunden<Kontodaten>>());
  });

  test('REQ-020 K22, K23: abmelden und selbstSperren gelingen', () async {
    expect(await api.abmelden(DemoKontoApi.geraeteToken), isA<Erfolg<void>>());
    expect(
      await api.selbstSperren(DemoKontoApi.geraeteToken),
      isA<Erfolg<void>>(),
    );
  });

  test('REQ-020 K25: Demo-Speicher hat einen eigenen Bereich mit denselben '
      'Schutzoptionen', () {
    const standard = FlutterSecureStorage();
    expect(demoPlattformSpeicher.aOptions.storageNamespace, 'digiro_demo');
    expect(
      demoPlattformSpeicher.aOptions.storageNamespace,
      isNot(standard.aOptions.storageNamespace),
    );
    expect(demoPlattformSpeicher.iOptions.accountName, 'digiro_demo');
    expect(
      demoPlattformSpeicher.iOptions.accountName,
      isNot(standard.iOptions.accountName),
    );
    expect(
      demoPlattformSpeicher.iOptions.toMap()['accessibility'],
      KeychainAccessibility.unlocked_this_device.name,
    );
  });
}
