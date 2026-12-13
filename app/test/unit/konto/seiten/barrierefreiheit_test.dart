// Barrierefreiheit aller neuen Seiten (Artikel 14, WCAG 2.1 AA): Semantik-
// Richtlinien und 200 % Schrift ohne Überlauf.
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/anmelden_seite.dart';
import 'package:digiro/src/konto/seiten/codes_seite.dart';
import 'package:digiro/src/konto/seiten/einstellungen_seite.dart';
import 'package:digiro/src/konto/seiten/entsperren_seite.dart';
import 'package:digiro/src/konto/seiten/geraet_verloren_seite.dart';
import 'package:digiro/src/konto/seiten/pin_festlegen_seite.dart';
import 'package:digiro/src/konto/seiten/registrierung_seite.dart';
import 'package:digiro/src/konto/seiten/start_seite.dart';
import 'package:digiro/src/konto/seiten/willkommen_seite.dart';
import 'package:digiro/src/konto/seiten/zustimmung_erneuern_seite.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../hilfen.dart';
import 'seiten_hilfen.dart';

/// Eine Seite samt den Schlüsseln ihrer Eingabefelder und Knöpfe.
class _Fall {
  new(this.name, this.baue, this.bedienelemente, {this.konto = false});

  final String name;
  final Future<Widget> Function(FakeKontoApi api) baue;
  final List<String> bedienelemente;
  final bool konto;
}

final _faelle = <_Fall>[
  _Fall(
    'Willkommen',
    (api) async => WillkommenSeite(api: api, sitzung: await startSitzung(api)),
    ['registrieren', 'anmelden'],
  ),
  _Fall(
    'Registrierung',
    (api) async =>
        RegistrierungSeite(api: api, sitzung: await startSitzung(api)),
    [
      'vorname',
      'nachname',
      'email',
      'mobilnummer',
      'volljaehrig',
      'zustimmungNutzungsbedingungen',
      'zustimmungDatenschutz',
      'weiter',
    ],
  ),
  _Fall(
    'Codes',
    (api) async => CodesSeite(
      api: api,
      sitzung: await startSitzung(api),
      vorgangId: 'v-1',
      zugestimmt: const Versionen(
        nutzungsbedingungen: 'NB-1',
        datenschutz: 'DS-1',
      ),
    ),
    [
      'code-email',
      'code-sms',
      'pruefen-email',
      'pruefen-sms',
      'neuer-code-email',
      'neuer-code-sms',
    ],
  ),
  _Fall(
    'PIN festlegen',
    (api) async => PinFestlegenSeite(
      sitzung: await startSitzung(api),
      bindung: const Bindung(geraeteToken: 't', konto: testKonto),
    ),
    ['pin', 'weiter'],
  ),
  _Fall(
    'Zustimmung erneuern',
    (api) async => ZustimmungErneuernSeite(
      aktuell: const Rechtstexte(
        nutzungsbedingungen: Rechtstext(
          version: 'NB-2',
          url: 'https://x.example/n',
        ),
        datenschutz: Rechtstext(version: 'DS-1', url: 'https://x.example/d'),
      ),
      onZugestimmt: (_) {},
    ),
    ['zustimmungNutzungsbedingungen', 'zustimmungDatenschutz', 'weiter'],
  ),
  _Fall(
    'Entsperren',
    (api) async => EntsperrenSeite(sitzung: await startSitzung(api)),
    ['pin', 'entsperren'],
    konto: true,
  ),
  _Fall(
    'Start',
    (api) async => StartSeite(sitzung: await entsperrteSitzung(api)),
    [],
    konto: true,
  ),
  _Fall(
    'Einstellungen',
    (api) async => EinstellungenSeite(sitzung: await entsperrteSitzung(api)),
    ['biometrie', 'abmelden'],
    konto: true,
  ),
  _Fall(
    'Anmelden',
    (api) async => AnmeldenSeite(api: api, sitzung: await startSitzung(api)),
    ['email', 'weiter', 'geraet-verloren'],
  ),
  _Fall('Gerät verloren', (api) async => GeraetVerlorenSeite(api: api), [
    'email',
    'senden',
  ]),
];

void main() {
  for (final f in _faelle) {
    group('Barrierefreiheit ${f.name}', () {
      setUp(() {
        if (f.konto) {
          speicherMitKonto();
        } else {
          FlutterSecureStorage.setMockInitialValues({});
        }
      });

      testWidgets('REQ-001 Artikel 14: Tap-Ziele beschriftet und groß genug, '
          'Kontrast ausreichend', (tester) async {
        final handle = tester.ensureSemantics();
        await zeige(tester, await f.baue(FakeKontoApi()));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });

      testWidgets('REQ-001 Artikel 14: jedes Bedienelement hat eine '
          'Semantik-Beschriftung', (tester) async {
        final handle = tester.ensureSemantics();
        await zeige(tester, await f.baue(FakeKontoApi()));
        for (final k in f.bedienelemente) {
          final finder = find.byKey(Key(k));
          if (finder.evaluate().isEmpty) continue; // erscheint erst später
          final s = tester.getSemantics(finder);
          final text = s.label.isNotEmpty ? s.label : s.tooltip;
          expect(text, isNotEmpty, reason: 'Element "$k" ohne Beschriftung');
        }
        handle.dispose();
      });

      testWidgets('REQ-001 Artikel 14: bei 200 % Schrift bleibt die Seite '
          'bedienbar, ohne Überlauf', (tester) async {
        await zeige(tester, await f.baue(FakeKontoApi()), textSkalierung: 2);
        expect(tester.takeException(), isNull);
        for (final k in f.bedienelemente) {
          final finder = find.byKey(Key(k));
          if (finder.evaluate().isEmpty) continue;
          await tester.ensureVisible(finder); // per Scrollen erreichbar
          expect(tester.takeException(), isNull, reason: k);
        }
      });
    });
  }
}
