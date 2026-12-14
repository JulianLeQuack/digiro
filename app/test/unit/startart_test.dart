// REQ-020 K1 bis K5: Wahl der Startart aus den Build-Schaltern
// (design.md, "Build-Schalter und Start"), Beispiele und Eigenschaft E3.
import 'package:digiro/src/demo/demo_konto_api.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/http_konto_api.dart';
import 'package:digiro/src/startart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiri_check/kiri_check.dart';

const _https = 'https://api.digiro.example';

Matcher _verweigert(Matcher grund) =>
    throwsA(isA<StateError>().having((e) => e.message, 'message', grund));

/// Modell der Tabelle "Build-Schalter und Start".
String _erwartet(String demo, String apiUrl) {
  if (demo == 'true') return apiUrl.isEmpty ? 'demo' : 'fehler';
  if (demo.isNotEmpty && demo != 'false') return 'fehler';
  final url = Uri.tryParse(apiUrl);
  return url != null && url.scheme == 'https' && url.host.isNotEmpty
      ? 'backend'
      : 'fehler';
}

void main() {
  test('REQ-020 K1: ohne Demo-Schalter und mit https-Adresse: Backend', () {
    for (final demo in ['', 'false']) {
      final s = startartBestimmen(demo: demo, apiUrl: _https);
      expect(s, isA<BackendStart>(), reason: demo);
      expect((s as BackendStart).url, Uri.parse(_https));
    }
  });

  test('REQ-020 K2: Demo-Schalter ohne Adresse: Demo', () {
    expect(startartBestimmen(demo: 'true', apiUrl: ''), isA<DemoStart>());
  });

  test('REQ-020 K3: ohne Demo und ohne gültige https-Adresse: kein Start', () {
    for (final url in ['', 'http://api.digiro.example', 'https://', 'x']) {
      expect(
        () => startartBestimmen(demo: '', apiUrl: url),
        _verweigert(contains('DIGIRO_API_URL')),
        reason: url,
      );
      expect(
        () => startartBestimmen(demo: 'false', apiUrl: url),
        throwsStateError,
        reason: url,
      );
    }
  });

  test('REQ-020 K4: Demo-Schalter und Adresse zugleich: kein Start, Grund '
      'ohne die Adresse', () {
    for (final url in [_https, 'http://geheim.example', ' ']) {
      expect(
        () => startartBestimmen(demo: 'true', apiUrl: url),
        _verweigert(
          allOf(contains('schließen sich aus'), isNot(contains('example'))),
        ),
        reason: url,
      );
    }
  });

  test('REQ-020 K5: ungültiger Wert des Demo-Schalters: kein Start', () {
    for (final demo in ['TRUE', 'True', '1', 'ja', 'yes', ' true', 'on']) {
      for (final url in ['', _https]) {
        expect(
          () => startartBestimmen(demo: demo, apiUrl: url),
          _verweigert(contains('true oder false')),
          reason: '$demo/$url',
        );
      }
    }
  });

  property('REQ-020 K1-K5: Eigenschaft E3: Startart eindeutig für jedes '
      'Paar aus Schalter und Adresse', () {
    final demos = oneOf([
      constantFrom(['', 'true', 'false', 'TRUE', '1', 'ja', ' ']),
      string(maxLength: 8),
    ]);
    final urls = oneOf([
      constantFrom([
        '',
        ' ',
        _https,
        'https://',
        'http://api.digiro.example',
        'https://127.0.0.1:8443/v1',
        'ftp://x.example',
      ]),
      string(maxLength: 30),
    ]);
    forAll(combine2(demos, urls), (p) {
      final demo = p.$1 as String;
      final url = p.$2 as String;
      final grund = '"$demo" "$url"';
      Object? start() => startartBestimmen(demo: demo, apiUrl: url);
      switch (_erwartet(demo, url)) {
        case 'demo':
          expect(start(), isA<DemoStart>(), reason: grund);
        case 'backend':
          expect(start(), isA<BackendStart>(), reason: grund);
        default:
          expect(start, throwsStateError, reason: grund);
      }
    }, maxExamples: 500);
  });

  test('REQ-020 K2, K12, K25: Demo nutzt DemoKontoApi und den eigenen '
      'Speicherbereich', () {
    const start = DemoStart();
    expect(plattformSpeicherFuer(start), same(demoPlattformSpeicher));
    expect(apiFuer(start, Geraetespeicher()), isA<DemoKontoApi>());
  });

  test('REQ-020 K1: Backend nutzt HttpKontoApi und den Standardspeicher', () {
    final start = BackendStart(Uri.parse(_https));
    expect(plattformSpeicherFuer(start), isNull);
    expect(apiFuer(start, Geraetespeicher()), isA<HttpKontoApi>());
  });
}
