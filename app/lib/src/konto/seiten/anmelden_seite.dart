import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter/widgets.dart';

// Stummel (Signatur für die Seiten-Tests); Umsetzung Test zuerst in T43 bis
// T45.

/// Anmeldung per E-Mail-Adresse, gleiche Bestätigung unabhängig vom Ergebnis
/// (REQ-019 K1, K6, K10; T45).
class AnmeldenSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.api, required this.sitzung});

  /// api.
  final KontoApi api;

  /// sitzung.
  final Sitzung sitzung;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
