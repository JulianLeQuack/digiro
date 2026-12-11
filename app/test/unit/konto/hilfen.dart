// Gemeinsame Testhilfen für die Konto-Tests: Attrappen für KontoApi und
// Biometrie (Art. 6: das Backend und die Plattform-Biometrie sind unter Linux
// nicht erreichbar; das Backend prüft dieselben Vertragsbeispiele) und
// Vorbelegung des geschützten Speichers.
import 'dart:ui';

import 'package:digiro/src/konto/biometrie.dart';
import 'package:digiro/src/konto/ergebnis.dart';
import 'package:digiro/src/konto/geraetespeicher.dart';
import 'package:digiro/src/konto/konto_api.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// Die PIN der Testkonten.
const testPin = '135790';

/// Prüfwert zu [testPin] (PBKDF2-HMAC-SHA256, 1 Iteration, Salz 0..15),
/// mit Python `hashlib.pbkdf2_hmac` berechnet, unabhängig von `PinHash`.
const testPinHash =
    r'pbkdf2-sha256$1$AAECAwQFBgcICQoLDA0ODw==$'
    'XwOkUpiFHM3ApwfQtajk0dq14osIAwaC3plgq11FTXk=';

/// Kontodaten der Testkonten.
const testKonto = Kontodaten(
  vorname: 'Anna-Lena',
  nachname: "O'Brien",
  email: 'anna@example.org',
  mobilnummer: '+4915112345678',
);

/// Schlüssel im geschützten Speicher (design.md, "Gerät").
const schluesselToken = 'geraete_token';
const schluesselPin = 'pin_hash';
const schluesselFehlversuche = 'pin_fehlversuche';
const schluesselBiometrie = 'biometrie_an';
const schluesselKontodaten = 'kontodaten';
const schluesselSelbstsperre = 'selbstsperre_ausstehend';

/// Belegt den geschützten Speicher wie nach einer Registrierung.
void speicherMitKonto({
  Map<String, String> zusaetzlich = const {},
  bool mitKontodaten = true,
}) {
  FlutterSecureStorage.setMockInitialValues({
    schluesselToken: 'tok-1',
    schluesselPin: testPinHash,
    schluesselFehlversuche: '0',
    if (mitKontodaten)
      schluesselKontodaten:
          '{"vorname":"Anna-Lena","nachname":"O\'Brien",'
          '"email":"anna@example.org","mobilnummer":"+4915112345678"}',
    ...zusaetzlich,
  });
}

/// Alles, was im geschützten Speicher liegt.
Future<Map<String, String>> speicherInhalt() =>
    const FlutterSecureStorage().readAll();

/// Attrappe von [KontoApi]; jede Antwort ist einstellbar, Aufrufe werden
/// mitgeschrieben.
class FakeKontoApi implements KontoApi {
  /// Antwort auf `konto`.
  Ergebnis<Kontodaten> kontoAntwort = const Erfolg(testKonto);

  /// Antworten auf `selbstSperren`, der Reihe nach; die letzte gilt weiter.
  List<Ergebnis<void>> selbstSperrenAntworten = [const Erfolg<void>(null)];

  /// Antwort auf `abmelden`.
  Ergebnis<void> abmeldenAntwort = const Erfolg<void>(null);

  /// Antwort auf `sperrLinkAnfordern`.
  Ergebnis<void> sperrLinkAntwort = const Erfolg<void>(null);

  /// Antwort auf `rechtstexte`.
  Ergebnis<Rechtstexte> rechtstexteAntwort = const Erfolg(
    Rechtstexte(
      nutzungsbedingungen: Rechtstext(
        version: 'NB-1',
        url: 'https://digiro.example/nutzungsbedingungen',
      ),
      datenschutz: Rechtstext(
        version: 'DS-1',
        url: 'https://digiro.example/datenschutz',
      ),
    ),
  );

  /// Aufrufe als `name:argument`.
  final List<String> aufrufe = [];

  /// Wie oft `selbstSperren` aufgerufen wurde.
  int get selbstSperrenAufrufe =>
      aufrufe.where((a) => a.startsWith('selbstSperren')).length;

  @override
  Future<Ergebnis<Kontodaten>> konto(String token) async {
    aufrufe.add('konto:$token');
    return kontoAntwort;
  }

  @override
  Future<Ergebnis<void>> selbstSperren(String token) async {
    aufrufe.add('selbstSperren:$token');
    final n = selbstSperrenAufrufe - 1;
    return selbstSperrenAntworten[n < selbstSperrenAntworten.length
        ? n
        : selbstSperrenAntworten.length - 1];
  }

  @override
  Future<Ergebnis<void>> abmelden(String token) async {
    aufrufe.add('abmelden:$token');
    return abmeldenAntwort;
  }

  @override
  Future<Ergebnis<void>> sperrLinkAnfordern(String email) async {
    aufrufe.add('sperrLinkAnfordern:$email');
    return sperrLinkAntwort;
  }

  @override
  Future<Ergebnis<Rechtstexte>> rechtstexte() async => rechtstexteAntwort;

  /// Der richtige Code der Attrappe, andere Codes sind falsch.
  static const richtigerCode = '123456';

  /// Antwort auf `registrieren`.
  Ergebnis<String> registrierenAntwort = const Erfolg('vorgang-1');

  /// Antwort auf `anmelden`.
  Ergebnis<String> anmeldenAntwort = const Erfolg('vorgang-2');

  /// Antworten auf `neuerCode`, der Reihe nach; die letzte gilt weiter.
  List<Ergebnis<void>> neuerCodeAntworten = [const Erfolg<void>(null)];

  /// Antworten auf `bestaetige`, der Reihe nach, solange welche da sind;
  /// danach gilt die Regel: [richtigerCode] stimmt, alles andere ist falsch.
  List<Ergebnis<Bestaetigt>> bestaetigeAntworten = [];

  /// Antworten auf `abschliessen`, der Reihe nach; die letzte gilt weiter.
  List<Ergebnis<Bindung>> abschliessenAntworten = [
    const Erfolg(Bindung(geraeteToken: 't-neu', konto: testKonto)),
  ];

  /// Alle Registrierungen, die gesendet wurden.
  final List<Registrierungsdaten> registrierungen = [];

  /// Alle Anmeldungen (E-Mail-Adressen).
  final List<String> anmeldungen = [];

  /// Bestätigungen als `kanal:code`.
  final List<String> bestaetigungen = [];

  /// Abschlüsse; je Eintrag die zugestimmten Versionen (oder null).
  final List<Versionen?> abschluesse = [];

  bool _emailOk = false;
  bool _smsOk = false;

  T _reihe<T>(List<T> liste, int aufruf) =>
      liste[aufruf < liste.length ? aufruf : liste.length - 1];

  @override
  Future<Ergebnis<String>> registrieren(Registrierungsdaten d) async {
    registrierungen.add(d);
    aufrufe.add('registrieren');
    return registrierenAntwort;
  }

  @override
  Future<Ergebnis<String>> anmelden(String email) async {
    anmeldungen.add(email);
    aufrufe.add('anmelden:$email');
    return anmeldenAntwort;
  }

  @override
  Future<Ergebnis<void>> neuerCode(String vorgangId, Kanal k) {
    aufrufe.add('neuerCode:${k.name}');
    final n = aufrufe.where((a) => a.startsWith('neuerCode')).length - 1;
    return Future.value(_reihe(neuerCodeAntworten, n));
  }

  @override
  Future<Ergebnis<Bestaetigt>> bestaetige(
    String vorgangId,
    Kanal k,
    String code,
  ) async {
    bestaetigungen.add('${k.name}:$code');
    if (bestaetigeAntworten.isNotEmpty) return bestaetigeAntworten.removeAt(0);
    if (code != richtigerCode) {
      return ApiFehler(
        'code_falsch',
        details: {'kanal': k.name, 'verbleibendeVersuche': 4},
      );
    }
    if (k == Kanal.email) _emailOk = true;
    if (k == Kanal.sms) _smsOk = true;
    return Erfolg(Bestaetigt(emailBestaetigt: _emailOk, smsBestaetigt: _smsOk));
  }

  @override
  Future<Ergebnis<Bindung>> abschliessen(
    String vorgangId, {
    Versionen? zugestimmt,
  }) {
    abschluesse.add(zugestimmt);
    return Future.value(_reihe(abschliessenAntworten, abschluesse.length - 1));
  }
}

/// Speicher, der wie ein defekter Schlüsselbund wirft (REQ-003 K12).
class DefekterSpeicher extends Geraetespeicher {
  /// Wie oft `loeschen` aufgerufen wurde.
  int geloescht = 0;

  @override
  Future<String?> token() =>
      Future.error(PlatformException(code: 'kaputt', message: 'Keystore'));

  @override
  Future<void> loeschen() async => geloescht++;
}

/// Attrappe von [Biometrie].
class FakeBiometrie implements Biometrie {
  /// Ergebnis von `verfuegbar`.
  bool istVerfuegbar = true;

  /// Ergebnis von `einschalten`.
  BioErgebnis einschaltenErgebnis = BioErgebnis.erfolg;

  /// Ergebnis von `entsperren`.
  BioErgebnis entsperrenErgebnis = BioErgebnis.erfolg;

  /// Aufrufe der Methoden.
  final List<String> aufrufe = [];

  @override
  Future<bool> verfuegbar() async => istVerfuegbar;

  @override
  Future<BioErgebnis> einschalten() async {
    aufrufe.add('einschalten');
    return einschaltenErgebnis;
  }

  @override
  Future<BioErgebnis> entsperren() async {
    aufrufe.add('entsperren');
    return entsperrenErgebnis;
  }

  @override
  Future<void> ausschalten() async {
    aufrufe.add('ausschalten');
  }
}

/// Die App geht in den Hintergrund (inactive, hidden, paused).
void inHintergrund(TestWidgetsFlutterBinding b) {
  [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ].forEach(b.handleAppLifecycleStateChanged);
}

/// Die App kommt zurück (hidden, inactive, resumed).
void zurueck(TestWidgetsFlutterBinding b) {
  [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ].forEach(b.handleAppLifecycleStateChanged);
}
