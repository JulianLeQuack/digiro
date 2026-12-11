import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/zustimmung_erneuern_seite.dart';
import 'package:flutter_test/flutter_test.dart';

import 'seiten_hilfen.dart';

const _aktuell = Rechtstexte(
  nutzungsbedingungen: Rechtstext(
    version: 'NB-2',
    url: 'https://digiro.example/nutzungsbedingungen',
  ),
  datenschutz: Rechtstext(
    version: 'DS-5',
    url: 'https://digiro.example/datenschutz',
  ),
);

void main() {
  testWidgets('REQ-001 K30: zeigt die aktuellen Fassungen und liefert nach '
      'beiden Häkchen die Versionen', (tester) async {
    Versionen? erhalten;
    await zeige(
      tester,
      ZustimmungErneuernSeite(
        aktuell: _aktuell,
        onZugestimmt: (v) => erhalten = v,
      ),
    );
    expect(find.textContaining('NB-2'), findsWidgets);
    expect(find.textContaining('DS-5'), findsWidgets);

    await druecke(tester, 'zustimmungNutzungsbedingungen');
    await druecke(tester, 'zustimmungDatenschutz');
    await druecke(tester, 'weiter');
    expect(erhalten?.nutzungsbedingungen, 'NB-2');
    expect(erhalten?.datenschutz, 'DS-5');
  });

  for (final fehlt in [
    'zustimmungNutzungsbedingungen',
    'zustimmungDatenschutz',
  ]) {
    testWidgets('REQ-001 K30: ohne Zustimmung "$fehlt" geht es nicht weiter', (
      tester,
    ) async {
      Versionen? erhalten;
      await zeige(
        tester,
        ZustimmungErneuernSeite(
          aktuell: _aktuell,
          onZugestimmt: (v) => erhalten = v,
        ),
      );
      for (final k in [
        'zustimmungNutzungsbedingungen',
        'zustimmungDatenschutz',
      ]) {
        if (k != fehlt) await druecke(tester, k);
      }
      await druecke(tester, 'weiter');
      expect(erhalten, isNull);
      expect(fehlerVon(fehlt), findsOneWidget);
    });
  }
}
