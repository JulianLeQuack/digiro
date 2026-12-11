import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter/widgets.dart';

// Stummel (Signatur für die Seiten-Tests); Umsetzung Test zuerst in T43 bis
// T45.

/// Einstellungen: Biometrie ein- und ausschalten, Abmelden (REQ-002 K5-K8, K13;
/// REQ-003 K1, K14; T44).
class EinstellungenSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.sitzung});

  /// sitzung.
  final Sitzung sitzung;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
