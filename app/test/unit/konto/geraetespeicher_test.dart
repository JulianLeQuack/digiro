import 'dart:convert';

import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'hilfen.dart';

void main() {
  late Geraetespeicher speicher;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    speicher = Geraetespeicher();
  });

  test('REQ-002 K11: ohne Eintrag sind Token und PIN leer, Zähler 0', () async {
    expect(await speicher.token(), isNull);
    expect(await speicher.pinHash(), isNull);
    expect(await speicher.pinFehlversuche(), 0);
    expect(await speicher.biometrieAn(), isFalse);
    expect(await speicher.kontodaten(), isNull);
    expect(await speicher.selbstsperreAusstehend(), isFalse);
  });

  test('REQ-002 K11: Werte werden unter den Schlüsseln aus dem Design '
      'gespeichert', () async {
    await speicher.tokenSetzen('tok-9');
    await speicher.pinHashSetzen(testPinHash);
    await speicher.pinFehlversucheSetzen(3);
    await speicher.biometrieAnSetzen(an: true);
    await speicher.kontodatenSetzen(testKonto);
    await speicher.selbstsperreAusstehendSetzen(wert: true);

    final roh = await speicherInhalt();
    expect(roh[schluesselToken], 'tok-9');
    expect(roh[schluesselPin], testPinHash);
    expect(roh[schluesselFehlversuche], '3');
    expect(roh[schluesselBiometrie], 'true');
    expect(roh[schluesselSelbstsperre], 'true');
    expect(jsonDecode(roh[schluesselKontodaten]!), {
      'vorname': 'Anna-Lena',
      'nachname': "O'Brien",
      'email': 'anna@example.org',
      'mobilnummer': '+4915112345678',
    });

    expect(await speicher.token(), 'tok-9');
    expect(await speicher.pinHash(), testPinHash);
    expect(await speicher.pinFehlversuche(), 3);
    expect(await speicher.biometrieAn(), isTrue);
    expect((await speicher.kontodaten())?.email, 'anna@example.org');
    expect(await speicher.selbstsperreAusstehend(), isTrue);
  });

  test(
    'REQ-002 K12: Biometrie und Merker lassen sich wieder ausschalten',
    () async {
      await speicher.biometrieAnSetzen(an: true);
      await speicher.biometrieAnSetzen(an: false);
      expect(await speicher.biometrieAn(), isFalse);
      await speicher.selbstsperreAusstehendSetzen(wert: true);
      await speicher.selbstsperreAusstehendSetzen(wert: false);
      expect(await speicher.selbstsperreAusstehend(), isFalse);
    },
  );

  test('REQ-003 K1: loeschen entfernt alle Daten', () async {
    speicherMitKonto(
      zusaetzlich: {
        schluesselBiometrie: 'true',
        schluesselSelbstsperre: 'true',
      },
    );
    await speicher.loeschen();
    expect(await speicherInhalt(), isEmpty);
  });

  test(
    'REQ-002 K10: loeschenAusserSelbstsperre lässt nur Token und Merker',
    () async {
      speicherMitKonto(
        zusaetzlich: {
          schluesselBiometrie: 'true',
          schluesselSelbstsperre: 'true',
        },
      );
      await speicher.loeschenAusserSelbstsperre();
      expect(await speicherInhalt(), {
        schluesselToken: 'tok-1',
        schluesselSelbstsperre: 'true',
      });
    },
  );

  test('REQ-002 K10: loeschenAusserSelbstsperre entfernt PIN, Zähler, '
      'Kontodaten und Biometrie', () async {
    speicherMitKonto();
    await speicher.loeschenAusserSelbstsperre();
    final rest = await speicherInhalt();
    expect(rest.keys, isNot(contains(schluesselPin)));
    expect(rest.keys, isNot(contains(schluesselFehlversuche)));
    expect(rest.keys, isNot(contains(schluesselKontodaten)));
    expect(rest.keys, isNot(contains(schluesselBiometrie)));
  });
}
