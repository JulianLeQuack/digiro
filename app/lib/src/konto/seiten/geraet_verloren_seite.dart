import 'package:digiro/src/konto/eingaben.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/gemeinsam.dart';
import 'package:material_ui/material_ui.dart';

/// Sperr-Link anfordern, gleiche Bestätigung unabhängig vom Ergebnis
/// (REQ-003 K2, K8, K14).
class GeraetVerlorenSeite extends StatefulWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.api});

  /// Schnittstelle zum Backend.
  final KontoApi api;

  @override
  State<GeraetVerlorenSeite> createState() => _GeraetVerlorenSeiteState();
}

class _GeraetVerlorenSeiteState extends State<GeraetVerlorenSeite> {
  final _email = TextEditingController();
  String? _fehler;
  String? _meldung;
  bool _gesendet = false;
  bool _laeuft = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _senden() async {
    if (_laeuft) return;
    final grund = Eingaben.pruefeEmail(_email.text);
    setState(() {
      _fehler = grund == null ? null : grundText('email', grund);
      _meldung = null;
      _gesendet = false;
    });
    if (grund != null) return;
    setState(() => _laeuft = true);
    final e = await widget.api.sperrLinkAnfordern(_email.text.trim());
    if (!mounted) return;
    setState(() {
      _laeuft = false;
      if (e is Erfolg<void>) {
        _gesendet = true;
      } else if (e is ApiFehler<void> && e.code == 'eingabe_ungueltig') {
        _fehler = grundText('email', 'ungueltig');
      } else {
        _meldung = meldungZu(e, DateTime.now());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return seitenGeruest(
      titel: 'Gerät verloren',
      kinder: [
        const Text(
          'Gib die E-Mail-Adresse deines Kontos ein. Wir schicken dir einen '
          'Link, mit dem du das Gerät sperren kannst.',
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
        if (_gesendet)
          Semantics(
            liveRegion: true,
            container: true,
            child: const Padding(
              key: Key('bestaetigung'),
              padding: EdgeInsets.zero,
              child: Text(
                'Wenn zu dieser Adresse ein Konto gehört, haben wir dir einen '
                'Link zum Sperren geschickt. Der Link ist 30 Minuten gültig.',
              ),
            ),
          ),
        FilledButton(
          key: const Key('senden'),
          onPressed: _laeuft ? null : _senden,
          child: const Text('Link senden'),
        ),
        if (_meldung != null)
          OutlinedButton(
            key: const Key('erneut'),
            onPressed: _laeuft ? null : _senden,
            child: const Text('Erneut versuchen'),
          ),
      ],
    );
  }
}
