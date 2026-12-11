// Stummel nach specs/features/konto/design.md (T0e); Umsetzung in T38.

/// PBKDF2-HMAC-SHA256 für den PIN-Prüfwert
/// (`pbkdf2-sha256$<iterationen>$<salz b64>$<hash b64>`).
abstract final class PinHash {
  /// Erzeugt den Prüfwert mit 16 Byte Salz.
  static String erzeugen(String pin) => throw UnimplementedError();

  /// Prüft [pin] gegen [gespeichert]; wirft `FormatException` bei falschem
  /// Format.
  static bool pruefen(String pin, String gespeichert) =>
      throw UnimplementedError();
}
