import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter/widgets.dart';

// Stummel (Signatur für die Seiten-Tests); Umsetzung Test zuerst in T43 bis
// T45.

/// Startseite mit Kontodaten und Hinweis "Keine Verbindung" (REQ-002 K12, K13;
/// T44).
class StartSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.sitzung});

  /// sitzung.
  final Sitzung sitzung;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
