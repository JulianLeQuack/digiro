import 'package:digiro/src/app.dart';
import 'package:digiro/src/demo/demo_konto_api.dart';
import 'package:digiro/src/konto/biometrie.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/http_konto_api.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:digiro/src/startart.dart';
import 'package:material_ui/material_ui.dart';

/// Basis-URL des Backends, beim Bauen gesetzt:
/// `--dart-define=DIGIRO_API_URL=https://…`.
const String _apiUrl = String.fromEnvironment('DIGIRO_API_URL');

/// Demo-Modus ohne Backend (REQ-020), beim Bauen gesetzt:
/// `--dart-define=DIGIRO_DEMO=true`. Bewusst als Text gelesen, damit
/// Tippfehler den Start verweigern statt still „aus“ zu bedeuten.
const String _demo = String.fromEnvironment('DIGIRO_DEMO');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final start = startartBestimmen(demo: _demo, apiUrl: _apiUrl);
  final Geraetespeicher speicher;
  final KontoApi api;
  switch (start) {
    case DemoStart():
      speicher = Geraetespeicher(speicher: demoPlattformSpeicher);
      api = DemoKontoApi(speicher: speicher);
    case BackendStart(:final url):
      speicher = Geraetespeicher();
      api = HttpKontoApi(url);
  }
  final sitzung = Sitzung(
    api: api,
    speicher: speicher,
    biometrie: PlattformBiometrie(),
    jetzt: DateTime.now,
  );
  await sitzung.starten();
  runApp(DigiroApp(sitzung: sitzung, api: api, demo: start is DemoStart));
}
