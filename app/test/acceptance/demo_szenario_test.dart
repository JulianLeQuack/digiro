// Szenarien REQ-020: Demo-Modus ohne Backend, mit echter Sitzung, echtem
// Gerätespeicher (Plugin-Attrappe wie in den übrigen Tests), DemoKontoApi und
// FakeBiometrie (Plattform-Biometrie unter Linux nicht verfügbar).
import 'dart:io';

import 'package:digiro/src/app.dart';
import 'package:digiro/src/demo/demo_hinweis.dart';
import 'package:digiro/src/demo/demo_konto_api.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/seiten/codes_seite.dart';
import 'package:digiro/src/konto/seiten/entsperren_seite.dart';
import 'package:digiro/src/konto/seiten/pin_festlegen_seite.dart';
import 'package:digiro/src/konto/seiten/registrierung_seite.dart';
import 'package:digiro/src/konto/seiten/start_seite.dart';
import 'package:digiro/src/konto/seiten/willkommen_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'szenario_hilfen.dart';

/// Zählt, ob irgendwo ein HttpClient erzeugt wird (K12).
class _KeinNetz extends HttpOverrides {
  int erzeugt = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    erzeugt++;
    return super.createHttpClient(context);
  }
}

const _hinweis = Key('demo_hinweis');

Future<Sitzung> _demoSitzung() async {
  final s = Sitzung(
    api: DemoKontoApi(
      speicher: Geraetespeicher(speicher: demoPlattformSpeicher),
    ),
    speicher: Geraetespeicher(speicher: demoPlattformSpeicher),
    biometrie: FakeBiometrie(),
    jetzt: () => testJetzt,
  );
  await s.starten();
  addTearDown(s.dispose);
  return s;
}

Future<Sitzung> _zeigeDemo(WidgetTester tester, {double schrift = 1}) async {
  final s = await _demoSitzung();
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = schrift;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(DigiroApp(sitzung: s, api: s.api, demo: true));
  await tester.pumpAndSettle();
  return s;
}

/// Der Demo-Hinweis ist genau einmal da, sichtbar und trägt den Text.
void _hinweisSichtbar(WidgetTester tester, String seite) {
  expect(find.byKey(_hinweis), findsOneWidget, reason: seite);
  expect(find.byKey(_hinweis).hitTestable(), findsOneWidget, reason: seite);
  expect(
    find.descendant(
      of: find.byKey(_hinweis),
      matching: find.text(DemoHinweis.text),
    ),
    findsOneWidget,
    reason: seite,
  );
}

Future<void> _registriere(WidgetTester tester) async {
  await druecke(tester, 'registrieren');
  await fuelleRegistrierung(tester);
  await druecke(tester, 'weiter');
  await gibCodesEin(tester);
  await legePinFest(tester, testPin);
}

void main() {
  late _KeinNetz netz;
  HttpOverrides? vorher;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    netz = _KeinNetz();
    vorher = HttpOverrides.current;
    HttpOverrides.global = netz;
  });

  // K12: in keinem Demo-Szenario entsteht eine Netzverbindung.
  tearDown(() {
    HttpOverrides.global = vorher;
    expect(netz.erzeugt, 0, reason: 'HttpClient in der Demo erzeugt');
  });

  testWidgets('REQ-020 K6, K7, K9, K11, K12, K13, K18, K20: Registrierung in '
      'der Demo, Hinweis auf jeder Seite, kein Netz', (tester) async {
    final semantik = tester.ensureSemantics();
    await _zeigeDemo(tester);
    expect(find.byType(WillkommenSeite), findsOneWidget);
    _hinweisSichtbar(tester, 'Willkommen');
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
      'Digiro Demo',
    );
    expect(find.bySemanticsLabel(DemoHinweis.text), findsOneWidget);

    await druecke(tester, 'registrieren');
    expect(find.byType(RegistrierungSeite), findsOneWidget);
    _hinweisSichtbar(tester, 'Registrierung');
    expect(text('digiro.invalid'), findsWidgets);
    await fuelleRegistrierung(tester);
    await druecke(tester, 'weiter');
    expect(find.byType(CodesSeite), findsOneWidget);
    _hinweisSichtbar(tester, 'Codes');
    await gibCodesEin(tester);
    expect(find.byType(PinFestlegenSeite), findsOneWidget);
    _hinweisSichtbar(tester, 'PIN');
    await legePinFest(tester, testPin);

    expect(find.byType(StartSeite), findsOneWidget);
    _hinweisSichtbar(tester, 'Start');
    expect(text('Anna-Lena'), findsWidgets);
    expect(
      (await speicherInhalt())[schluesselToken],
      DemoKontoApi.geraeteToken,
    );
    await druecke(tester, 'einstellungen');
    _hinweisSichtbar(tester, 'Einstellungen');
    expect(netz.erzeugt, 0);
    semantik.dispose();
  });

  testWidgets('REQ-020 K6, K7: Hinweis bleibt über dem PIN-Dialog sichtbar '
      'und vorlesbar', (tester) async {
    final semantik = tester.ensureSemantics();
    await _zeigeDemo(tester);
    await _registriere(tester);
    await druecke(tester, 'einstellungen');
    await druecke(tester, 'biometrie');
    expect(find.byType(Dialog), findsOneWidget);
    _hinweisSichtbar(tester, 'Dialog');
    expect(find.bySemanticsLabel(DemoHinweis.text), findsOneWidget);
    semantik.dispose();
  });

  testWidgets('REQ-020 K19: Anmeldung zeigt Erika Mustermann mit der '
      'eingegebenen E-Mail', (tester) async {
    await _zeigeDemo(tester);
    await druecke(tester, 'anmelden');
    await tippe(tester, 'email', 'max@example.org');
    await druecke(tester, 'weiter');
    await gibCodesEin(tester);
    await legePinFest(tester, '246813');
    expect(find.byType(StartSeite), findsOneWidget);
    expect(text('Erika'), findsWidgets);
    expect(text('max@example.org'), findsWidgets);
    expect(netz.erzeugt, 0);
  });

  testWidgets('REQ-020 K14, K15, K16: falscher Code, fünfmal falsch, neuer '
      'Code, dann gilt 123456', (tester) async {
    await _zeigeDemo(tester);
    await druecke(tester, 'registrieren');
    await fuelleRegistrierung(tester);
    await druecke(tester, 'weiter');

    await tippe(tester, 'code-email', '111111');
    await druecke(tester, 'pruefen-email');
    expect(inMeldung('Der Code ist falsch. Noch 4 Versuche.'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await druecke(tester, 'pruefen-email');
    }
    await druecke(tester, 'pruefen-email');
    expect(inMeldung('Zu viele falsche Eingaben'), findsOneWidget);

    await druecke(tester, 'neuer-code-email');
    await gibCodesEin(tester);
    expect(find.byType(PinFestlegenSeite), findsOneWidget);
  });

  testWidgets('REQ-020 K21: Sperr-Link: Bestätigung, nichts gesendet', (
    tester,
  ) async {
    await _zeigeDemo(tester);
    await druecke(tester, 'anmelden');
    await druecke(tester, 'geraet-verloren');
    await tippe(tester, 'email', 'anna@example.org');
    await druecke(tester, 'senden');
    expect(find.byKey(const Key('bestaetigung')), findsOneWidget);
    _hinweisSichtbar(tester, 'Sperr-Link');
    expect(netz.erzeugt, 0);
  });

  testWidgets('REQ-020 K22: Abmelden löscht alle Demo-Daten', (tester) async {
    await _zeigeDemo(tester);
    await _registriere(tester);
    await druecke(tester, 'einstellungen');
    await druecke(tester, 'abmelden');
    expect(find.byType(WillkommenSeite), findsOneWidget);
    expect(await speicherInhalt(), isEmpty);
  });

  testWidgets('REQ-020 K24, K23: Neustart verlangt die PIN und behält das '
      'Konto; fünf falsche PINs löschen alles', (tester) async {
    await _zeigeDemo(tester);
    await _registriere(tester);

    // Neustart: neue Sitzung und neue Demo auf demselben Speicher
    await tester.pumpWidget(const SizedBox());
    await _zeigeDemo(tester);
    expect(find.byType(EntsperrenSeite), findsOneWidget);
    _hinweisSichtbar(tester, 'Entsperren');
    expect(text('Anna-Lena'), findsNothing);
    await tippe(tester, 'pin', testPin);
    await druecke(tester, 'entsperren');
    expect(find.byType(StartSeite), findsOneWidget);
    expect(text('Anna-Lena'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    await _zeigeDemo(tester);
    for (var i = 0; i < 5; i++) {
      await tippe(tester, 'pin', '999998');
      await druecke(tester, 'entsperren');
    }
    expect(find.byType(WillkommenSeite), findsOneWidget);
    expect(await speicherInhalt(), isEmpty);
  });

  testWidgets('REQ-020 K26: fremdes Token im Speicher: Bitte neu anmelden', (
    tester,
  ) async {
    speicherMitKonto();
    await _zeigeDemo(tester);
    await tippe(tester, 'pin', testPin);
    await druecke(tester, 'entsperren');
    expect(find.byType(WillkommenSeite), findsOneWidget);
    expect(inMeldung('Bitte neu anmelden'), findsOneWidget);
    expect(await speicherInhalt(), isEmpty);
  });

  testWidgets('REQ-020 K8: bei 200 % Schrift bleibt der Hinweis lesbar und '
      'die Seite bedienbar', (tester) async {
    await _zeigeDemo(tester, schrift: 2);
    expect(tester.takeException(), isNull);
    _hinweisSichtbar(tester, 'Willkommen 200 %');
    final hinweis = tester.getRect(find.byKey(_hinweis));
    final knopf = tester.getRect(find.byKey(const Key('registrieren')));
    expect(hinweis.overlaps(knopf), isFalse);
    await druecke(tester, 'registrieren');
    expect(tester.takeException(), isNull);
    expect(find.byType(RegistrierungSeite), findsOneWidget);
    _hinweisSichtbar(tester, 'Registrierung 200 %');
  });

  testWidgets('REQ-020 K17: ungültige Eingaben und PIN werden in der Demo '
      'markiert, es geht nicht weiter', (tester) async {
    await _zeigeDemo(tester);
    await druecke(tester, 'registrieren');
    await fuelleRegistrierung(tester, vorname: ' ', mobil: '3012345678');
    await druecke(tester, 'weiter');
    expect(find.byType(RegistrierungSeite), findsOneWidget);
    expect(fehlerVon('vorname'), findsOneWidget);
    expect(fehlerVon('mobilnummer'), findsOneWidget);
    expect(find.byType(CodesSeite), findsNothing);

    await tippe(tester, 'vorname', 'Anna-Lena');
    await tippe(tester, 'mobilnummer', '15112345678');
    await druecke(tester, 'weiter');
    await gibCodesEin(tester);
    await tippe(tester, 'pin', '111111');
    await druecke(tester, 'weiter');
    expect(text('sechs gleichen Ziffern'), findsOneWidget);
    expect(find.byType(PinFestlegenSeite), findsOneWidget);
    expect(find.byType(StartSeite), findsNothing);
    _hinweisSichtbar(tester, 'PIN ungültig');
  });

  testWidgets('REQ-020 K10: ohne Demo kein Hinweis, Titel Digiro', (
    tester,
  ) async {
    speicherMitKonto();
    final api = FakeKontoApi();
    final s = await startSitzung(api);
    await zeigeApp(tester, s, api);
    expect(find.byKey(_hinweis), findsNothing);
    expect(text('Demo'), findsNothing);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
      DigiroApp.title,
    );
  });
}
