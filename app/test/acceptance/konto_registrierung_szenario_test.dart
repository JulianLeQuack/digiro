// Szenarien REQ-001: Registrierung von Seite zu Seite (T16a).
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/anmelden_seite.dart';
import 'package:digiro/src/konto/seiten/start_seite.dart';
import 'package:digiro/src/konto/seiten/willkommen_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'szenario_hilfen.dart';

void main() {
  late FakeKontoApi api;
  late Sitzung sitzung;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    api = FakeKontoApi();
    sitzung = await startSitzung(api);
  });

  Future<void> bisZuDenCodes(WidgetTester tester) async {
    await zeigeApp(tester, sitzung, api);
    expect(find.byType(WillkommenSeite), findsOneWidget);
    await druecke(tester, 'registrieren');
    await fuelleRegistrierung(tester);
    await druecke(tester, 'weiter');
  }

  testWidgets('REQ-001 K1, K5, K6, K7: Rechtstexte, Formular, Codes, PIN '
      'zweimal, Startseite', (tester) async {
    await bisZuDenCodes(tester);
    await gibCodesEin(tester);
    await legePinFest(tester, '135790');

    expect(find.byType(StartSeite), findsOneWidget);
    expect(text('Anna-Lena'), findsWidgets);
    expect(sitzung.zustand, isA<Entsperrt>());
    expect((await speicherInhalt())[schluesselToken], 't-neu');
    expect(api.registrierungen.single.zugestimmt.nutzungsbedingungen, 'NB-1');
  });

  testWidgets('REQ-001 K26: keine Verbindung: Meldung, Eingaben bleiben, '
      'erneut versuchen führt weiter', (tester) async {
    api.registrierenAntwort = const KeineVerbindung();
    await bisZuDenCodes(tester);
    expect(inMeldung('Keine Verbindung'), findsOneWidget);
    expect(find.text('anna@example.org'), findsOneWidget);

    api.registrierenAntwort = const Erfolg('vorgang-1');
    await druecke(tester, 'erneut');
    await gibCodesEin(tester);
    await legePinFest(tester, '135790');
    expect(find.byType(StartSeite), findsOneWidget);
  });

  testWidgets('REQ-001 K24: Mobilnummer vergeben: kein Konto, Verweis auf '
      'die Anmeldung', (tester) async {
    api.bestaetigeAntworten = [const ApiFehler('mobilnummer_vergeben')];
    await bisZuDenCodes(tester);
    await tippe(tester, 'code-sms', '123456');
    await druecke(tester, 'pruefen-sms');
    await druecke(tester, 'zur-anmeldung');
    expect(find.byType(AnmeldenSeite), findsOneWidget);
    expect(sitzung.zustand, isA<OhneKonto>());
    expect(await speicherInhalt(), isEmpty);
  });

  testWidgets('REQ-001 K25: Konto existiert beim Abschluss: kein zweites '
      'Konto, Verweis auf die Anmeldung', (tester) async {
    api.abschliessenAntworten = [const ApiFehler('konto_existiert')];
    await bisZuDenCodes(tester);
    await gibCodesEin(tester);
    await druecke(tester, 'zur-anmeldung');
    expect(find.byType(AnmeldenSeite), findsOneWidget);
    expect(await speicherInhalt(), isEmpty);
  });

  testWidgets('REQ-001 K30: Fassung beim Abschluss veraltet: aktuelle '
      'Fassung, erneute Zustimmung, Konto angelegt', (tester) async {
    api.abschliessenAntworten = [
      const ApiFehler(
        'zustimmung_veraltet',
        details: {
          'aktuell': {
            'nutzungsbedingungen': {
              'version': 'NB-2',
              'url': 'https://digiro.example/n',
            },
            'datenschutz': {
              'version': 'DS-1',
              'url': 'https://digiro.example/d',
            },
          },
        },
      ),
      const Erfolg(Bindung(geraeteToken: 't-neu', konto: testKonto)),
    ];
    await bisZuDenCodes(tester);
    await gibCodesEin(tester);
    expect(text('NB-2'), findsWidgets);
    await druecke(tester, 'zustimmungNutzungsbedingungen');
    await druecke(tester, 'zustimmungDatenschutz');
    await druecke(tester, 'weiter');
    await legePinFest(tester, '135790');

    expect(api.abschluesse.last?.nutzungsbedingungen, 'NB-2');
    expect(find.byType(StartSeite), findsOneWidget);
    expect((await speicherInhalt())[schluesselToken], 't-neu');
  });

  testWidgets('REQ-001 K22: abweichende zweite PIN: neu festlegen, danach '
      'klappt es', (tester) async {
    await bisZuDenCodes(tester);
    await gibCodesEin(tester);
    await legePinFest(tester, '135790', '135791');
    expect(find.byType(StartSeite), findsNothing);
    expect(await speicherInhalt(), isEmpty);
    await legePinFest(tester, '246813');
    expect(find.byType(StartSeite), findsOneWidget);
  });
}
