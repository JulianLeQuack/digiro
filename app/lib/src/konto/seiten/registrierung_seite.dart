import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter/widgets.dart';

// Stummel (Signatur für die Seiten-Tests); Umsetzung Test zuerst in T43 bis
// T45.

/// Formular der Registrierung mit Rechtstexten, Feldprüfung und Start der Codes
/// (REQ-001 K1-K12, K26, K28, K30, K31; T43).
class RegistrierungSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.api, required this.sitzung});

  /// api.
  final KontoApi api;

  /// sitzung.
  final Sitzung sitzung;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
