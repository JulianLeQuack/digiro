import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter/widgets.dart';

// Stummel (Signatur für die Seiten-Tests); Umsetzung Test zuerst in T43 bis
// T45.

/// Startseite ohne Konto: Registrieren oder Anmelden, zeigt `sitzung.hinweis`
/// (REQ-001, REQ-003 K12, REQ-002 K10; T43).
class WillkommenSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.api, required this.sitzung});

  /// api.
  final KontoApi api;

  /// sitzung.
  final Sitzung sitzung;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
