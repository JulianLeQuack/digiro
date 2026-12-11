// Stummel nach specs/features/konto/design.md (T0e); Umsetzung in T42 nach T0b.

/// Ergebnis einer biometrischen Aktion.
enum BioErgebnis {
  /// Erfolgreich.
  erfolg,

  /// Von der Person abgebrochen.
  abgebrochen,

  /// Fehlgeschlagen.
  fehlgeschlagen,

  /// Biometrische Merkmale wurden geändert (REQ-002 K8).
  merkmaleGeaendert,

  /// Auf diesem Gerät nicht verfügbar.
  nichtVerfuegbar,
}

/// Biometrische Entsperrung (ADR 0005).
abstract class Biometrie {
  /// Ob Biometrie angeboten werden kann.
  Future<bool> verfuegbar();

  /// Schaltet Biometrie ein: erfolg, abgebrochen oder nichtVerfuegbar.
  Future<BioErgebnis> einschalten();

  /// Entsperrt: erfolg, abgebrochen, fehlgeschlagen oder merkmaleGeaendert.
  Future<BioErgebnis> entsperren();

  /// Schaltet Biometrie aus.
  Future<void> ausschalten();
}

/// [Biometrie] mit `local_auth` und biometrisch geschütztem Eintrag.
class PlattformBiometrie implements Biometrie {
  @override
  Future<bool> verfuegbar() => throw UnimplementedError();

  @override
  Future<BioErgebnis> einschalten() => throw UnimplementedError();

  @override
  Future<BioErgebnis> entsperren() => throw UnimplementedError();

  @override
  Future<void> ausschalten() => throw UnimplementedError();
}
