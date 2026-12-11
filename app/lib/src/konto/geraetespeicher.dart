import 'package:digiro/src/konto/konto_api.dart';

// Stummel nach specs/features/konto/design.md (T0e); Umsetzung in T40.

/// Typisierter Zugriff auf `FlutterSecureStorage` (Gerät, ADR 0005).
class Geraetespeicher {
  /// Token aus dem Abschluss.
  Future<String?> token() => throw UnimplementedError();

  /// Speichert das Token.
  Future<void> tokenSetzen(String token) => throw UnimplementedError();

  /// PIN-Prüfwert.
  Future<String?> pinHash() => throw UnimplementedError();

  /// Speichert den PIN-Prüfwert.
  Future<void> pinHashSetzen(String wert) => throw UnimplementedError();

  /// Fehlversuche der PIN (0 bis 5).
  Future<int> pinFehlversuche() => throw UnimplementedError();

  /// Speichert die Fehlversuche.
  Future<void> pinFehlversucheSetzen(int n) => throw UnimplementedError();

  /// Ob Biometrie eingeschaltet ist.
  Future<bool> biometrieAn() => throw UnimplementedError();

  /// Schaltet das Merkmal `biometrie_an`.
  Future<void> biometrieAnSetzen({required bool an}) =>
      throw UnimplementedError();

  /// Zuletzt geladene Kontodaten.
  Future<Kontodaten?> kontodaten() => throw UnimplementedError();

  /// Speichert die Kontodaten.
  Future<void> kontodatenSetzen(Kontodaten k) => throw UnimplementedError();

  /// Ob eine Selbstsperre noch bestätigt werden muss.
  Future<bool> selbstsperreAusstehend() => throw UnimplementedError();

  /// Setzt den Merker der Selbstsperre.
  Future<void> selbstsperreAusstehendSetzen({required bool wert}) =>
      throw UnimplementedError();

  /// Löscht alle Daten.
  Future<void> loeschen() => throw UnimplementedError();

  /// Löscht alles außer `geraete_token` und `selbstsperre_ausstehend`.
  Future<void> loeschenAusserSelbstsperre() => throw UnimplementedError();
}
