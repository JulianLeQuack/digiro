import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// Wurzel-Widget der App. Features hängen sich später hier ein.
///
/// Ohne [sitzung] und [api] zeigt die App nur den Namen. Mit beiden
/// entscheidet sie anhand der [Sitzung], welche Seite sichtbar ist
/// (Willkommen, Entsperren, Start, …); die Verdrahtung ist ein Stummel bis
/// T46 (Test zuerst).
class DigiroApp extends StatelessWidget {
  const new({super.key, this.sitzung, this.api});

  static const String title = 'Digiro';

  /// Eingespeiste Sitzung (Tests und `main.dart`).
  final Sitzung? sitzung;

  /// Eingespeiste Schnittstelle zum Backend.
  final KontoApi? api;

  @override
  Widget build(BuildContext context) {
    if (sitzung != null || api != null) {
      throw UnimplementedError('Verdrahtung der Seiten (T46)');
    }
    return MaterialApp(
      title: title,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1E4FD8)),
      home: const Scaffold(body: Center(child: Text(title))),
    );
  }
}
