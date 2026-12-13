import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/codes_seite.dart';
import 'package:digiro/src/konto/seiten/pin_festlegen_seite.dart';
import 'package:digiro/src/konto/seiten/zustimmung_erneuern_seite.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../hilfen.dart';
import 'seiten_hilfen.dart';

const _versionen = Versionen(nutzungsbedingungen: 'NB-1', datenschutz: 'DS-1');

void main() {
  late FakeKontoApi api;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    api = FakeKontoApi();
  });

  Future<void> oeffne(
    WidgetTester tester, {
    Versionen? zugestimmt = _versionen,
  }) async {
    final sitzung = await startSitzung(api);
    await zeige(
      tester,
      CodesSeite(
        api: api,
        sitzung: sitzung,
        vorgangId: 'vorgang-1',
        zugestimmt: zugestimmt,
      ),
    );
  }

  testWidgets('REQ-001 K5: beide Codes richtig führen zur PIN-Seite, der '
      'Abschluss sendet die zugestimmten Versionen', (tester) async {
    await oeffne(tester);
    await gibCodesEin(tester);
    expect(api.bestaetigungen, ['email:123456', 'sms:123456']);
    expect(api.abschluesse.single?.nutzungsbedingungen, 'NB-1');
    expect(find.byType(PinFestlegenSeite), findsOneWidget);
  });

  testWidgets('REQ-019 K2: bei der Anmeldung wird ohne Versionen '
      'abgeschlossen', (tester) async {
    await oeffne(tester, zugestimmt: null);
    await gibCodesEin(tester);
    expect(api.abschluesse, [null]);
    expect(find.byType(PinFestlegenSeite), findsOneWidget);
  });

  testWidgets('REQ-001 K5: mit nur einem bestätigten Code gibt es noch '
      'keinen Abschluss', (tester) async {
    await oeffne(tester);
    await tippe(tester, 'code-email', '123456');
    await druecke(tester, 'pruefen-email');
    expect(api.abschluesse, isEmpty);
    expect(find.byType(PinFestlegenSeite), findsNothing);
  });

  testWidgets('REQ-001 K13: falscher Code: abgelehnt, verbleibende Versuche '
      'werden genannt', (tester) async {
    await oeffne(tester);
    await tippe(tester, 'code-email', '000000');
    await druecke(tester, 'pruefen-email');
    expect(inMeldung('4'), findsOneWidget);
    expect(find.byType(PinFestlegenSeite), findsNothing);
  });

  testWidgets('REQ-001 K14: nach fünf Fehlversuchen bietet die Seite einen '
      'neuen Code an', (tester) async {
    api.bestaetigeAntworten = [
      const ApiFehler(
        'code_ungueltig',
        details: {'kanal': 'email', 'grund': 'zu_viele_versuche'},
      ),
    ];
    await oeffne(tester);
    await tippe(tester, 'code-email', '123456');
    await druecke(tester, 'pruefen-email');
    expect(find.textContaining('Neuen Code anfordern'), findsWidgets);
    await druecke(tester, 'neuer-code-email');
    expect(api.aufrufe, contains('neuerCode:email'));
  });

  testWidgets('REQ-001 K15: abgelaufener Code: neuer Code wird angeboten', (
    tester,
  ) async {
    api.bestaetigeAntworten = [
      const ApiFehler(
        'code_ungueltig',
        details: {'kanal': 'sms', 'grund': 'abgelaufen'},
      ),
    ];
    await oeffne(tester);
    await tippe(tester, 'code-sms', '123456');
    await druecke(tester, 'pruefen-sms');
    expect(find.textContaining('Neuen Code anfordern'), findsWidgets);
    await druecke(tester, 'neuer-code-sms');
    expect(api.aufrufe, contains('neuerCode:sms'));
  });

  testWidgets('REQ-001 K17: neuer Code zu früh: verbleibende Sekunden', (
    tester,
  ) async {
    api.neuerCodeAntworten = [
      ApiFehler(
        'warten',
        details: {
          'kanal': 'email',
          'grund': 'frist',
          'wartenBis': testJetzt
              .add(const Duration(seconds: 37))
              .toIso8601String(),
        },
      ),
    ];
    await oeffne(tester);
    await druecke(tester, 'neuer-code-email');
    expect(inMeldung('37'), findsOneWidget);
  });

  testWidgets('REQ-001 K18, K31: Limit: Uhrzeit, ab der es wieder geht', (
    tester,
  ) async {
    api.neuerCodeAntworten = [
      ApiFehler(
        'warten',
        details: {
          'kanal': 'sms',
          'grund': 'limit',
          'wartenBis': DateTime(2026, 12, 11, 11, 7).toUtc().toIso8601String(),
        },
      ),
    ];
    await oeffne(tester);
    await druecke(tester, 'neuer-code-sms');
    expect(inMeldung('11:07'), findsOneWidget);
  });

  testWidgets('REQ-001 K26: keine Verbindung beim Prüfen: Meldung, Code bleibt '
      'im Feld, erneut versuchen', (tester) async {
    api.bestaetigeAntworten = [const KeineVerbindung()];
    await oeffne(tester);
    await tippe(tester, 'code-email', '123456');
    await druecke(tester, 'pruefen-email');
    expect(inMeldung('Keine Verbindung'), findsOneWidget);
    expect(find.text('123456'), findsOneWidget);
    await druecke(tester, 'erneut');
    expect(api.bestaetigungen, hasLength(2));
    expect(inMeldung('Keine Verbindung'), findsNothing);
  });

  testWidgets('REQ-001 K26: neuer Code nicht versendbar: Meldung, erneuter '
      'Versuch möglich', (tester) async {
    api.neuerCodeAntworten = [
      const ApiFehler('versand_fehlgeschlagen', details: {'kanal': 'email'}),
      const Erfolg<void>(null),
    ];
    await oeffne(tester);
    await druecke(tester, 'neuer-code-email');
    expect(find.byKey(const Key('meldung')), findsOneWidget);
    await druecke(tester, 'neuer-code-email');
    expect(find.byKey(const Key('meldung')), findsNothing);
  });

  testWidgets('REQ-001 K24: Mobilnummer vergeben: Hinweis und Verweis auf die '
      'Anmeldung', (tester) async {
    api.bestaetigeAntworten = [const ApiFehler('mobilnummer_vergeben')];
    await oeffne(tester);
    await tippe(tester, 'code-sms', '123456');
    await druecke(tester, 'pruefen-sms');
    expect(inMeldung('Anmeldung'), findsOneWidget);
    expect(find.byKey(const Key('zur-anmeldung')), findsOneWidget);
    expect(api.abschluesse, isEmpty);
  });

  testWidgets('REQ-001 K25: Konto existiert beim Abschluss: Verweis auf die '
      'Anmeldung', (tester) async {
    api.abschliessenAntworten = [const ApiFehler('konto_existiert')];
    await oeffne(tester);
    await gibCodesEin(tester);
    expect(inMeldung('Anmeldung'), findsOneWidget);
    expect(find.byKey(const Key('zur-anmeldung')), findsOneWidget);
  });

  testWidgets('REQ-001 K30: veraltete Fassung beim Abschluss: aktuelle '
      'Fassung, erneute Zustimmung, dann wird mit den neuen Versionen '
      'abgeschlossen', (tester) async {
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
    await oeffne(tester);
    await gibCodesEin(tester);
    expect(find.byType(ZustimmungErneuernSeite), findsOneWidget);
    await druecke(tester, 'zustimmungNutzungsbedingungen');
    await druecke(tester, 'zustimmungDatenschutz');
    await druecke(tester, 'weiter');
    expect(api.abschluesse, hasLength(2));
    expect(api.abschluesse.last?.nutzungsbedingungen, 'NB-2');
    expect(find.byType(PinFestlegenSeite), findsOneWidget);
  });

  testWidgets('REQ-001 K27: Vorgang unbekannt (24 Stunden vorbei): Meldung, '
      'Registrierung neu starten', (tester) async {
    api.bestaetigeAntworten = [const ApiFehler('vorgang_unbekannt')];
    await oeffne(tester);
    await tippe(tester, 'code-email', '123456');
    await druecke(tester, 'pruefen-email');
    expect(find.byKey(const Key('meldung')), findsOneWidget);
    expect(find.byKey(const Key('neu-starten')), findsOneWidget);
  });
}
