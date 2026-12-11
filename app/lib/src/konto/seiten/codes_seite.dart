import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter/widgets.dart';

// Stummel (Signatur für die Seiten-Tests); Umsetzung Test zuerst in T43 bis
// T45.

/// Eingabe der beiden Codes eines Vorgangs, neuer Code, Abschluss (REQ-001
/// K13-K18, K24, K25, K30; REQ-019 K1-K10; T43, T45). [zugestimmt] ist bei der
/// Anmeldung null.
class CodesSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({
    super.key,
    required this.api,
    required this.sitzung,
    required this.vorgangId,
    required this.zugestimmt,
  });

  /// api.
  final KontoApi api;

  /// sitzung.
  final Sitzung sitzung;

  /// vorgangId.
  final String vorgangId;

  /// zugestimmt.
  final Versionen? zugestimmt;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
