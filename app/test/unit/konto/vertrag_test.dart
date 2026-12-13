// App-Vertragstest (ADR 0006): HttpKontoApi gegen einen lokalen HttpServer mit
// den Beispielen aus vertraege/konto.json. Das Backend prüft dieselben
// Beispiele (KontoVertragTest).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/http_konto_api.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter_test/flutter_test.dart';

const _vorgangId = '7b1e8c1e-0f43-4e57-9b3f-2f6f4d8a9c11';
const _token = 'tok-vertrag-1';

Map<String, Object?> _beispiele() {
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

class _Beispiel {
  new(Map<String, Object?> j)
    : name = j['name']! as String,
      req = (j['req']! as List<Object?>).first! as String,
      methode = (j['anfrage']! as Map<String, Object?>)['methode']! as String,
      pfad = (j['anfrage']! as Map<String, Object?>)['pfad']! as String,
      body = (j['anfrage']! as Map<String, Object?>)['body'],
      mitToken = (j['anfrage']! as Map<String, Object?>)['token'] == true,
      status = (j['antwort']! as Map<String, Object?>)['status']! as int,
      antwort = (j['antwort']! as Map<String, Object?>)['body'];

  final String name;
  final String req;
  final String methode;
  final String pfad;
  final Object? body;
  final bool mitToken;
  final int status;
  final Object? antwort;

  String get echterPfad => pfad.replaceAll('{vorgangId}', _vorgangId);
}

class _Aufgezeichnet {
  new(this.methode, this.pfad, this.token, this.body);

  final String methode;
  final String pfad;
  final String? token;
  final String body;
}

/// Server, der auf jede Anfrage die Antwort des Beispiels gibt.
class _TestServer {
  new _(this.server);

  static Future<_TestServer> starten() async {
    final s = _TestServer._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    unawaited(s._bedienen());
    return s;
  }

  final HttpServer server;
  _Beispiel? aktuell;
  final List<_Aufgezeichnet> anfragen = [];
  Duration verzoegerung = Duration.zero;

  Uri get url => Uri.parse('http://127.0.0.1:${server.port}');

  Future<void> _bedienen() async {
    await for (final r in server) {
      final body = await utf8.decoder.bind(r).join();
      anfragen.add(
        _Aufgezeichnet(
          r.method,
          r.uri.path,
          r.headers.value(HttpHeaders.authorizationHeader),
          body,
        ),
      );
      if (verzoegerung > Duration.zero) {
        await Future<void>.delayed(verzoegerung);
      }
      final b = aktuell!;
      r.response.statusCode = b.status;
      if (b.antwort != null) {
        r.response.headers.contentType = ContentType.json;
        r.response.write(jsonEncode(b.antwort));
      }
      await r.response.close();
    }
  }
}

Registrierungsdaten _registrierung(Map<String, Object?> b) =>
    Registrierungsdaten(
      vorname: b['vorname']! as String,
      nachname: b['nachname']! as String,
      email: b['email']! as String,
      mobilnummer: b['mobilnummer']! as String,
      volljaehrig: b['volljaehrig']! as bool,
      zustimmungNutzungsbedingungen:
          b['zustimmungNutzungsbedingungen']! as bool,
      zustimmungDatenschutz: b['zustimmungDatenschutz']! as bool,
      zugestimmt: Versionen(
        nutzungsbedingungen: b['nutzungsbedingungenVersion']! as String,
        datenschutz: b['datenschutzVersion']! as String,
      ),
    );

/// Ruft die Methode von HttpKontoApi auf, die zum Beispiel gehört.
Future<Ergebnis<Object?>> _aufruf(HttpKontoApi api, _Beispiel b) {
  final body = b.body is Map<String, Object?>
      ? b.body! as Map<String, Object?>
      : <String, Object?>{};
  final n = b.name;
  if (n.startsWith('rechtstexte')) {
    return api.rechtstexte();
  }
  if (n.startsWith('registrierung')) {
    return api.registrieren(_registrierung(body));
  }
  if (n.startsWith('anmeldung')) return api.anmelden(body['email']! as String);
  if (n.startsWith('code_neu')) {
    return api.neuerCode(
      _vorgangId,
      Kanal.values.byName(body['kanal']! as String),
    );
  }
  if (n.startsWith('bestaetigung')) {
    return api.bestaetige(
      _vorgangId,
      Kanal.values.byName(body['kanal']! as String),
      body['code']! as String,
    );
  }
  if (n.startsWith('abschluss')) {
    final nb = body['nutzungsbedingungenVersion'] as String?;
    return api.abschliessen(
      _vorgangId,
      zugestimmt: nb == null
          ? null
          : Versionen(
              nutzungsbedingungen: nb,
              datenschutz: body['datenschutzVersion']! as String,
            ),
    );
  }
  if (n.startsWith('konto')) return api.konto(_token);
  if (n.startsWith('geraet_abmelden')) return api.abmelden(_token);
  if (n.startsWith('geraet_sperre')) return api.selbstSperren(_token);
  if (n.startsWith('sperrlink')) {
    return api.sperrLinkAnfordern(body['email']! as String);
  }
  fail('Kein Aufruf für das Beispiel $n');
}

void _pruefeErgebnis(_Beispiel b, Ergebnis<Object?> e) {
  final a = b.antwort;
  if (b.status == 401) {
    expect(e, isA<NichtGebunden<Object?>>(), reason: b.name);
    return;
  }
  if (b.status >= 400) {
    expect(e, isA<ApiFehler<Object?>>(), reason: '${b.name}: $e');
    final f = e as ApiFehler<Object?>;
    final m = a! as Map<String, Object?>;
    expect(f.code, m['fehler'], reason: b.name);
    if (m['felder'] != null) {
      expect(f.felder, m['felder'], reason: b.name);
    }
    for (final k in ['kanal', 'grund', 'vorgangId', 'verbleibendeVersuche']) {
      if (m[k] != null) expect(f.details[k], m[k], reason: '${b.name}/$k');
    }
    if (m['wartenBis'] != null) {
      expect(
        DateTime.parse('${f.details['wartenBis']}'),
        DateTime.parse(m['wartenBis']! as String),
        reason: b.name,
      );
    }
    if (m['aktuell'] != null) {
      expect(f.details['aktuell'], isNotNull, reason: b.name);
    }
    return;
  }
  expect(e, isA<Erfolg<Object?>>(), reason: '${b.name}: $e');
  final wert = (e as Erfolg<Object?>).wert;
  final m = a is Map<String, Object?> ? a : null;
  switch (b.name) {
    case 'rechtstexte_ok':
      final r = wert! as Rechtstexte;
      final nb = m!['nutzungsbedingungen']! as Map<String, Object?>;
      final ds = m['datenschutz']! as Map<String, Object?>;
      expect(r.nutzungsbedingungen.version, nb['version']);
      expect(r.nutzungsbedingungen.url, nb['url']);
      expect(r.datenschutz.version, ds['version']);
      expect(r.datenschutz.url, ds['url']);
    case 'registrierung_ok' || 'anmeldung_ok':
      expect(wert, m!['vorgangId']);
    case 'bestaetigung_ok':
      final r = wert! as Bestaetigt;
      expect(r.emailBestaetigt, m!['emailBestaetigt']);
      expect(r.smsBestaetigt, m['smsBestaetigt']);
    case 'abschluss_registrierung_ok' || 'abschluss_anmeldung_ok':
      final r = wert! as Bindung;
      final k = m!['konto']! as Map<String, Object?>;
      expect(r.geraeteToken, m['geraeteToken']);
      expect(r.konto.vorname, k['vorname']);
      expect(r.konto.nachname, k['nachname']);
      expect(r.konto.email, k['email']);
      expect(r.konto.mobilnummer, k['mobilnummer']);
    case 'konto_ok':
      final r = wert! as Kontodaten;
      expect(r.vorname, m!['vorname']);
      expect(r.email, m['email']);
      expect(r.mobilnummer, m['mobilnummer']);
    default:
      expect(wert, isNull, reason: b.name);
  }
}

void main() {
  final beispiele = [
    for (final j in _beispiele()['beispiele']! as List<Object?>)
      _Beispiel(j! as Map<String, Object?>),
  ];
  late _TestServer server;
  late HttpKontoApi api;

  setUp(() async {
    server = await _TestServer.starten();
    api = HttpKontoApi(server.url);
  });

  tearDown(() => server.server.close(force: true));

  for (final b in beispiele) {
    test('${b.req}: Vertrag ${b.name}: sendet die Beispiel-Anfrage und liest '
        'die Antwort ${b.status} richtig', () async {
      server.aktuell = b;
      final e = await _aufruf(api, b);

      expect(server.anfragen, hasLength(1), reason: 'genau eine Anfrage');
      final a = server.anfragen.single;
      expect(a.methode, b.methode);
      expect(a.pfad, b.echterPfad);
      expect(a.token, b.mitToken ? 'Bearer $_token' : isNull);
      if (b.body != null) {
        expect(jsonDecode(a.body), b.body, reason: 'Anfrage-Body');
      } else {
        expect(a.body, isEmpty);
      }
      _pruefeErgebnis(b, e);
    });
  }

  test(
    'REQ-001 K26: keine Verbindung (SocketException) ist KeineVerbindung',
    () async {
      final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final url = Uri.parse('http://127.0.0.1:${s.port}');
      await s.close(force: true);
      final e = await HttpKontoApi(url).rechtstexte();
      expect(e, isA<KeineVerbindung<Rechtstexte>>());
    },
  );

  test('REQ-001 K26: keine Verbindung gilt für jede Methode', () async {
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final url = Uri.parse('http://127.0.0.1:${s.port}');
    await s.close(force: true);
    final kaputt = HttpKontoApi(url);
    expect(
      await kaputt.anmelden('a@example.org'),
      isA<KeineVerbindung<String>>(),
    );
    expect(await kaputt.konto(_token), isA<KeineVerbindung<Kontodaten>>());
    expect(await kaputt.abmelden(_token), isA<KeineVerbindung<void>>());
    expect(await kaputt.selbstSperren(_token), isA<KeineVerbindung<void>>());
    expect(
      await kaputt.sperrLinkAnfordern('a@example.org'),
      isA<KeineVerbindung<void>>(),
    );
  });

  test('REQ-019 K10: Zeitüberschreitung ist KeineVerbindung', () async {
    server
      ..aktuell = beispiele.firstWhere((b) => b.name == 'anmeldung_ok')
      ..verzoegerung = const Duration(seconds: 30);
    final e = await api.anmelden('anna@example.org');
    expect(e, isA<KeineVerbindung<String>>());
  }, timeout: const Timeout(Duration(seconds: 25)));

  test('REQ-003 K12: 503 vom Backend ist ein ApiFehler und nie NichtGebunden '
      '(sonst würde die App alle Daten löschen)', () async {
    server.aktuell = _Beispiel({
      'name': 'konto_nicht_verfuegbar',
      'req': ['REQ-003'],
      'anfrage': {'methode': 'GET', 'pfad': '/v1/konto', 'token': true},
      'antwort': {
        'status': 503,
        'body': {'fehler': 'nicht_verfuegbar'},
      },
    });
    final e = await api.konto(_token);
    expect(e, isA<ApiFehler<Kontodaten>>());
    expect((e as ApiFehler<Kontodaten>).code, 'nicht_verfuegbar');
  });

  test(
    'REQ-003 K14: sperrLinkAnfordern ohne Verbindung ist KeineVerbindung',
    () async {
      final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final url = Uri.parse('http://127.0.0.1:${s.port}');
      await s.close(force: true);
      expect(
        await HttpKontoApi(url).sperrLinkAnfordern('a@example.org'),
        isA<KeineVerbindung<void>>(),
      );
    },
  );
}
