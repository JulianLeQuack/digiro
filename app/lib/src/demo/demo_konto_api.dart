import 'package:digiro/src/konto/eingaben.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Geschützter Speicher der Demo: dieselben Schutzoptionen wie der
/// Standardspeicher von `Geraetespeicher`, aber ein eigener Bereich, damit
/// Demo und echte App sich auf einem Gerät nie gegenseitig Daten lesen oder
/// löschen (REQ-020 K25).
const FlutterSecureStorage demoPlattformSpeicher = FlutterSecureStorage(
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.unlocked_this_device,
    accountName: 'digiro_demo',
  ),
  aOptions: AndroidOptions(storageNamespace: 'digiro_demo'),
);

/// Beispielkonto der Anmeldung in der Demo (REQ-020 K19).
const Kontodaten _beispielkonto = Kontodaten(
  vorname: 'Erika',
  nachname: 'Mustermann',
  email: 'erika@example.org',
  mobilnummer: '+4915100000000',
);

class _Vorgang {
  new(this.konto);

  final Kontodaten konto;
  final Map<Kanal, int> fehlversuche = {for (final k in Kanal.values) k: 0};
  final Set<Kanal> bestaetigt = {};
}

/// [KontoApi] des Demo-Modus: im Speicher, ohne Netz, ohne Versand
/// (REQ-020). Gilt nur der Code [code]; Fehlversuche zählen wie im Backend.
class DemoKontoApi implements KontoApi {
  /// Erstellt die Demo; `speicher` liefert die zuletzt gespeicherten
  /// Kontodaten.
  new({required this._speicher});

  /// Der einzige gültige Bestätigungscode.
  static const String code = '123456';

  /// Geräte-Token der Demo.
  static const String geraeteToken = 'demo-geraet';

  /// Falsche Codes, nach denen ein Code ungültig ist.
  static const int maxFehlversuche = 5;

  final Geraetespeicher _speicher;
  final Map<String, _Vorgang> _vorgaenge = {};
  int _naechsteId = 1;

  static const Ergebnis<Never> _unbekannt = ApiFehler('vorgang_unbekannt');

  String _neuerVorgang(Kontodaten k) {
    final id = 'demo-${_naechsteId++}';
    _vorgaenge[id] = _Vorgang(k);
    return id;
  }

  static ApiFehler<T> _ungueltig<T>(Map<String, String> felder) =>
      ApiFehler<T>('eingabe_ungueltig', felder: felder);

  @override
  Future<Ergebnis<Rechtstexte>> rechtstexte() async => const Erfolg(
    Rechtstexte(
      nutzungsbedingungen: Rechtstext(
        version: 'demo',
        url: 'https://digiro.invalid/demo/nutzungsbedingungen',
      ),
      datenschutz: Rechtstext(
        version: 'demo',
        url: 'https://digiro.invalid/demo/datenschutz',
      ),
    ),
  );

  @override
  Future<Ergebnis<String>> registrieren(Registrierungsdaten d) async {
    final felder = <String, String>{
      'vorname': ?Eingaben.pruefeName(d.vorname),
      'nachname': ?Eingaben.pruefeName(d.nachname),
      'email': ?Eingaben.pruefeEmail(d.email),
      'mobilnummer': ?Eingaben.pruefeMobilnummer(d.mobilnummer),
      if (!d.volljaehrig) 'volljaehrig': 'fehlt',
      if (!d.zustimmungNutzungsbedingungen)
        'zustimmungNutzungsbedingungen': 'fehlt',
      if (!d.zustimmungDatenschutz) 'zustimmungDatenschutz': 'fehlt',
    };
    if (felder.isNotEmpty) return _ungueltig(felder);
    return Erfolg(
      _neuerVorgang(
        Kontodaten(
          vorname: d.vorname,
          nachname: d.nachname,
          email: d.email,
          mobilnummer: d.mobilnummer,
        ),
      ),
    );
  }

  @override
  Future<Ergebnis<String>> anmelden(String email) async {
    final grund = Eingaben.pruefeEmail(email);
    if (grund != null) return _ungueltig({'email': grund});
    return Erfolg(
      _neuerVorgang(
        Kontodaten(
          vorname: _beispielkonto.vorname,
          nachname: _beispielkonto.nachname,
          email: email,
          mobilnummer: _beispielkonto.mobilnummer,
        ),
      ),
    );
  }

  @override
  Future<Ergebnis<void>> neuerCode(String vorgangId, Kanal k) async {
    final v = _vorgaenge[vorgangId];
    if (v == null) return _unbekannt;
    v.fehlversuche[k] = 0;
    return const Erfolg<void>(null);
  }

  @override
  Future<Ergebnis<Bestaetigt>> bestaetige(
    String vorgangId,
    Kanal k,
    String c,
  ) async {
    final v = _vorgaenge[vorgangId];
    if (v == null) return _unbekannt;
    final n = v.fehlversuche[k]!;
    if (n >= maxFehlversuche) {
      return ApiFehler(
        'code_ungueltig',
        details: {'kanal': k.name, 'grund': 'zu_viele_versuche'},
      );
    }
    if (c != code) {
      v.fehlversuche[k] = n + 1;
      return ApiFehler(
        'code_falsch',
        details: {
          'kanal': k.name,
          'verbleibendeVersuche': maxFehlversuche - (n + 1),
        },
      );
    }
    v.bestaetigt.add(k);
    return Erfolg(
      Bestaetigt(
        emailBestaetigt: v.bestaetigt.contains(Kanal.email),
        smsBestaetigt: v.bestaetigt.contains(Kanal.sms),
      ),
    );
  }

  @override
  Future<Ergebnis<Bindung>> abschliessen(
    String vorgangId, {
    Versionen? zugestimmt,
  }) async {
    final v = _vorgaenge[vorgangId];
    if (v == null) return _unbekannt;
    if (v.bestaetigt.length != Kanal.values.length) {
      return const ApiFehler('nicht_bestaetigt');
    }
    _vorgaenge.remove(vorgangId);
    return Erfolg(Bindung(geraeteToken: geraeteToken, konto: v.konto));
  }

  @override
  Future<Ergebnis<Kontodaten>> konto(String token) async {
    if (token != geraeteToken) return const NichtGebunden();
    return Erfolg(await _speicher.kontodaten() ?? _beispielkonto);
  }

  @override
  Future<Ergebnis<void>> abmelden(String token) async =>
      const Erfolg<void>(null);

  @override
  Future<Ergebnis<void>> selbstSperren(String token) async =>
      const Erfolg<void>(null);

  @override
  Future<Ergebnis<void>> sperrLinkAnfordern(String email) async {
    final grund = Eingaben.pruefeEmail(email);
    if (grund != null) return _ungueltig({'email': grund});
    return const Erfolg<void>(null);
  }
}
