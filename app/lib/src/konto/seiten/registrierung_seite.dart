import 'dart:async';

import 'package:digiro/src/konto/eingaben.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/codes_seite.dart';
import 'package:digiro/src/konto/seiten/gemeinsam.dart';
import 'package:digiro/src/konto/seiten/zustimmung_erneuern_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// Formular der Registrierung mit Rechtstexten, Feldprüfung und Start der
/// Codes (REQ-001 K1-K12, K26, K28, K30, K31).
class RegistrierungSeite extends StatefulWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.api, required this.sitzung});

  /// Schnittstelle zum Backend.
  final KontoApi api;

  /// Sitzung (Uhr und Weitergabe an die folgenden Seiten).
  final Sitzung sitzung;

  @override
  State<RegistrierungSeite> createState() => _RegistrierungSeiteState();
}

class _RegistrierungSeiteState extends State<RegistrierungSeite> {
  final _vorname = TextEditingController();
  final _nachname = TextEditingController();
  final _email = TextEditingController();
  final _mobil = TextEditingController();
  bool _volljaehrig = false;
  bool _nutzungsbedingungen = false;
  bool _datenschutz = false;

  Rechtstexte? _texte;
  String? _meldung;
  Map<String, String> _fehler = {};
  Future<void> Function()? _wiederhole;
  bool _laeuft = false;

  @override
  void initState() {
    super.initState();
    unawaited(_ladeTexte());
  }

  @override
  void dispose() {
    _vorname.dispose();
    _nachname.dispose();
    _email.dispose();
    _mobil.dispose();
    super.dispose();
  }

  Future<void> _ladeTexte() async {
    final e = await widget.api.rechtstexte();
    if (!mounted) return;
    setState(() {
      if (e is Erfolg<Rechtstexte>) {
        _texte = e.wert;
        _meldung = null;
        _wiederhole = null;
      } else {
        // Auch ein 503 vor dem Backend gilt als "keine Verbindung" (K26).
        _meldung = e is ApiFehler<Rechtstexte> && e.code != 'nicht_verfuegbar'
            ? meldungZu(e, widget.sitzung.jetzt())
            : keineVerbindungText;
        _wiederhole = _ladeTexte;
      }
    });
  }

  /// Mobilnummer in E.164 mit fester Vorwahl +49, mit oder ohne führende 0.
  String _e164() {
    var n = _mobil.text.replaceAll(RegExp(r'[\s/()-]'), '');
    if (n.startsWith('0')) n = n.substring(1);
    return '+49$n';
  }

  Map<String, String> _pruefe() {
    final fehler = <String, String>{};
    void name(String feld, String wert) {
      final g = Eingaben.pruefeName(wert);
      if (g != null) fehler[feld] = grundText(feld, g);
    }

    name('vorname', _vorname.text);
    name('nachname', _nachname.text);
    final mail = Eingaben.pruefeEmail(_email.text);
    if (mail != null) fehler['email'] = grundText('email', mail);
    final mobil = Eingaben.pruefeMobilnummer(_e164());
    if (mobil != null) fehler['mobilnummer'] = grundText('mobilnummer', mobil);
    if (!_volljaehrig) {
      fehler['volljaehrig'] = grundText('volljaehrig', 'fehlt');
    }
    if (!_nutzungsbedingungen) {
      fehler['zustimmungNutzungsbedingungen'] = grundText(
        'zustimmungNutzungsbedingungen',
        'fehlt',
      );
    }
    if (!_datenschutz) {
      fehler['zustimmungDatenschutz'] = grundText(
        'zustimmungDatenschutz',
        'fehlt',
      );
    }
    return fehler;
  }

  Future<void> _weiter() async {
    final fehler = _pruefe();
    setState(() => _fehler = fehler);
    if (fehler.isNotEmpty) return;
    final texte = _texte;
    if (texte == null) {
      setState(() {
        _meldung = keineVerbindungText;
        _wiederhole = _ladeTexte;
      });
      return;
    }
    await _registriere(
      Versionen(
        nutzungsbedingungen: texte.nutzungsbedingungen.version,
        datenschutz: texte.datenschutz.version,
      ),
    );
  }

  Future<void> _registriere(Versionen versionen) async {
    if (_laeuft) return;
    setState(() {
      _laeuft = true;
      _meldung = null;
    });
    final e = await widget.api.registrieren(
      Registrierungsdaten(
        vorname: _vorname.text.trim(),
        nachname: _nachname.text.trim(),
        email: _email.text.trim(),
        mobilnummer: _e164(),
        volljaehrig: _volljaehrig,
        zustimmungNutzungsbedingungen: _nutzungsbedingungen,
        zustimmungDatenschutz: _datenschutz,
        zugestimmt: versionen,
      ),
    );
    if (!mounted) return;
    setState(() => _laeuft = false);

    if (e is Erfolg<String>) {
      setState(() => _wiederhole = null);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CodesSeite(
            api: widget.api,
            sitzung: widget.sitzung,
            vorgangId: e.wert,
            zugestimmt: versionen,
          ),
        ),
      );
      return;
    }
    if (e is ApiFehler<String> && e.code == 'eingabe_ungueltig') {
      setState(() {
        _wiederhole = null;
        _fehler = {
          for (final f in e.felder.entries) f.key: grundText(f.key, f.value),
        };
      });
      return;
    }
    if (e is ApiFehler<String> && e.code == 'zustimmung_veraltet') {
      final aktuell = rechtstexteAusDetails(e.details['aktuell']);
      if (aktuell != null) {
        await _zustimmungErneuern(aktuell);
        return;
      }
    }
    setState(() {
      _meldung = meldungZu(e, widget.sitzung.jetzt());
      _wiederhole = () => _registriere(versionen);
    });
  }

  Future<void> _zustimmungErneuern(Rechtstexte aktuell) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ZustimmungErneuernSeite(
          aktuell: aktuell,
          onZugestimmt: (v) {
            Navigator.of(context).pop();
            setState(() => _texte = aktuell);
            unawaited(_registriere(v));
          },
        ),
      ),
    );
  }

  Widget _text(
    String schluessel,
    TextEditingController c,
    String beschriftung, {
    TextInputType? art,
    String? vorwahl,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        beschriftet(
          beschriftung,
          TextField(
            key: Key(schluessel),
            controller: c,
            keyboardType: art,
            decoration: InputDecoration(
              labelText: beschriftung,
              prefixText: vorwahl,
            ),
          ),
        ),
        feldFehler(context, schluessel, _fehler[schluessel]),
      ],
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
        feldFehler(context, schluessel, _fehler[schluessel]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final nb = _texte?.nutzungsbedingungen;
    final ds = _texte?.datenschutz;
    return seitenGeruest(
      titel: 'Registrieren',
      kinder: [
        const Text(
          'Gib deinen Namen genau so ein, wie bei deinem Girokonto, damit '
          'Zahlungen richtig zugeordnet werden können.',
        ),
        _text('vorname', _vorname, 'Vorname'),
        _text('nachname', _nachname, 'Nachname'),
        _text(
          'email',
          _email,
          'E-Mail-Adresse',
          art: TextInputType.emailAddress,
        ),
        _text(
          'mobilnummer',
          _mobil,
          'Mobilnummer',
          art: TextInputType.phone,
          vorwahl: '+49 ',
        ),
        _haken(
          'volljaehrig',
          'Ich bin mindestens 18 Jahre alt.',
          wert: _volljaehrig,
          geaendert: (v) => _volljaehrig = v,
        ),
        _haken(
          'zustimmungNutzungsbedingungen',
          nb == null
              ? 'Ich akzeptiere die Nutzungsbedingungen.'
              : 'Ich akzeptiere die Nutzungsbedingungen (Version '
                    '${nb.version}).',
          url: nb?.url,
          wert: _nutzungsbedingungen,
          geaendert: (v) => _nutzungsbedingungen = v,
        ),
        _haken(
          'zustimmungDatenschutz',
          ds == null
              ? 'Ich habe den Datenschutzhinweis zur Kenntnis genommen.'
              : 'Ich habe den Datenschutzhinweis zur Kenntnis genommen '
                    '(Version ${ds.version}).',
          url: ds?.url,
          wert: _datenschutz,
          geaendert: (v) => _datenschutz = v,
        ),
        if (_meldung != null) meldungsBox(context, _meldung!),
        FilledButton(
          key: const Key('weiter'),
          onPressed: _laeuft ? null : _weiter,
          child: const Text('Weiter'),
        ),
        if (_wiederhole != null)
          OutlinedButton(
            key: const Key('erneut'),
            onPressed: _laeuft ? null : _wiederhole,
            child: const Text('Erneut versuchen'),
          ),
      ],
    );
  }
}
