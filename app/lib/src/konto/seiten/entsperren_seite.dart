import 'dart:async';

import 'package:digiro/src/konto/seiten/gemeinsam.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// Entsperren mit Biometrie oder PIN, zeigt verbleibende Versuche; enthält
/// keine Kontodaten (REQ-002 K1, K5-K11).
class EntsperrenSeite extends StatefulWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.sitzung});

  /// Sitzung, die entsperrt wird.
  final Sitzung sitzung;

  @override
  State<EntsperrenSeite> createState() => _EntsperrenSeiteState();
}

class _EntsperrenSeiteState extends State<EntsperrenSeite> {
  final _pin = TextEditingController();
  bool _falschePin = false;
  bool _laeuft = false;

  @override
  void initState() {
    super.initState();
    unawaited(_zuerstBiometrie());
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  /// Zuerst Biometrie anbieten, wenn eingeschaltet und verfügbar (K6); bei
  /// Abbruch oder Fehlschlag bleibt die PIN (K7).
  Future<void> _zuerstBiometrie() async {
    if (await widget.sitzung.biometrieAngeboten()) {
      await widget.sitzung.mitBiometrieEntsperren();
    }
  }

  Future<void> _entsperren() async {
    if (_laeuft) return;
    setState(() => _laeuft = true);
    final text = _pin.text;
    _pin.clear();
    await widget.sitzung.pinPruefen(text);
    if (!mounted) return;
    setState(() {
      _laeuft = false;
      _falschePin = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.sitzung,
      builder: (context, _) {
        final n = widget.sitzung.verbleibendeVersuche;
        final meldung = _falschePin && n < 5
            ? 'Die PIN ist falsch. Noch $n '
                  '${n == 1 ? 'Versuch' : 'Versuche'}.'
            : widget.sitzung.hinweis == SitzungsHinweis.biometrieGeaendert
            ? 'Deine biometrischen Daten haben sich geändert. Biometrie ist '
                  'ausgeschaltet; bitte entsperre mit der PIN.'
            : null;
        return seitenGeruest(
          titel: 'Digiro entsperren',
          kinder: [
            const Text('Gib deine PIN ein, um die App zu entsperren.'),
            pinFeld(
              schluessel: const Key('pin'),
              controller: _pin,
              beschriftung: 'PIN',
              onSubmitted: (_) => _entsperren(),
            ),
            if (meldung != null) meldungsBox(context, meldung),
            FilledButton(
              key: const Key('entsperren'),
              onPressed: _laeuft ? null : _entsperren,
              child: const Text('Entsperren'),
            ),
          ],
        );
      },
    );
  }
}
