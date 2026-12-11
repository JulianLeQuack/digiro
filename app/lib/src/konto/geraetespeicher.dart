import 'dart:convert';

import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Typisierter Zugriff auf `FlutterSecureStorage` (Gerät, ADR 0005).
///
/// Schlüssel nach design.md, Abschnitt "Gerät". Fehler des geschützten
/// Speichers werden nicht behandelt, sondern an die `Sitzung` weitergegeben,
/// die daraufhin alle Daten löscht (REQ-003 K12).
class Geraetespeicher {
  /// Erstellt den Zugriff; [speicher] ist für Tests austauschbar.
  new({FlutterSecureStorage? speicher})
    : _speicher = speicher ?? _plattformSpeicher;

  // Kein iCloud-Abgleich, nicht im Backup (ADR 0005); Android-Backup ist
  // ausgeschaltet.
  static const FlutterSecureStorage _plattformSpeicher = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  static const String _token = 'geraete_token';
  static const String _pin = 'pin_hash';
  static const String _fehlversuche = 'pin_fehlversuche';
  static const String _biometrie = 'biometrie_an';
  static const String _kontodaten = 'kontodaten';
  static const String _selbstsperre = 'selbstsperre_ausstehend';

  final FlutterSecureStorage _speicher;

  /// Token aus dem Abschluss.
  Future<String?> token() => _speicher.read(key: _token);

  /// Speichert das Token.
  Future<void> tokenSetzen(String token) =>
      _speicher.write(key: _token, value: token);

  /// PIN-Prüfwert.
  Future<String?> pinHash() => _speicher.read(key: _pin);

  /// Speichert den PIN-Prüfwert.
  Future<void> pinHashSetzen(String wert) =>
      _speicher.write(key: _pin, value: wert);

  /// Fehlversuche der PIN (0 bis 5); wirft `FormatException`, wenn der
  /// gespeicherte Wert keine Zahl von 0 bis 5 ist.
  Future<int> pinFehlversuche() async {
    final roh = await _speicher.read(key: _fehlversuche);
    if (roh == null) return 0;
    final n = int.tryParse(roh);
    if (n == null || n < 0 || n > 5) {
      throw const FormatException('Fehlversuche außerhalb von 0 bis 5');
    }
    return n;
  }

  /// Speichert die Fehlversuche.
  Future<void> pinFehlversucheSetzen(int n) =>
      _speicher.write(key: _fehlversuche, value: '$n');

  /// Ob Biometrie eingeschaltet ist.
  Future<bool> biometrieAn() async =>
      await _speicher.read(key: _biometrie) == 'true';

  /// Schaltet das Merkmal `biometrie_an`.
  Future<void> biometrieAnSetzen({required bool an}) => an
      ? _speicher.write(key: _biometrie, value: 'true')
      : _speicher.delete(key: _biometrie);

  /// Zuletzt geladene Kontodaten. Ist der Eintrag unlesbar, wird er gelöscht
  /// und es gibt keine Kontodaten (sie werden beim nächsten Laden ersetzt).
  Future<Kontodaten?> kontodaten() async {
    final roh = await _speicher.read(key: _kontodaten);
    if (roh == null) return null;
    Object? j;
    try {
      j = jsonDecode(roh);
    } on FormatException {
      j = null;
    }
    if (j is Map<String, dynamic> &&
        j['vorname'] is String &&
        j['nachname'] is String &&
        j['email'] is String &&
        j['mobilnummer'] is String) {
      return Kontodaten(
        vorname: j['vorname'] as String,
        nachname: j['nachname'] as String,
        email: j['email'] as String,
        mobilnummer: j['mobilnummer'] as String,
      );
    }
    await _speicher.delete(key: _kontodaten);
    return null;
  }

  /// Speichert die Kontodaten.
  Future<void> kontodatenSetzen(Kontodaten k) => _speicher.write(
    key: _kontodaten,
    value: jsonEncode({
      'vorname': k.vorname,
      'nachname': k.nachname,
      'email': k.email,
      'mobilnummer': k.mobilnummer,
    }),
  );

  /// Ob eine Selbstsperre noch bestätigt werden muss.
  Future<bool> selbstsperreAusstehend() async =>
      await _speicher.read(key: _selbstsperre) == 'true';

  /// Setzt den Merker der Selbstsperre.
  Future<void> selbstsperreAusstehendSetzen({required bool wert}) => wert
      ? _speicher.write(key: _selbstsperre, value: 'true')
      : _speicher.delete(key: _selbstsperre);

  /// Löscht alle Daten.
  Future<void> loeschen() => _speicher.deleteAll();

  /// Löscht alles außer `geraete_token` und `selbstsperre_ausstehend`.
  Future<void> loeschenAusserSelbstsperre() async {
    final alle = await _speicher.readAll();
    for (final schluessel in alle.keys.toList()) {
      if (schluessel != _token && schluessel != _selbstsperre) {
        await _speicher.delete(key: schluessel);
      }
    }
  }
}
