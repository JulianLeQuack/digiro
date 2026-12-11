import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter/widgets.dart';

// Stummel (Signatur für die Seiten-Tests); Umsetzung Test zuerst in T43 bis
// T45.

/// Zeigt die aktuellen Fassungen der Rechtstexte und verlangt erneute
/// Zustimmung (REQ-001 K30; T43). [onZugestimmt] liefert die Versionen.
class ZustimmungErneuernSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.aktuell, required this.onZugestimmt});

  /// aktuell.
  final Rechtstexte aktuell;

  /// onZugestimmt.
  final ValueChanged<Versionen> onZugestimmt;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
