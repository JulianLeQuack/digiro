import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/seiten/codes_seite.dart';
import 'package:digiro/src/konto/seiten/registrierung_seite.dart';
import 'package:digiro/src/konto/seiten/zustimmung_erneuern_seite.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../hilfen.dart';
import 'seiten_hilfen.dart';

const _aktuellJson = {
  'nutzungsbedingungen': {
    'version': 'NB-2',
    'url': 'https://digiro.example/nutzungsbedingungen',
  },
  'datenschutz': {
    'version': 'DS-1',
    'url': 'https://digiro.example/datenschutz',
  },
};

void main() {
  late FakeKontoApi api;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    api = FakeKontoApi();
  });

  Future<void> oeffne(WidgetTester tester) async {
    final sitzung = await startSitzung(api);
    await zeige(tester, RegistrierungSeite(api: api, sitzung: sitzung));
  }

  testWidgets('REQ-001 K2: das Formular verweist auf den Namen wie beim '
      'Girokonto', (tester) async {
    await oeffne(tester);
    expect(find.textContaining('wie bei deinem Girokonto'), findsWidgets);
  });

  testWidgets('REQ-001 K1: gültige Angaben starten die Registrierung mit '
      'den zugestimmten Versionen und zeigen die Codes', (tester) async {
    await oeffne(tester);
    await fuelleRegistrierung(tester);
    await druecke(tester, 'weiter');

    final d = api.registrierungen.single;
    expect(d.vorname, 'Anna-Lena');
    expect(d.nachname, "O'Brien");
    expect(d.email, 'anna@example.org');
    expect(d.mobilnummer, '+4915112345678');
    expect(d.volljaehrig, isTrue);
    expect(d.zustimmungNutzungsbedingungen, isTrue);
    expect(d.zustimmungDatenschutz, isTrue);
    expect(d.zugestimmt.nutzungsbedingungen, 'NB-1');
    expect(d.zugestimmt.datenschutz, 'DS-1');
    expect(find.byType(CodesSeite), findsOneWidget);
  });

  testWidgets('REQ-001 K1: die Mobilnummer darf mit führender 0 eingegeben '
      'werden (feste Vorwahl +49)', (tester) async {
    await oeffne(tester);
    await fuelleRegistrierung(tester, mobil: '015112345678');
    await druecke(tester, 'weiter');
    expect(api.registrierungen.single.mobilnummer, '+4915112345678');
  });

  group('Feldfehler ohne API-Aufruf', () {
    Future<void> pruefeFeld(
      WidgetTester tester, {
      required String feld,
      required String wert,
      required Pattern fehlerText,
    }) async {
      await oeffne(tester);
      await fuelleRegistrierung(tester);
      await tippe(tester, feld, wert);
      await druecke(tester, 'weiter');
      expect(fehlerVon(feld, fehlerText), findsOneWidget, reason: feld);
      expect(api.registrierungen, isEmpty);
      expect(find.byType(CodesSeite), findsNothing);
    }

    testWidgets('REQ-001 K10: leerer Vorname', (tester) async {
      await pruefeFeld(tester, feld: 'vorname', wert: '', fehlerText: '');
    });

    testWidgets('REQ-001 K10: Nachname nur aus Leerzeichen', (tester) async {
      await pruefeFeld(tester, feld: 'nachname', wert: '   ', fehlerText: '');
    });

    testWidgets('REQ-001 K28: 101 Codepoints sind zu lang, 100 nicht', (
      tester,
    ) async {
      await pruefeFeld(
        tester,
        feld: 'vorname',
        wert: String.fromCharCode(0x20000) * 101,
        fehlerText: 'höchstens 100 Zeichen',
      );
    });

    testWidgets('REQ-001 K28: Ziffern im Namen', (tester) async {
      await pruefeFeld(
        tester,
        feld: 'nachname',
        wert: 'Meier2',
        fehlerText:
            'nur Buchstaben, Akzente, Bindestriche, Apostrophe und '
            'Leerzeichen',
      );
    });

    testWidgets('REQ-001 K8: ungültige E-Mail-Adresse', (tester) async {
      await pruefeFeld(
        tester,
        feld: 'email',
        wert: 'anna.example.org',
        fehlerText: '',
      );
    });

    testWidgets('REQ-001 K8: ungültige Mobilnummer', (tester) async {
      await pruefeFeld(tester, feld: 'mobilnummer', wert: '12', fehlerText: '');
    });

    testWidgets('REQ-001 K9: keine deutsche Mobilfunknummer', (tester) async {
      await pruefeFeld(
        tester,
        feld: 'mobilnummer',
        wert: '3012345678',
        fehlerText: 'Mobilfunk',
      );
    });
  });

  group('Pflicht-Häkchen', () {
    for (final k in [
      'volljaehrig',
      'zustimmungNutzungsbedingungen',
      'zustimmungDatenschutz',
    ]) {
      testWidgets('REQ-001 K11, K12: ohne Häkchen "$k" geht es nicht weiter', (
        tester,
      ) async {
        await oeffne(tester);
        await fuelleRegistrierung(tester);
        await druecke(tester, k); // wieder abwählen
        await druecke(tester, 'weiter');
        expect(fehlerVon(k), findsOneWidget);
        expect(api.registrierungen, isEmpty);
      });
    }
  });

  testWidgets('REQ-001 K26: Rechtstexte nicht ladbar: Meldung, Registrierung '
      'erst mit geladenen Fassungen, erneut versuchen', (tester) async {
    api.rechtstexteAntwort = const KeineVerbindung();
    await oeffne(tester);
    expect(inMeldung('Keine Verbindung'), findsOneWidget);
    await fuelleRegistrierung(tester);
    await druecke(tester, 'weiter');
    expect(api.registrierungen, isEmpty);

    api.rechtstexteAntwort = FakeKontoApi().rechtstexteAntwort;
    await druecke(tester, 'erneut');
    expect(inMeldung('Keine Verbindung'), findsNothing);
    await druecke(tester, 'weiter');
    expect(api.registrierungen, hasLength(1));
  });

  testWidgets('REQ-001 K26: keine Verbindung beim Start: Meldung, Eingaben '
      'bleiben, erneuter Versuch klappt', (tester) async {
    api.registrierenAntwort = const KeineVerbindung();
    await oeffne(tester);
    await fuelleRegistrierung(tester);
    await druecke(tester, 'weiter');
    expect(inMeldung('Keine Verbindung'), findsOneWidget);
    expect(find.text('Anna-Lena'), findsOneWidget);
    expect(find.text('anna@example.org'), findsOneWidget);
    expect(find.byType(CodesSeite), findsNothing);

    api.registrierenAntwort = const Erfolg('vorgang-1');
    await druecke(tester, 'erneut');
    expect(api.registrierungen, hasLength(2));
    expect(find.byType(CodesSeite), findsOneWidget);
  });

  testWidgets('REQ-001 K26: Code nicht versendbar: eigene Meldung, Eingaben '
      'bleiben', (tester) async {
    api.registrierenAntwort = const ApiFehler(
      'versand_fehlgeschlagen',
      details: {'kanal': 'email', 'vorgangId': 'v-9'},
    );
    await oeffne(tester);
    await fuelleRegistrierung(tester);
    await druecke(tester, 'weiter');
    expect(inMeldung('Keine Verbindung'), findsNothing);
    expect(find.byKey(const Key('meldung')), findsOneWidget);
    expect(find.text('anna@example.org'), findsOneWidget);
    expect(find.byKey(const Key('erneut')), findsOneWidget);
  });

  testWidgets('REQ-001 K31: Wartezeit nach Frist zeigt Sekunden, nach Limit '
      'die Uhrzeit', (tester) async {
    api.registrierenAntwort = ApiFehler(
      'warten',
      details: {
        'kanal': 'sms',
        'grund': 'frist',
        'wartenBis': testJetzt
            .add(const Duration(seconds: 42))
            .toIso8601String(),
      },
    );
    await oeffne(tester);
    await fuelleRegistrierung(tester);
    await druecke(tester, 'weiter');
    expect(inMeldung('42'), findsOneWidget);

    api.registrierenAntwort = ApiFehler(
      'warten',
      details: {
        'kanal': 'email',
        'grund': 'limit',
        'wartenBis': DateTime(2026, 12, 11, 11, 7).toUtc().toIso8601String(),
      },
    );
    await druecke(tester, 'erneut');
    expect(inMeldung('11:07'), findsOneWidget);
    expect(api.registrierungen, hasLength(2));
  });

  testWidgets('REQ-001 K8: meldet das Backend ein Feld als ungültig, wird es '
      'markiert', (tester) async {
    api.registrierenAntwort = const ApiFehler(
      'eingabe_ungueltig',
      felder: {'email': 'ungueltig'},
    );
    await oeffne(tester);
    await fuelleRegistrierung(tester);
    await druecke(tester, 'weiter');
    expect(fehlerVon('email'), findsOneWidget);
    expect(find.byType(CodesSeite), findsNothing);
  });

  testWidgets('REQ-001 K30: veraltete Fassung beim Start: aktuelle Fassung '
      'anzeigen, erneut zustimmen, dann Start mit den neuen Versionen', (
    tester,
  ) async {
    api.registrierenAntwort = const ApiFehler(
      'zustimmung_veraltet',
      details: {'aktuell': _aktuellJson},
    );
    await oeffne(tester);
    await fuelleRegistrierung(tester);
    await druecke(tester, 'weiter');
    expect(find.byType(ZustimmungErneuernSeite), findsOneWidget);
    expect(find.textContaining('NB-2'), findsWidgets);

    api.registrierenAntwort = const Erfolg('vorgang-1');
    await druecke(tester, 'zustimmungNutzungsbedingungen');
    await druecke(tester, 'zustimmungDatenschutz');
    await druecke(tester, 'weiter');
    expect(api.registrierungen, hasLength(2));
    expect(api.registrierungen.last.zugestimmt.nutzungsbedingungen, 'NB-2');
    expect(find.byType(CodesSeite), findsOneWidget);
  });
}
