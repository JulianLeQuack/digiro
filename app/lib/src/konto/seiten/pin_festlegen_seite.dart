import 'package:digiro/src/konto/eingaben.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/gemeinsam.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// PIN zweimal festlegen, danach Konto auf dem Gerät binden (REQ-001 K19-K22).
/// [bindung] stammt aus dem Abschluss.
class PinFestlegenSeite extends StatefulWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.sitzung, required this.bindung});

  /// Sitzung, die das Konto bindet.
  final Sitzung sitzung;

  /// Token und Kontodaten aus dem Abschluss.
  final Bindung bindung;

  @override
  State<PinFestlegenSeite> createState() => _PinFestlegenSeiteState();
}

class _PinFestlegenSeiteState extends State<PinFestlegenSeite> {
  final _pin = TextEditingController();
  final _wiederholung = TextEditingController();
  bool _zweiterSchritt = false;
  String? _meldung;
  bool _laeuft = false;

  @override
  void dispose() {
    _pin.dispose();
    _wiederholung.dispose();
    super.dispose();
  }

  Future<void> _weiter() async {
    if (_laeuft) return;
    if (!_zweiterSchritt) {
      final regel = Eingaben.pruefePin(_pin.text);
      setState(() {
        _meldung = regel;
        _zweiterSchritt = regel == null;
      });
      return;
    }
    if (_wiederholung.text != _pin.text) {
      // Beide Eingaben verwerfen und von vorn beginnen (K22).
      setState(() {
        _pin.clear();
        _wiederholung.clear();
        _zweiterSchritt = false;
        _meldung =
            'Die beiden PINs stimmen nicht überein. Bitte lege die '
            'PIN neu fest.';
      });
      return;
    }
    setState(() => _laeuft = true);
    await widget.sitzung.binden(widget.bindung, _pin.text);
    if (!mounted) return;
    setState(() {
      _laeuft = false;
      if (widget.sitzung.zustand is! Entsperrt) {
        _meldung =
            'Die PIN konnte nicht gespeichert werden. Bitte melde dich '
            'neu an.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return seitenGeruest(
      titel: 'PIN festlegen',
      kinder: [
        Text(
          _zweiterSchritt
              ? 'Gib die PIN zur Bestätigung noch einmal ein.'
              : 'Lege eine PIN mit 6 Ziffern fest. Mit ihr entsperrst du die '
                    'App.',
        ),
        if (_zweiterSchritt)
          pinFeld(
            schluessel: const Key('pin-wiederholung'),
            controller: _wiederholung,
            beschriftung: 'PIN wiederholen',
          )
        else
          pinFeld(
            schluessel: const Key('pin'),
            controller: _pin,
            beschriftung: 'PIN',
          ),
        if (_meldung != null) meldungsBox(context, _meldung!),
        FilledButton(
          key: const Key('weiter'),
          onPressed: _laeuft ? null : _weiter,
          child: const Text('Weiter'),
        ),
      ],
    );
  }
}
