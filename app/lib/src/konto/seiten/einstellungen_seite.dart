import 'dart:async';

import 'package:digiro/src/konto/biometrie.dart';
import 'package:digiro/src/konto/seiten/gemeinsam.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// Einstellungen: Biometrie ein- und ausschalten, Abmelden (REQ-002 K5-K8,
/// K13; REQ-003 K1, K14).
class EinstellungenSeite extends StatefulWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.sitzung});

  /// Sitzung, deren Einstellungen angezeigt werden.
  final Sitzung sitzung;

  @override
  State<EinstellungenSeite> createState() => _EinstellungenSeiteState();
}

class _EinstellungenSeiteState extends State<EinstellungenSeite> {
  bool _verfuegbar = false;
  bool _an = false;
  String? _meldung;
  bool _laeuft = false;

  @override
  void initState() {
    super.initState();
    unawaited(_lade());
  }

  Future<void> _lade() async {
    final verfuegbar = await widget.sitzung.biometrie.verfuegbar();
    final an = await widget.sitzung.speicher.biometrieAn();
    if (!mounted) return;
    setState(() {
      _verfuegbar = verfuegbar;
      _an = an;
    });
  }

  Future<void> _umschalten() async {
    setState(() => _meldung = null);
    if (_an) {
      await widget.sitzung.biometrieAusschalten();
      if (mounted) setState(() => _an = false);
      return;
    }
    final ergebnis = await showDialog<String>(
      context: context,
      builder: (_) => _PinDialog(sitzung: widget.sitzung),
    );
    if (!mounted || ergebnis == null) return;
    setState(() => _an = ergebnis == _PinDialog.eingeschaltet);
    if (ergebnis == _PinDialog.pinFalsch) {
      setState(() => _meldung = 'Die PIN ist falsch.');
    }
    if (ergebnis == _PinDialog.nichtMoeglich) {
      setState(
        () => _meldung =
            'Biometrie konnte nicht eingeschaltet werden. Bitte versuche es '
            'später noch einmal.',
      );
    }
  }

  Future<void> _abmelden() async {
    if (_laeuft) return;
    setState(() {
      _laeuft = true;
      _meldung = null;
    });
    final ergebnis = await widget.sitzung.abmelden();
    if (!mounted) return;
    setState(() {
      _laeuft = false;
      _meldung = switch (ergebnis) {
        AbmeldeErgebnis.erledigt => null,
        AbmeldeErgebnis.keineVerbindung =>
          'Keine Verbindung. Abmelden geht nur mit Internet; du bleibst '
              'angemeldet.',
        AbmeldeErgebnis.fehlgeschlagen =>
          'Abmelden hat nicht geklappt. Du bleibst angemeldet. Bitte '
              'versuche es später erneut.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return seitenGeruest(
      titel: 'Einstellungen',
      kinder: [
        SwitchListTile(
          key: const Key('biometrie'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Mit Fingerabdruck oder Gesicht entsperren'),
          subtitle: _verfuegbar
              ? null
              : const Text('Auf diesem Gerät nicht verfügbar.'),
          value: _an,
          onChanged: _verfuegbar ? (_) => _umschalten() : null,
        ),
        if (_meldung != null) meldungsBox(context, _meldung!),
        OutlinedButton(
          key: const Key('abmelden'),
          onPressed: _laeuft ? null : _abmelden,
          child: const Text('Abmelden'),
        ),
      ],
    );
  }
}

/// Fragt die PIN ab, bevor die Biometrie eingeschaltet wird (REQ-002 K5).
class _PinDialog extends StatefulWidget {
  const new({required this.sitzung});

  final Sitzung sitzung;

  /// Ergebnis: Biometrie ist jetzt eingeschaltet.
  static const String eingeschaltet = 'ein';

  /// Ergebnis: PIN richtig, aber Biometrie nicht einschaltbar.
  static const String nichtMoeglich = 'nicht-moeglich';

  /// Ergebnis: falsche PIN (zählt als Fehlversuch, REQ-002 K15).
  static const String pinFalsch = 'pin-falsch';

  /// Ergebnis: von der Person abgebrochen.
  static const String abgebrochen = 'abgebrochen';

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _pin = TextEditingController();
  bool _laeuft = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _bestaetigen() async {
    if (_laeuft) return;
    setState(() => _laeuft = true);
    final ergebnis = await widget.sitzung.biometrieEinschalten(_pin.text);
    if (!mounted) return;
    if (ergebnis == null) {
      Navigator.of(context).pop(_PinDialog.pinFalsch);
      return;
    }
    Navigator.of(context).pop(switch (ergebnis) {
      BioErgebnis.erfolg => _PinDialog.eingeschaltet,
      BioErgebnis.abgebrochen => _PinDialog.abgebrochen,
      _ => _PinDialog.nichtMoeglich,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('PIN eingeben'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Bestätige mit deiner PIN, dass du Biometrie nutzen '
              'möchtest.',
            ),
            pinFeld(
              schluessel: const Key('pin'),
              controller: _pin,
              beschriftung: 'PIN',
              onSubmitted: (_) => _bestaetigen(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('abbrechen'),
          onPressed: () => Navigator.of(context).pop(_PinDialog.abgebrochen),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          key: const Key('bestaetigen'),
          onPressed: _laeuft ? null : _bestaetigen,
          child: const Text('Bestätigen'),
        ),
      ],
    );
  }
}
