import 'dart:async';

import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/anmelden_seite.dart';
import 'package:digiro/src/konto/seiten/gemeinsam.dart';
import 'package:digiro/src/konto/seiten/pin_festlegen_seite.dart';
import 'package:digiro/src/konto/seiten/zustimmung_erneuern_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// Eingabe der beiden Codes eines Vorgangs, neuer Code, Abschluss
/// (REQ-001 K13-K18, K24, K25, K30; REQ-019 K1-K10). [zugestimmt] ist bei der
/// Anmeldung null.
class CodesSeite extends StatefulWidget {
  /// Erstellt die Seite.
  const new({
    super.key,
    required this.api,
    required this.sitzung,
    required this.vorgangId,
    required this.zugestimmt,
  });

  /// Schnittstelle zum Backend.
  final KontoApi api;

  /// Sitzung (Uhr und Weitergabe an die PIN-Seite).
  final Sitzung sitzung;

  /// Vorgang von Registrierung oder Anmeldung.
  final String vorgangId;

  /// Zugestimmte Fassungen der Rechtstexte; bei der Anmeldung null.
  final Versionen? zugestimmt;

  @override
  State<CodesSeite> createState() => _CodesSeiteState();
}

class _CodesSeiteState extends State<CodesSeite> {
  final _email = TextEditingController();
  final _sms = TextEditingController();
  bool _emailBestaetigt = false;
  bool _smsBestaetigt = false;
  String? _meldung;
  bool _zurAnmeldung = false;
  bool _neuStarten = false;
  Future<void> Function()? _wiederhole;
  bool _laeuft = false;
  late Versionen? _zugestimmt = widget.zugestimmt;

  @override
  void dispose() {
    _email.dispose();
    _sms.dispose();
    super.dispose();
  }

  DateTime get _jetzt => widget.sitzung.jetzt();

  void _melde(String text, {Future<void> Function()? wiederhole}) {
    setState(() {
      _meldung = text;
      _wiederhole = wiederhole;
    });
  }

  void _loescheMeldung() {
    _meldung = null;
    _wiederhole = null;
    _zurAnmeldung = false;
    _neuStarten = false;
  }

  /// Gemeinsame Behandlung von Fehlern, die jede Aktion treffen kann.
  void _fehler(Ergebnis<Object?> e, Future<void> Function() wiederhole) {
    if (e is ApiFehler<Object?> && e.code == 'vorgang_unbekannt') {
      setState(() {
        _meldung =
            'Dieser Vorgang ist abgelaufen oder unbekannt. Bitte starte '
            'neu.';
        _neuStarten = true;
        _wiederhole = null;
      });
      return;
    }
    _melde(meldungZu(e, _jetzt), wiederhole: wiederhole);
  }

  Future<void> _pruefen(Kanal kanal) async {
    if (_laeuft) return;
    final feld = kanal == Kanal.email ? _email : _sms;
    final code = feld.text.trim();
    setState(() {
      _laeuft = true;
      _loescheMeldung();
    });
    final e = await widget.api.bestaetige(widget.vorgangId, kanal, code);
    if (!mounted) return;
    setState(() => _laeuft = false);

    if (e is Erfolg<Bestaetigt>) {
      setState(() {
        _emailBestaetigt = e.wert.emailBestaetigt;
        _smsBestaetigt = e.wert.smsBestaetigt;
      });
      if (_emailBestaetigt && _smsBestaetigt) await _abschliessen();
      return;
    }
    if (e is ApiFehler<Bestaetigt>) {
      switch (e.code) {
        case 'code_falsch':
          final n = e.details['verbleibendeVersuche'];
          _melde(
            n == 1
                ? 'Der Code ist falsch. Noch 1 Versuch.'
                : 'Der Code ist falsch. Noch $n Versuche.',
          );
          return;
        case 'code_ungueltig':
          _melde(
            e.details['grund'] == 'abgelaufen'
                ? 'Der Code ist abgelaufen. Bitte fordere einen neuen Code '
                      'an.'
                : 'Zu viele falsche Eingaben. Bitte fordere einen neuen '
                      'Code an.',
          );
          return;
        case 'mobilnummer_vergeben':
          setState(() {
            _meldung =
                'Zu dieser Mobilnummer gibt es schon ein Konto. Bitte nutze '
                'die Anmeldung.';
            _zurAnmeldung = true;
          });
          return;
      }
    }
    _fehler(e, () => _pruefen(kanal));
  }

  Future<void> _neuerCode(Kanal kanal) async {
    if (_laeuft) return;
    setState(() {
      _laeuft = true;
      _loescheMeldung();
    });
    final e = await widget.api.neuerCode(widget.vorgangId, kanal);
    if (!mounted) return;
    setState(() => _laeuft = false);
    if (e is Erfolg<void>) {
      (kanal == Kanal.email ? _email : _sms).clear();
      return;
    }
    _fehler(e, () => _neuerCode(kanal));
  }

  Future<void> _abschliessen() async {
    setState(() => _laeuft = true);
    final e = await widget.api.abschliessen(
      widget.vorgangId,
      zugestimmt: _zugestimmt,
    );
    if (!mounted) return;
    setState(() => _laeuft = false);

    if (e is Erfolg<Bindung>) {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              PinFestlegenSeite(sitzung: widget.sitzung, bindung: e.wert),
        ),
      );
      return;
    }
    if (e is ApiFehler<Bindung>) {
      if (e.code == 'konto_existiert') {
        setState(() {
          _meldung =
              'Zu dieser Adresse oder Nummer gibt es schon ein Konto. Bitte '
              'nutze die Anmeldung.';
          _zurAnmeldung = true;
        });
        return;
      }
      if (e.code == 'zustimmung_veraltet') {
        final aktuell = rechtstexteAusDetails(e.details['aktuell']);
        if (aktuell != null) {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ZustimmungErneuernSeite(
                aktuell: aktuell,
                onZugestimmt: (v) {
                  Navigator.of(context).pop();
                  _zugestimmt = v;
                  unawaited(_abschliessen());
                },
              ),
            ),
          );
          return;
        }
      }
    }
    _fehler(e, _abschliessen);
  }

  Widget _kanal({
    required Kanal kanal,
    required String titel,
    required TextEditingController controller,
    required bool bestaetigt,
  }) {
    final name = kanal.name;
    if (bestaetigt) return Text('$titel: bestätigt');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        beschriftet(
          'Code aus $titel',
          TextField(
            key: Key('code-$name'),
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Code aus $titel'),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: Key('pruefen-$name'),
          onPressed: _laeuft ? null : () => _pruefen(kanal),
          child: Text('Code aus $titel prüfen'),
        ),
        TextButton(
          key: Key('neuer-code-$name'),
          onPressed: _laeuft ? null : () => _neuerCode(kanal),
          child: const Text('Neuen Code anfordern'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return seitenGeruest(
      titel: 'Codes bestätigen',
      kinder: [
        const Text(
          'Wir haben dir einen Code per E-Mail und einen per SMS geschickt. '
          'Gib beide Codes ein.',
        ),
        _kanal(
          kanal: Kanal.email,
          titel: 'der E-Mail',
          controller: _email,
          bestaetigt: _emailBestaetigt,
        ),
        _kanal(
          kanal: Kanal.sms,
          titel: 'der SMS',
          controller: _sms,
          bestaetigt: _smsBestaetigt,
        ),
        if (_meldung != null) meldungsBox(context, _meldung!),
        if (_wiederhole != null)
          OutlinedButton(
            key: const Key('erneut'),
            onPressed: _laeuft ? null : _wiederhole,
            child: const Text('Erneut versuchen'),
          ),
        if (_zurAnmeldung)
          FilledButton(
            key: const Key('zur-anmeldung'),
            onPressed: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) =>
                    AnmeldenSeite(api: widget.api, sitzung: widget.sitzung),
              ),
            ),
            child: const Text('Zur Anmeldung'),
          ),
        if (_neuStarten)
          FilledButton(
            key: const Key('neu-starten'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Neu starten'),
          ),
      ],
    );
  }
}
