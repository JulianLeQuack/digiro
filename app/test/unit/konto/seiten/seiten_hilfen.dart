// Gemeinsame Hilfen der Seiten-Tests.
//
// Konvention für die Seiten (Vertrag zwischen Test und Umsetzung, siehe
// tasks.md): Eingabefelder, Schalter und Knöpfe tragen einen
// `ValueKey<String>`; Meldungen stehen in einem Widget mit `Key('meldung')`,
// Feldfehler in `Key('fehler-<feld>')`.
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../hilfen.dart';

/// Uhr der Seiten-Tests.
DateTime testJetzt = DateTime.utc(2026, 12, 11, 10);

/// Erstellt und startet eine Sitzung mit dem Speicher aus `speicherMitKonto`.
Future<Sitzung> startSitzung(
  FakeKontoApi api, {
  FakeBiometrie? biometrie,
  DateTime Function()? jetzt,
}) async {
  final s = Sitzung(
    api: api,
    speicher: Geraetespeicher(),
    biometrie: biometrie ?? FakeBiometrie(),
    jetzt: jetzt ?? () => testJetzt,
  );
  await s.starten();
  addTearDown(s.dispose);
  return s;
}

/// Eine entsperrte Sitzung (online).
Future<Sitzung> entsperrteSitzung(
  FakeKontoApi api, {
  FakeBiometrie? biometrie,
}) async {
  final s = await startSitzung(api, biometrie: biometrie);
  await s.pinPruefen(testPin);
  return s;
}

/// Zeigt [seite] in einem schmalen Fenster.
Future<void> zeige(
  WidgetTester tester,
  Widget seite, {
  double textSkalierung = 1,
}) async {
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textSkalierung)),
        child: child!,
      ),
      home: seite,
    ),
  );
  await tester.pumpAndSettle();
}

/// Schreibt [text] in das Feld mit dem Schlüssel [key].
Future<void> tippe(WidgetTester tester, String key, String text) async {
  final f = find.byKey(Key(key));
  expect(f, findsOneWidget, reason: 'Feld "$key"');
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

/// Tippt auf das Element mit dem Schlüssel [key] und wartet.
Future<void> druecke(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  expect(f, findsOneWidget, reason: 'Element "$key"');
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Finder für Text in der Meldung der Seite.
Finder inMeldung(Pattern text) => find.descendant(
  of: find.byKey(const Key('meldung')),
  matching: find.textContaining(text),
);

/// Finder für Text im Feldfehler von [feld].
Finder fehlerVon(String feld, [Pattern? text]) => find.descendant(
  of: find.byKey(Key('fehler-$feld')),
  matching: text == null ? find.byType(Text) : find.textContaining(text),
);

/// Füllt das Registrierungsformular mit gültigen Angaben.
Future<void> fuelleRegistrierung(
  WidgetTester tester, {
  String vorname = 'Anna-Lena',
  String nachname = "O'Brien",
  String email = 'anna@example.org',
  String mobil = '15112345678',
  bool haken = true,
}) async {
  await tippe(tester, 'vorname', vorname);
  await tippe(tester, 'nachname', nachname);
  await tippe(tester, 'email', email);
  await tippe(tester, 'mobilnummer', mobil);
  if (haken) {
    for (final k in [
      'volljaehrig',
      'zustimmungNutzungsbedingungen',
      'zustimmungDatenschutz',
    ]) {
      await druecke(tester, k);
    }
  }
}

/// Gibt PIN [pin] zweimal ein (zwei Schritte auf der Seite).
Future<void> legePinFest(
  WidgetTester tester,
  String pin, [
  String? zweite,
]) async {
  await tippe(tester, 'pin', pin);
  await druecke(tester, 'weiter');
  await tippe(tester, 'pin-wiederholung', zweite ?? pin);
  await druecke(tester, 'weiter');
}

/// Codes beider Kanäle eingeben und prüfen.
Future<void> gibCodesEin(WidgetTester tester, [String code = '123456']) async {
  await tippe(tester, 'code-email', code);
  await druecke(tester, 'pruefen-email');
  await tippe(tester, 'code-sms', code);
  await druecke(tester, 'pruefen-sms');
}
