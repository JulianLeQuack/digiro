import 'package:digiro/src/konto/biometrie.dart';
import 'package:digiro/src/konto/seiten/entsperren_seite.dart';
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

  Future<Sitzung> oeffne(WidgetTester tester) async {
    final s = await startSitzung(api, biometrie: bio);
    await zeige(tester, EntsperrenSeite(sitzung: s));
    return s;
  }

  testWidgets('REQ-002 K1: die Seite zeigt keine Kontodaten', (tester) async {
    await oeffne(tester);
    for (final daten in [
      'Anna-Lena',
      "O'Brien",
      'anna@example.org',
      '+4915112345678',
    ]) {
      expect(find.textContaining(daten), findsNothing, reason: daten);
    }
    expect(find.byKey(const Key('pin')), findsOneWidget);
  });

  testWidgets('REQ-002 K1: richtige PIN entsperrt', (tester) async {
    final s = await oeffne(tester);
    await tippe(tester, 'pin', testPin);
    await druecke(tester, 'entsperren');
    expect(s.zustand, isA<Entsperrt>());
  });

  testWidgets('REQ-002 K9: falsche PIN: verbleibende Versuche werden genannt', (
    tester,
  ) async {
    final s = await oeffne(tester);
    await tippe(tester, 'pin', '999998');
    await druecke(tester, 'entsperren');
    expect(s.zustand, isA<Gesperrt>());
    expect(inMeldung('4'), findsOneWidget);
    await tippe(tester, 'pin', '999998');
    await druecke(tester, 'entsperren');
    expect(inMeldung('3'), findsOneWidget);
  });

  testWidgets('REQ-002 K10: nach fünf falschen PINs sperrt sich das Gerät', (
    tester,
  ) async {
    final s = await oeffne(tester);
    for (var i = 0; i < 5; i++) {
      await tippe(tester, 'pin', '999998');
      await druecke(tester, 'entsperren');
    }
    expect(api.aufrufe, contains('selbstSperren:tok-1'));
    expect(s.zustand, isA<OhneKonto>());
  });

  testWidgets('REQ-002 K6: mit eingeschalteter Biometrie wird zuerst die '
      'Biometrie angeboten', (tester) async {
    speicherMitKonto(zusaetzlich: {schluesselBiometrie: 'true'});
    final s = await oeffne(tester);
    expect(bio.aufrufe, ['entsperren']);
    expect(s.zustand, isA<Entsperrt>());
  });

  for (final e in [BioErgebnis.abgebrochen, BioErgebnis.fehlgeschlagen]) {
    testWidgets('REQ-002 K7: Biometrie ${e.name}: die App-PIN wird angeboten', (
      tester,
    ) async {
      speicherMitKonto(zusaetzlich: {schluesselBiometrie: 'true'});
      bio.entsperrenErgebnis = e;
      final s = await oeffne(tester);
      expect(s.zustand, isA<Gesperrt>());
      expect(find.byKey(const Key('pin')), findsOneWidget);
      await tippe(tester, 'pin', testPin);
      await druecke(tester, 'entsperren');
      expect(s.zustand, isA<Entsperrt>());
    });
  }

  testWidgets('REQ-002 K7: ohne Biometrie auf dem Gerät gleich die PIN', (
    tester,
  ) async {
    speicherMitKonto(zusaetzlich: {schluesselBiometrie: 'true'});
    bio.istVerfuegbar = false;
    await oeffne(tester);
    expect(bio.aufrufe, isEmpty);
    expect(find.byKey(const Key('pin')), findsOneWidget);
  });

  testWidgets('REQ-002 K7: ausgeschaltete Biometrie wird nicht angeboten', (
    tester,
  ) async {
    await oeffne(tester);
    expect(bio.aufrufe, isEmpty);
  });

  testWidgets(
    'REQ-002 K8: geänderte Merkmale: Biometrie aus, PIN mit Hinweis',
    (tester) async {
      speicherMitKonto(zusaetzlich: {schluesselBiometrie: 'true'});
      bio.entsperrenErgebnis = BioErgebnis.merkmaleGeaendert;
      final s = await oeffne(tester);
      expect(s.zustand, isA<Gesperrt>());
      expect(s.hinweis, SitzungsHinweis.biometrieGeaendert);
      expect(find.byKey(const Key('meldung')), findsOneWidget);
      expect(find.byKey(const Key('pin')), findsOneWidget);
      expect(await speicherInhalt(), isNot(contains(schluesselBiometrie)));
    },
  );
}
