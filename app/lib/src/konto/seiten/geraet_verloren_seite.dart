import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter/widgets.dart';

// Stummel (Signatur für die Seiten-Tests); Umsetzung Test zuerst in T43 bis
// T45.

/// Sperr-Link anfordern, gleiche Bestätigung unabhängig vom Ergebnis (REQ-003
/// K2, K8, K14; T45).
class GeraetVerlorenSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.api});

  /// api.
  final KontoApi api;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
