import 'package:digiro/src/konto/biometrie.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter/foundation.dart';

// Stummel nach specs/features/konto/design.md (T0e); Umsetzung in T41.

/// Zustand der Sitzung.
sealed class SitzungsZustand {
  const new();
}

/// Kein Konto auf dem Gerät.
final class OhneKonto extends SitzungsZustand {
  /// Erstellt den Zustand.
  const new();
}

/// Selbstsperre wurde ausgelöst, das Backend hat noch nicht bestätigt.
final class SelbstsperreAusstehend extends SitzungsZustand {
  /// Erstellt den Zustand.
  const new();
}

/// Gesperrt, PIN oder Biometrie nötig.
final class Gesperrt extends SitzungsZustand {
  /// Erstellt den Zustand.
  const new();
}

/// Entsperrt; [offline] = Kontodaten aus dem Speicher.
final class Entsperrt extends SitzungsZustand {
  /// Erstellt den Zustand.
  const new({required this.offline});

  /// Ob ohne Verbindung entsperrt wurde.
  final bool offline;
}

/// Zustand, PIN-Prüfung, Zähler, Selbstsperre und 5-Minuten-Regel.
class Sitzung extends ChangeNotifier {
  /// Erstellt die Sitzung; [jetzt] ist die Uhr.
  new({
    required this.api,
    required this.speicher,
    required this.biometrie,
    required this.jetzt,
  });

  /// Schnittstelle zum Backend.
  final KontoApi api;

  /// Gerätespeicher.
  final Geraetespeicher speicher;

  /// Biometrie.
  final Biometrie biometrie;

  /// Uhr.
  final DateTime Function() jetzt;

  /// Aktueller Zustand.
  SitzungsZustand get zustand => throw UnimplementedError();

  /// Liest den Speicher und bestimmt den Startzustand.
  Future<void> starten() => throw UnimplementedError();

  /// Prüft die PIN; zählt Fehlversuche, löst nach fünf die Selbstsperre aus.
  Future<void> pinPruefen(String pin) => throw UnimplementedError();
}
