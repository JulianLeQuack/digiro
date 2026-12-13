import 'package:digiro/src/konto/seiten/einstellungen_seite.dart';
import 'package:digiro/src/konto/seiten/gemeinsam.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// Startseite mit Kontodaten und Hinweis "Keine Verbindung" (REQ-002 K12,
/// K13).
class StartSeite extends StatelessWidget {
  /// Erstellt die Seite.
  const new({super.key, required this.sitzung});

  /// Sitzung mit den Kontodaten.
  final Sitzung sitzung;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: sitzung,
      builder: (context, _) {
        final konto = sitzung.kontodaten;
        final zustand = sitzung.zustand;
        final offline = zustand is Entsperrt && zustand.offline;
        return seitenGeruest(
          titel: 'Digiro',
          aktionen: [
            IconButton(
              key: const Key('einstellungen'),
              tooltip: 'Einstellungen',
              icon: const Icon(Icons.settings),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EinstellungenSeite(sitzung: sitzung),
                ),
              ),
            ),
          ],
          kinder: [
            if (offline)
              meldungsBox(
                context,
                sitzung.hinweis == SitzungsHinweis.dienstNichtErreichbar
                    ? 'Dienst gerade nicht erreichbar. Angezeigt werden die '
                          'zuletzt geladenen Daten.'
                    : 'Keine Verbindung. Angezeigt werden die zuletzt '
                          'geladenen Daten.',
              ),
            if (konto != null) ...[
              Text(
                'Hallo ${konto.vorname}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text('Name: ${konto.vorname} ${konto.nachname}'),
              Text('E-Mail: ${konto.email}'),
              Text('Mobilnummer: ${konto.mobilnummer}'),
            ] else
              const Text('Es sind noch keine Kontodaten gespeichert.'),
          ],
        );
      },
    );
  }
}
