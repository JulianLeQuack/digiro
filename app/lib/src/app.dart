import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/entsperren_seite.dart';
import 'package:digiro/src/konto/seiten/start_seite.dart';
import 'package:digiro/src/konto/seiten/willkommen_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// Wurzel-Widget der App. Features hängen sich später hier ein.
///
/// Ohne [sitzung] und [api] zeigt die App nur den Namen. Mit beiden
/// entscheidet sie anhand der [Sitzung], welche Seite sichtbar ist
/// (Willkommen, Entsperren, Start).
class DigiroApp extends StatefulWidget {
  const new({super.key, this.sitzung, this.api, this.demo = false})
    : assert(
        (sitzung == null) == (api == null),
        'sitzung und api nur zusammen angeben',
      );

  static const String title = 'Digiro';

  /// Eingespeiste Sitzung (Tests und `main.dart`).
  final Sitzung? sitzung;

  /// Eingespeiste Schnittstelle zum Backend.
  final KontoApi? api;

  /// Demo-Modus (REQ-020).
  final bool demo;

  @override
  State<DigiroApp> createState() => _DigiroAppState();
}

class _DigiroAppState extends State<DigiroApp> {
  final _navigator = GlobalKey<NavigatorState>();
  Type? _zustandsart;

  @override
  void initState() {
    super.initState();
    _anmelden(widget.sitzung);
  }

  @override
  void didUpdateWidget(DigiroApp alt) {
    super.didUpdateWidget(alt);
    if (alt.sitzung != widget.sitzung) {
      alt.sitzung?.removeListener(_zustandGeaendert);
      _anmelden(widget.sitzung);
    }
  }

  @override
  void dispose() {
    widget.sitzung?.removeListener(_zustandGeaendert);
    super.dispose();
  }

  void _anmelden(Sitzung? sitzung) {
    _zustandsart = sitzung?.zustand.runtimeType;
    sitzung?.addListener(_zustandGeaendert);
  }

  /// Wechselt der Zustand (z. B. gesperrt, abgemeldet), verschwinden alle
  /// darüberliegenden Seiten, damit nichts von früher sichtbar bleibt.
  void _zustandGeaendert() {
    final art = widget.sitzung?.zustand.runtimeType;
    if (art != _zustandsart) {
      _zustandsart = art;
      _navigator.currentState?.popUntil((r) => r.isFirst);
    }
  }

  Widget _start(Sitzung sitzung, KontoApi api) {
    return ListenableBuilder(
      listenable: sitzung,
      builder: (context, _) => switch (sitzung.zustand) {
        OhneKonto() ||
        SelbstsperreAusstehend() => WillkommenSeite(api: api, sitzung: sitzung),
        Gesperrt() => EntsperrenSeite(sitzung: sitzung),
        Entsperrt() => StartSeite(sitzung: sitzung),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sitzung = widget.sitzung;
    final api = widget.api;
    return MaterialApp(
      navigatorKey: _navigator,
      title: DigiroApp.title,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1E4FD8)),
      home: sitzung == null || api == null
          ? const Scaffold(body: Center(child: Text(DigiroApp.title)))
          : _start(sitzung, api),
    );
  }
}
