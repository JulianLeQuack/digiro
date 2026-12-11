// Stummel nach specs/features/konto/design.md, "Eingaberegeln" (T0e);
// Umsetzung in T38. Rückgabe null = angenommen, sonst der Grund
// (`leer`, `ungueltig`, `nicht_unterstuetzt`, `zu_lang`, `fehlt`).

/// Prüfregeln der Eingaben, gleich wie im Backend (das Backend entscheidet).
abstract final class Eingaben {
  /// Vor- oder Nachname (REQ-001 K3, K10, K28); Länge in `runes`.
  static String? pruefeName(String name) => throw UnimplementedError();

  /// E-Mail-Adresse.
  static String? pruefeEmail(String email) => throw UnimplementedError();

  /// Mobilnummer in E.164, nur deutsche Mobilfunknummern (REQ-001 K8, K9).
  static String? pruefeMobilnummer(String nummer) => throw UnimplementedError();

  /// App-PIN: 6 Ziffern, nicht sechs gleiche, keine Folge (REQ-001 K19-21).
  static String? pruefePin(String pin) => throw UnimplementedError();
}
