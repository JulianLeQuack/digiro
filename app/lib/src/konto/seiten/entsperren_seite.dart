import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter/widgets.dart';

// Stummel (Signatur für die Seiten-Tests); Umsetzung Test zuerst in T43 bis
// T45.

/// Entsperren mit Biometrie oder PIN, zeigt verbleibende Versuche; enthält
/// keine Kontodaten (REQ-002 K1, K5-K11; T44).
class EntsperrenSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.sitzung});

  /// sitzung.
  final Sitzung sitzung;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
