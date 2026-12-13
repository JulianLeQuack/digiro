import 'package:digiro/src/konto/eingaben.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/codes_seite.dart';
import 'package:digiro/src/konto/seiten/gemeinsam.dart';
import 'package:digiro/src/konto/seiten/geraet_verloren_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// Anmeldung per E-Mail-Adresse, gleiche Bestätigung unabhängig vom Ergebnis
/// (REQ-019 K1, K6, K10).
class AnmeldenSeite extends StatefulWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.api, required this.sitzung});

  /// Schnittstelle zum Backend.
  final KontoApi api;

  /// Sitzung (Uhr, ausstehende Selbstsperre, Weitergabe an die Codes).
  final Sitzung sitzung;

  @override
  State<AnmeldenSeite> createState() => _AnmeldenSeiteState();
}

class _AnmeldenSeiteState extends State<AnmeldenSeite> {
  final _email = TextEditingController();
  String? _fehler;
  String? _meldung;
  bool _laeuft = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _weiter() async {
    if (_laeuft) return;
    final grund = Eingaben.pruefeEmail(_email.text);
    setState(() {
      _fehler = grund == null ? null : grundText('email', grund);
      _meldung = null;
    });
    if (grund != null) return;
    setState(() => _laeuft = true);
    // Eine nicht bestätigte Selbstsperre wird vor jeder Anmeldung wiederholt
    // (REQ-002 K10); die Anmeldung geht auch ohne Bestätigung weiter.
    if (widget.sitzung.zustand is SelbstsperreAusstehend) {
      await widget.sitzung.selbstsperreWiederholen();
    }
    final e = await widget.api.anmelden(_email.text.trim());
    if (!mounted) return;
    setState(() => _laeuft = false);

    if (e is Erfolg<String>) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CodesSeite(
            api: widget.api,
            sitzung: widget.sitzung,
            vorgangId: e.wert,
            zugestimmt: null,
          ),
        ),
      );
      return;
    }
    if (e is ApiFehler<String> && e.code == 'eingabe_ungueltig') {
      setState(() => _fehler = grundText('email', 'ungueltig'));
      return;
    }
    setState(() => _meldung = meldungZu(e, widget.sitzung.jetzt()));
  }

  @override
  Widget build(BuildContext context) {
    return seitenGeruest(
      titel: 'Anmelden',
      kinder: [
        const Text(
          'Gib die E-Mail-Adresse deines Kontos ein. Wir schicken dir je '
          'einen Code per E-Mail und SMS.',
        ),
        beschriftet(
          'E-Mail-Adresse',
          TextField(
            key: const Key('email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'E-Mail-Adresse'),
          ),
        ),
        feldFehler(context, 'email', _fehler),
        if (_meldung != null) meldungsBox(context, _meldung!),
        FilledButton(
          key: const Key('weiter'),
          onPressed: _laeuft ? null : _weiter,
          child: const Text('Weiter'),
        ),
        if (_meldung != null)
          OutlinedButton(
            key: const Key('erneut'),
            onPressed: _laeuft ? null : _weiter,
            child: const Text('Erneut versuchen'),
          ),
        TextButton(
          key: const Key('geraet-verloren'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => GeraetVerlorenSeite(api: widget.api),
            ),
          ),
          child: const Text('Gerät verloren?'),
        ),
      ],
    );
  }
}
