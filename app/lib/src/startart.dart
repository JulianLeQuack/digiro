import 'package:digiro/src/demo/demo_konto_api.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/http_konto_api.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Wie die App startet (REQ-020 K1 bis K5, design.md von demo).
sealed class Startart {
  const new();
}

/// Demo-Modus ohne Backend.
final class DemoStart extends Startart {
  /// Erstellt die Startart.
  const new();
}

/// Mit dem Backend unter [url].
final class BackendStart extends Startart {
  /// Erstellt die Startart.
  const new(this.url);

  /// Basis-URL des Backends.
  final Uri url;
}

/// Bestimmt die Startart aus den Build-Schaltern `DIGIRO_DEMO` ([demo]) und
/// `DIGIRO_API_URL` ([apiUrl]).
///
/// Wirft `StateError` mit dem Grund, wenn die App nicht starten darf. Die
/// Adresse selbst steht nie in der Meldung.
Startart startartBestimmen({required String demo, required String apiUrl}) {
  if (demo == 'true') {
    if (apiUrl.isNotEmpty) {
      throw StateError(
        'DIGIRO_DEMO=true und DIGIRO_API_URL schließen sich aus; '
        'für die Demo DIGIRO_API_URL weglassen.',
      );
    }
    return const DemoStart();
  }
  if (demo.isNotEmpty && demo != 'false') {
    throw StateError('DIGIRO_DEMO muss true oder false sein.');
  }
  final url = Uri.tryParse(apiUrl);
  if (url == null || url.scheme != 'https' || url.host.isEmpty) {
    // Ohne gültige HTTPS-Adresse darf die App nicht starten (Artikel 8:
    // Daten nur verschlüsselt übertragen).
    throw StateError(
      'DIGIRO_API_URL fehlt oder ist keine https-Adresse; '
      'mit --dart-define=DIGIRO_API_URL=https://… setzen.',
    );
  }
  return BackendStart(url);
}

/// Geschützter Speicher je Startart: die Demo hat einen eigenen Bereich
/// (REQ-020 K25), sonst gilt der Standard von `Geraetespeicher` (`null`).
FlutterSecureStorage? plattformSpeicherFuer(Startart start) => switch (start) {
  DemoStart() => demoPlattformSpeicher,
  BackendStart() => null,
};

/// Schnittstelle zum Backend je Startart: die Demo kommt ohne Netz aus
/// (REQ-020 K2, K12).
KontoApi apiFuer(Startart start, Geraetespeicher speicher) => switch (start) {
  DemoStart() => DemoKontoApi(speicher: speicher),
  BackendStart(:final url) => HttpKontoApi(url),
};
