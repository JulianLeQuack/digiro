import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/gemeinsam.dart';
import 'package:material_ui/material_ui.dart';

/// Zeigt die aktuellen Fassungen der Rechtstexte und verlangt erneute
/// Zustimmung (REQ-001 K30). [onZugestimmt] liefert die Versionen.
class ZustimmungErneuernSeite extends StatefulWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.aktuell, required this.onZugestimmt});

  /// Aktuelle Fassungen.
  final Rechtstexte aktuell;

  /// Wird mit den zugestimmten Versionen aufgerufen.
  final ValueChanged<Versionen> onZugestimmt;

  @override
  State<ZustimmungErneuernSeite> createState() =>
      _ZustimmungErneuernSeiteState();
}

class _ZustimmungErneuernSeiteState extends State<ZustimmungErneuernSeite> {
  bool _nutzungsbedingungen = false;
  bool _datenschutz = false;
  bool _geprueft = false;

  void _weiter() {
    setState(() => _geprueft = true);
    if (!_nutzungsbedingungen || !_datenschutz) return;
    widget.onZugestimmt(
      Versionen(
        nutzungsbedingungen: widget.aktuell.nutzungsbedingungen.version,
        datenschutz: widget.aktuell.datenschutz.version,
      ),
    );
  }

  Widget _haken(
    String schluessel,
    String titel, {
    required bool wert,
    required ValueChanged<bool> geaendert,
    String? url,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CheckboxListTile(
          key: Key(schluessel),
          value: wert,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(titel),
          onChanged: (v) => setState(() => geaendert(v ?? false)),
        ),
        if (url != null)
          // Kopierbar; der Knoten wird für Screenreader als Text gelesen,
          // ohne zusätzliche Tap-Fläche.
          Semantics(
            label: url,
            child: ExcludeSemantics(child: SelectableText(url)),
          ),
        feldFehler(
          context,
          schluessel,
          _geprueft && !wert ? grundText(schluessel, 'fehlt') : null,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final nb = widget.aktuell.nutzungsbedingungen;
    final ds = widget.aktuell.datenschutz;
    return seitenGeruest(
      titel: 'Neue Fassung',
      kinder: [
        const Text(
          'Die Rechtstexte haben sich geändert. Bitte stimme der aktuellen '
          'Fassung zu, um fortzufahren.',
        ),
        _haken(
          'zustimmungNutzungsbedingungen',
          'Ich akzeptiere die Nutzungsbedingungen (Version ${nb.version}).',
          url: nb.url,
          wert: _nutzungsbedingungen,
          geaendert: (v) => _nutzungsbedingungen = v,
        ),
        _haken(
          'zustimmungDatenschutz',
          'Ich habe den Datenschutzhinweis zur Kenntnis genommen (Version '
              '${ds.version}).',
          url: ds.url,
          wert: _datenschutz,
          geaendert: (v) => _datenschutz = v,
        ),
        FilledButton(
          key: const Key('weiter'),
          onPressed: _weiter,
          child: const Text('Weiter'),
        ),
      ],
    );
  }
}
