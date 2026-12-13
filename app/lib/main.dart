import 'package:digiro/src/app.dart';
import 'package:digiro/src/konto/biometrie.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/http_konto_api.dart';
import 'package:digiro/src/konto/sitzung.dart';
import 'package:material_ui/material_ui.dart';

/// Basis-URL des Backends, beim Bauen gesetzt:
/// `--dart-define=DIGIRO_API_URL=https://…`.
const String _apiUrl = String.fromEnvironment('DIGIRO_API_URL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final url = Uri.tryParse(_apiUrl);
  if (url == null || url.scheme != 'https' || url.host.isEmpty) {
    // Ohne gültige HTTPS-Adresse darf die App nicht starten (Artikel 8:
    // Daten nur verschlüsselt übertragen).
    throw StateError(
      'DIGIRO_API_URL fehlt oder ist keine https-Adresse; '
      'mit --dart-define=DIGIRO_API_URL=https://… setzen.',
    );
  }
  final api = HttpKontoApi(url);
  final sitzung = Sitzung(
    api: api,
    speicher: Geraetespeicher(),
    biometrie: PlattformBiometrie(),
    jetzt: DateTime.now,
  );
  await sitzung.starten();
  runApp(DigiroApp(sitzung: sitzung, api: api));
}
