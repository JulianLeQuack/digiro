import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/seiten/anmelden_seite.dart';
import 'package:digiro/src/konto/seiten/gemeinsam.dart';
import 'package:digiro/src/konto/seiten/registrierung_seite.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// Startseite ohne Konto: Registrieren oder Anmelden, zeigt den Hinweis der
/// Sitzung (REQ-001, REQ-003 K12, REQ-002 K10).
class WillkommenSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.api, required this.sitzung});

  /// Schnittstelle zum Backend.
  final KontoApi api;

  /// Sitzung mit Zustand und Hinweis.
  final Sitzung sitzung;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sitzung,
      builder: (context, _) {
        final meldung = switch ((sitzung.zustand, sitzung.hinweis)) {
          (SelbstsperreAusstehend(), _) =>
            'Dieses Gerät wurde gesperrt. Melde dich neu an, sobald du '
                'online bist.',
          (_, SitzungsHinweis.bitteNeuAnmelden) =>
            'Bitte neu anmelden. Die Daten auf diesem Gerät wurden '
                'gelöscht.',
          _ => null,
        };
        return seitenGeruest(
          titel: 'Digiro',
          kinder: [
            const Text(
              'Zahle direkt von deinem Girokonto, ohne Umweg über ein '
              'weiteres Guthaben.',
            ),
            if (meldung != null) meldungsBox(context, meldung),
            FilledButton(
              key: const Key('registrieren'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      RegistrierungSeite(api: api, sitzung: sitzung),
                ),
              ),
              child: const Text('Registrieren'),
            ),
            OutlinedButton(
              key: const Key('anmelden'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AnmeldenSeite(api: api, sitzung: sitzung),
                ),
              ),
              child: const Text('Anmelden'),
            ),
          ],
        );
      },
    );
  }
}
