import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';

/// [KontoApi] über `dart:io` `HttpClient`; Basis-URL per `DIGIRO_API_URL`.
class HttpKontoApi implements KontoApi {
  /// Erstellt den Client für die Basis-URL [basisUrl].
  new(this.basisUrl);

  /// Basis-URL des Backends.
  final Uri basisUrl;

  /// Zeitgrenze je Anfrage, über der Mindestantwortzeit des Backends
  /// (design.md, App-intern).
  static const Duration zeitgrenze = Duration(seconds: 10);

  @override
  Future<Ergebnis<Rechtstexte>> rechtstexte() => _senden(
    'GET',
    '/v1/rechtstexte',
    lese: (j) => _rechtstexte(_objekt(j)),
  );

  @override
  Future<Ergebnis<String>> registrieren(Registrierungsdaten d) => _senden(
    'POST',
    '/v1/registrierungen',
    body: {
      'vorname': d.vorname,
      'nachname': d.nachname,
      'email': d.email,
      'mobilnummer': d.mobilnummer,
      'volljaehrig': d.volljaehrig,
      'zustimmungNutzungsbedingungen': d.zustimmungNutzungsbedingungen,
      'zustimmungDatenschutz': d.zustimmungDatenschutz,
      'nutzungsbedingungenVersion': d.zugestimmt.nutzungsbedingungen,
      'datenschutzVersion': d.zugestimmt.datenschutz,
    },
    lese: (j) => _text(_objekt(j), 'vorgangId'),
  );

  @override
  Future<Ergebnis<String>> anmelden(String email) => _senden(
    'POST',
    '/v1/anmeldungen',
    body: {'email': email},
    lese: (j) => _text(_objekt(j), 'vorgangId'),
  );

  @override
  Future<Ergebnis<void>> neuerCode(String vorgangId, Kanal k) => _senden(
    'POST',
    '/v1/vorgaenge/${Uri.encodeComponent(vorgangId)}/codes',
    body: {'kanal': k.name},
    lese: (_) {},
  );

  @override
  Future<Ergebnis<Bestaetigt>> bestaetige(
    String vorgangId,
    Kanal k,
    String code,
  ) => _senden(
    'POST',
    '/v1/vorgaenge/${Uri.encodeComponent(vorgangId)}/bestaetigungen',
    body: {'kanal': k.name, 'code': code},
    lese: (j) {
      final m = _objekt(j);
      return Bestaetigt(
        emailBestaetigt: _wahrheit(m, 'emailBestaetigt'),
        smsBestaetigt: _wahrheit(m, 'smsBestaetigt'),
      );
    },
  );

  @override
  Future<Ergebnis<Bindung>> abschliessen(
    String vorgangId, {
    Versionen? zugestimmt,
  }) => _senden(
    'POST',
    '/v1/vorgaenge/${Uri.encodeComponent(vorgangId)}/abschluss',
    body: {
      if (zugestimmt != null) ...{
        'nutzungsbedingungenVersion': zugestimmt.nutzungsbedingungen,
        'datenschutzVersion': zugestimmt.datenschutz,
      },
    },
    lese: (j) {
      final m = _objekt(j);
      return Bindung(
        geraeteToken: _text(m, 'geraeteToken'),
        konto: _kontodaten(_objekt(m['konto'])),
      );
    },
  );

  @override
  Future<Ergebnis<Kontodaten>> konto(String token) => _senden(
    'GET',
    '/v1/konto',
    token: token,
    lese: (j) => _kontodaten(_objekt(j)),
  );

  @override
  Future<Ergebnis<void>> abmelden(String token) =>
      _senden('DELETE', '/v1/geraet', token: token, lese: (_) {});

  @override
  Future<Ergebnis<void>> selbstSperren(String token) =>
      _senden('POST', '/v1/geraet/sperre', token: token, lese: (_) {});

  @override
  Future<Ergebnis<void>> sperrLinkAnfordern(String email) => _senden(
    'POST',
    '/v1/sperrlinks',
    body: {'email': email},
    lese: (_) {},
  );

  /// Sendet eine Anfrage und ordnet die Antwort einem [Ergebnis] zu.
  Future<Ergebnis<T>> _senden<T>(
    String methode,
    String pfad, {
    required T Function(Object? json) lese,
    Map<String, Object?>? body,
    String? token,
  }) async {
    final client = HttpClient();
    try {
      return await _anfrage(
        client,
        methode,
        pfad,
        lese,
        body,
        token,
      ).timeout(zeitgrenze);
    } on TimeoutException {
      return KeineVerbindung<T>();
    } on SocketException {
      return KeineVerbindung<T>();
    } on HandshakeException {
      return KeineVerbindung<T>();
    } on HttpException {
      // Verbindung während der Antwort abgebrochen oder ungültige Antwort.
      return KeineVerbindung<T>();
    } finally {
      client.close(force: true);
    }
  }

  Future<Ergebnis<T>> _anfrage<T>(
    HttpClient client,
    String methode,
    String pfad,
    T Function(Object? json) lese,
    Map<String, Object?>? body,
    String? token,
  ) async {
    final basis = basisUrl.path.replaceAll(RegExp(r'/+$'), '');
    final url = basisUrl.replace(path: '$basis$pfad');
    final anfrage = await client.openUrl(methode, url);
    if (token != null) {
      anfrage.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (body != null) {
      anfrage.headers.contentType = ContentType.json;
      anfrage.write(jsonEncode(body));
    }
    final antwort = await anfrage.close();
    final text = await utf8.decoder.bind(antwort).join();
    final status = antwort.statusCode;

    if (status == HttpStatus.unauthorized) return NichtGebunden<T>();
    if (status >= 400) return _fehler<T>(status, text);
    try {
      final json = text.isEmpty ? null : jsonDecode(text);
      return Erfolg<T>(lese(json));
    } on FormatException catch (e) {
      return ApiFehler<T>(
        'antwort_ungueltig',
        details: {'status': status, 'ursache': e.message},
      );
    }
  }

  /// `{fehler: <code>, felder: {...}, ...}` oder ein Fehler ohne JSON.
  ApiFehler<T> _fehler<T>(int status, String text) {
    Object? json;
    try {
      json = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      json = null;
    }
    if (json is! Map<String, Object?> || json['fehler'] is! String) {
      return ApiFehler<T>('fehler_$status', details: {'status': status});
    }
    final felder = json['felder'];
    return ApiFehler<T>(
      json['fehler']! as String,
      felder: felder is Map<String, Object?>
          ? {for (final e in felder.entries) e.key: '${e.value}'}
          : const {},
      details: {
        for (final e in json.entries)
          if (e.key != 'fehler' && e.key != 'felder') e.key: e.value,
      },
    );
  }

  static Map<String, Object?> _objekt(Object? j) {
    if (j is Map<String, Object?>) return j;
    throw const FormatException('JSON-Objekt erwartet');
  }

  static String _text(Map<String, Object?> m, String schluessel) {
    final v = m[schluessel];
    if (v is String) return v;
    throw FormatException('Text erwartet: $schluessel');
  }

  static bool _wahrheit(Map<String, Object?> m, String schluessel) {
    final v = m[schluessel];
    if (v is bool) return v;
    throw FormatException('Wahrheitswert erwartet: $schluessel');
  }

  static Kontodaten _kontodaten(Map<String, Object?> m) => Kontodaten(
    vorname: _text(m, 'vorname'),
    nachname: _text(m, 'nachname'),
    email: _text(m, 'email'),
    mobilnummer: _text(m, 'mobilnummer'),
  );

  static Rechtstexte _rechtstexte(Map<String, Object?> m) {
    Rechtstext lese(String schluessel) {
      final t = _objekt(m[schluessel]);
      return Rechtstext(version: _text(t, 'version'), url: _text(t, 'url'));
    }

    return Rechtstexte(
      nutzungsbedingungen: lese('nutzungsbedingungen'),
      datenschutz: lese('datenschutz'),
    );
  }
}
