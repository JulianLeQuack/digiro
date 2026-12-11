// Stummel nach specs/features/konto/design.md (T0e); Umsetzung in T39.

/// Ergebnis eines API-Aufrufs: Erfolg, Fehler der API, keine Verbindung oder
/// Gerät nicht mehr gebunden (401).
sealed class Ergebnis<T> {
  const new();
}

/// Aufruf erfolgreich.
final class Erfolg<T> extends Ergebnis<T> {
  /// Erstellt ein erfolgreiches Ergebnis.
  const new(this.wert);

  /// Der Wert der Antwort.
  final T wert;
}

/// Die API hat einen Fehler gemeldet (`{fehler: <code>, …}`).
final class ApiFehler<T> extends Ergebnis<T> {
  /// Erstellt einen API-Fehler.
  const new(this.code, {this.felder = const {}, this.details = const {}});

  /// Fehlercode der API, z. B. `code_falsch`.
  final String code;

  /// Bei `eingabe_ungueltig`: Feld und Grund.
  final Map<String, String> felder;

  /// Übrige Zusatzfelder der Antwort (`kanal`, `wartenBis`, …).
  final Map<String, Object?> details;
}

/// `SocketException`, `HandshakeException` oder Zeitüberschreitung.
final class KeineVerbindung<T> extends Ergebnis<T> {
  /// Erstellt das Ergebnis.
  const new();
}

/// 401: das Gerät ist nicht (mehr) gebunden.
final class NichtGebunden<T> extends Ergebnis<T> {
  /// Erstellt das Ergebnis.
  const new();
}
