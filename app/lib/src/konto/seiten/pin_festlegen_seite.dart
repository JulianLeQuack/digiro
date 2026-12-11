import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:flutter/widgets.dart';

// Stummel (Signatur für die Seiten-Tests); Umsetzung Test zuerst in T43 bis
// T45.

/// PIN zweimal festlegen, danach Konto auf dem Gerät binden (REQ-001 K19-K22;
/// T43). [bindung] stammt aus dem Abschluss.
class PinFestlegenSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.sitzung, required this.bindung});

  /// sitzung.
  final Sitzung sitzung;

  /// bindung.
  final Bindung bindung;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
