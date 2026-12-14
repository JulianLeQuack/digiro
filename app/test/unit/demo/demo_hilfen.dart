// Hilfen der Demo-Tests.
import 'package:digiro/src/demo/demo_konto_api.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Gültige Registrierung.
const demoRegistrierung = Registrierungsdaten(
  vorname: 'Anna-Lena',
  nachname: "O'Brien",
  email: 'anna@example.org',
  mobilnummer: '+4915112345678',
  volljaehrig: true,
  zustimmungNutzungsbedingungen: true,
  zustimmungDatenschutz: true,
  zugestimmt: Versionen(nutzungsbedingungen: 'demo', datenschutz: 'demo'),
);

/// Neue Demo mit leerem geschütztem Speicher.
DemoKontoApi neueDemo() {
  FlutterSecureStorage.setMockInitialValues({});
  return DemoKontoApi(
    speicher: Geraetespeicher(speicher: demoPlattformSpeicher),
  );
}

/// Wert eines Erfolgs; sonst Testfehler.
T wertVon<T>(Ergebnis<T> e) => switch (e) {
  Erfolg<T>(:final wert) => wert,
  _ => throw StateError('kein Erfolg: $e'),
};

/// Startet eine Registrierung und liefert die vorgangId.
Future<String> neuerVorgang(DemoKontoApi api) async {
  final e = await api.registrieren(demoRegistrierung);
  return wertVon<String>(e);
}
