// Szenarien auf Ebene der Sitzung (ohne Seiten): Entsperren, Selbstsperre,
// ohne Netz, ungültiges Token. Die Szenarien von Seite zu Seite (T16a-T19a)
// brauchen die Seiten und die Verdrahtung in app.dart (siehe tasks.md).
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter_test/flutter_test.dart';

import '../unit/konto/hilfen.dart';

Sitzung _app(FakeKontoApi api, DateTime Function() jetzt) => Sitzung(
  api: api,
  speicher: Geraetespeicher(),
  biometrie: FakeBiometrie(),
  jetzt: jetzt,
);

void main() {
  late FakeKontoApi api;
  var jetzt = DateTime.utc(2026, 12, 11, 10);

  setUp(() {
    api = FakeKontoApi();
    jetzt = DateTime.utc(2026, 12, 11, 10);
    speicherMitKonto();
  });

  testWidgets('REQ-002 K1, K2, K3: Start, PIN, 5 Minuten im Hintergrund', (
    tester,
  ) async {
    final app = _app(api, () => jetzt);
    await app.starten();
    // K1: gesperrt, bevor Kontodaten sichtbar sind; nichts wurde geladen
    expect(app.zustand, isA<Gesperrt>());
    expect(api.aufrufe, isEmpty);

    await app.pinPruefen(testPin);
    expect(app.zustand, isA<Entsperrt>());

    // K3: genau 5 Minuten: weiter wie zuvor
    inHintergrund(tester.binding);
    jetzt = jetzt.add(const Duration(minutes: 5));
    zurueck(tester.binding);
    expect(app.zustand, isA<Entsperrt>());

    // K2: 5 Minuten und 1 Sekunde: erneut entsperren
    inHintergrund(tester.binding);
    jetzt = jetzt.add(const Duration(minutes: 5, seconds: 1));
    zurueck(tester.binding);
    expect(app.zustand, isA<Gesperrt>());

    await app.pinPruefen(testPin);
    expect(app.zustand, isA<Entsperrt>());
  });

  test(
    'REQ-002 K10: fünf falsche PINs sperren das Gerät, dann Anmeldung',
    () async {
      final app = _app(api, () => jetzt);
      await app.starten();
      for (var i = 0; i < 4; i++) {
        await app.pinPruefen('999998');
        expect(app.zustand, isA<Gesperrt>());
      }
      await app.pinPruefen('999998');
      // Backend wurde gebeten zu sperren, danach sind alle Daten weg und die
      // Person muss sich nach REQ-019 neu anmelden (Zustand ohne Konto).
      expect(api.aufrufe, contains('selbstSperren:tok-1'));
      expect(app.zustand, isA<OhneKonto>());
      expect(await speicherInhalt(), isEmpty);

      // auch ein Neustart führt nicht zurück
      final neu = _app(api, () => jetzt);
      await neu.starten();
      expect(neu.zustand, isA<OhneKonto>());
    },
  );

  test(
    'REQ-002 K12: ohne Netz entsperrt die App mit den letzten Kontodaten',
    () async {
      api.kontoAntwort = const KeineVerbindung();
      final app = _app(api, () => jetzt);
      await app.starten();
      await app.pinPruefen(testPin);
      final z = app.zustand;
      expect(z, isA<Entsperrt>());
      expect((z as Entsperrt).offline, isTrue);
      expect(
        (await Geraetespeicher().kontodaten())?.vorname,
        'Anna-Lena',
        reason: 'zuletzt geladene Kontodaten bleiben verfügbar',
      );
      expect(await speicherInhalt(), containsPair(schluesselToken, 'tok-1'));
    },
  );

  test('REQ-002 K10, K12: Selbstsperre ohne Netz bleibt bestehen und wird '
      'beim nächsten Start nachgeholt, erst 204 löscht', () async {
    api.selbstSperrenAntworten = [
      const KeineVerbindung<void>(),
      const ApiFehler<void>('nicht_verfuegbar'),
      const Erfolg<void>(null),
    ];
    final app = _app(api, () => jetzt);
    await app.starten();
    for (var i = 0; i < 5; i++) {
      await app.pinPruefen('999998');
    }
    expect(app.zustand, isA<SelbstsperreAusstehend>());
    expect(await speicherInhalt(), {
      schluesselToken: 'tok-1',
      schluesselSelbstsperre: 'true',
    });

    final zweiterStart = _app(api, () => jetzt);
    await zweiterStart.starten();
    expect(zweiterStart.zustand, isA<SelbstsperreAusstehend>());
    expect(await speicherInhalt(), containsPair(schluesselToken, 'tok-1'));

    final dritterStart = _app(api, () => jetzt);
    await dritterStart.starten();
    expect(dritterStart.zustand, isA<OhneKonto>());
    expect(await speicherInhalt(), isEmpty);
    expect(api.selbstSperrenAufrufe, 3);
  });

  test(
    'REQ-003 K12: antwortet das Backend 401, löscht die App alle Daten',
    () async {
      api.kontoAntwort = const NichtGebunden();
      final app = _app(api, () => jetzt);
      await app.starten();
      await app.pinPruefen(testPin);
      expect(app.zustand, isA<OhneKonto>());
      expect(await speicherInhalt(), isEmpty);
    },
  );
}
