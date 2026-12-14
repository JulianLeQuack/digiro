// REQ-020 T1: Jede Fehlerantwort der Demo nutzt Fehlercodes, Detailschlüssel
// und Feldgründe aus vertraege/konto.json (ADR 0006), damit die Seiten sie
// genauso anzeigen wie die Antworten des Backends.
import 'dart:convert';
import 'dart:io';

import 'package:digiro/src/demo/demo_konto_api.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter_test/flutter_test.dart';

import 'demo_hilfen.dart';

Map<String, Object?> _vertrag() {
  var d = Directory.current;
  while (true) {
    final f = File('${d.path}/vertraege/konto.json');
    if (f.existsSync()) {
      return jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
    }
    if (d.parent.path == d.path) fail('vertraege/konto.json nicht gefunden');
    d = d.parent;
  }
}

void main() {
  final codes = <String>{};
  final details = <String>{};
  final gruende = <String>{};
  for (final b in _vertrag()['beispiele']! as List<Object?>) {
    final body =
        ((b! as Map<String, Object?>)['antwort']!
            as Map<String, Object?>)['body'];
    if (body is Map<String, Object?> && body['fehler'] is String) {
      codes.add(body['fehler']! as String);
      details.addAll(body.keys.where((k) => k != 'fehler' && k != 'felder'));
      if (body['grund'] is String) gruende.add(body['grund']! as String);
    }
  }
  // Feldnamen der Anfrage und Gründe der Eingabeprüfung (Backend
  // `EingabeGrund`, design.md von konto, "Eingaberegeln").
  const felder = {
    'vorname',
    'nachname',
    'email',
    'mobilnummer',
    'volljaehrig',
    'zustimmungNutzungsbedingungen',
    'zustimmungDatenschutz',
  };
  const feldGruende = {
    'leer',
    'ungueltig',
    'nicht_unterstuetzt',
    'zu_lang',
    'fehlt',
  };

  void pruefe(String fall, Ergebnis<Object?> e) {
    expect(e, isA<ApiFehler<Object?>>(), reason: fall);
    final f = e as ApiFehler<Object?>;
    expect(codes, contains(f.code), reason: fall);
    expect(details, containsAll(f.details.keys), reason: fall);
    if (f.details['grund'] case final String g) {
      expect(gruende, contains(g), reason: fall);
    }
    if (f.details['kanal'] case final String k) {
      expect(Kanal.values.map((k) => k.name), contains(k), reason: fall);
    }
    expect(felder, containsAll(f.felder.keys), reason: fall);
    expect(feldGruende, containsAll(f.felder.values.toSet()), reason: fall);
  }

  test('REQ-020 K14, K15, K17: Fehlerantworten der Demo entsprechen dem '
      'Vertrag', () async {
    final api = neueDemo();
    final id = await neuerVorgang(api);
    pruefe('code_falsch', await api.bestaetige(id, Kanal.email, '1'));
    for (var i = 0; i < 4; i++) {
      await api.bestaetige(id, Kanal.email, '1');
    }
    pruefe('zu_viele', await api.bestaetige(id, Kanal.email, '123456'));
    pruefe('nicht_bestaetigt', await api.abschliessen(id));
    pruefe('unbekannt', await api.bestaetige('?', Kanal.sms, '123456'));
    pruefe('unbekannt_neu', await api.neuerCode('?', Kanal.sms));
    pruefe('unbekannt_abschluss', await api.abschliessen('?'));
    pruefe('anmelden', await api.anmelden(''));
    pruefe('sperrlink', await api.sperrLinkAnfordern(''));
    pruefe(
      'registrierung',
      await api.registrieren(
        const Registrierungsdaten(
          vorname: '',
          nachname: '',
          email: '',
          mobilnummer: '',
          volljaehrig: false,
          zustimmungNutzungsbedingungen: false,
          zustimmungDatenschutz: false,
          zugestimmt: Versionen(nutzungsbedingungen: '', datenschutz: ''),
        ),
      ),
    );
    expect(DemoKontoApi.code, '123456');
  });
}
