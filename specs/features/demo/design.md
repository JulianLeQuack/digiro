# Design: Demo-Modus der App

Umsetzt: REQ-020

## Ansatz
Ein Build-Schalter `--dart-define=DIGIRO_DEMO=true` wählt beim Start statt `HttpKontoApi` eine neue `DemoKontoApi`, die die bestehende Schnittstelle `KontoApi` (ADR 0006) im Speicher und ohne Netz erfüllt. `Sitzung`, Seiten und PIN-Logik bleiben unverändert; die Demo durchläuft also genau den Code, den auch die echte App nutzt. Die Entscheidung, wie gestartet wird, wandert aus `main.dart` in eine reine, testbare Funktion `startartBestimmen`. Der geschützte Speicher der Demo ist ein eigener Bereich von `flutter_secure_storage`, damit Demo und echte App sich auf einem Gerät nie gegenseitig Daten lesen oder löschen. `DigiroApp` bekommt einen Schalter `demo`, der über `MaterialApp.builder` einen Hinweisstreifen über allen Seiten und Dialogen einblendet und den App-Titel auf „Digiro Demo“ setzt.

Betroffene Dateien (App): neu `lib/src/startart.dart`, `lib/src/demo/demo_konto_api.dart`, `lib/src/demo/demo_hinweis.dart`; geändert `lib/main.dart`, `lib/src/app.dart`, `Makefile` (Target `build-demo`). Backend: keine Änderung.

Abgrenzung zu `FakeKontoApi` (`test/unit/konto/hilfen.dart`): Die Attrappe ist Testcode, frei einstellbar und schreibt Aufrufe mit; sie darf nicht in die App gelangen. `DemoKontoApi` ist Produktcode mit festem Verhalten. Keine der beiden ersetzt die andere: Fehlerfälle der Seiten werden weiter mit `FakeKontoApi` getestet, die Demo nicht als Attrappe für andere Tests verwendet.

## Schnittstellen und Verträge

### Build-Schalter und Start (K1 bis K5)
```dart
// lib/src/startart.dart
sealed class Startart { const new(); }
final class DemoStart extends Startart { const new(); }
final class BackendStart extends Startart { const new(this.url); final Uri url; }

/// Wirft StateError mit Grund (für Entwickler), wenn nicht gestartet werden darf.
Startart startartBestimmen({required String demo, required String apiUrl});
```
`main.dart` liest `String.fromEnvironment('DIGIRO_DEMO')` (bewusst als Text, nicht als `bool.fromEnvironment`, damit Tippfehler wie `ja` oder `1` erkannt werden) und `String.fromEnvironment('DIGIRO_API_URL')` und ruft die Funktion auf.

| `demo` | `apiUrl` | Ergebnis | REQ-020 |
|---|---|---|---|
| `''` oder `false` | https-Adresse mit Host | `BackendStart(url)` (wie heute) | K1 |
| `''` oder `false` | leer, kein https oder ohne Host | `StateError` (Text wie heute) | K3 |
| `true` | leer | `DemoStart` | K2 |
| `true` | nicht leer (auch nur Leerzeichen) | `StateError('DIGIRO_DEMO=true und DIGIRO_API_URL schließen sich aus')` | K4 |
| jeder andere Wert | beliebig | `StateError('DIGIRO_DEMO muss true oder false sein')` | K5 |

Der Wert von `apiUrl` erscheint nicht in der Fehlermeldung (keine Konfigurationswerte in Logs).

Die Verdrahtung je Startart liegt ebenfalls als reine Funktionen in `startart.dart`, damit sie testbar ist: `plattformSpeicherFuer(start)` (Demo: `demoPlattformSpeicher`, sonst `null` = Standard) und `apiFuer(start, speicher)` (Demo: `DemoKontoApi`, sonst `HttpKontoApi`). `main.dart` setzt nur noch zusammen; bei `DemoStart` entspricht das:
```dart
final speicher = Geraetespeicher(speicher: demoPlattformSpeicher);
final api = DemoKontoApi(speicher: speicher);
// Sitzung wie bisher mit PlattformBiometrie und DateTime.now
runApp(DigiroApp(sitzung: sitzung, api: api, demo: true));
```

### Demo-Speicherbereich (K25)
In `demo_konto_api.dart`: `const FlutterSecureStorage demoPlattformSpeicher` mit denselben Schutzoptionen wie `Geraetespeicher._plattformSpeicher` (`KeychainAccessibility.unlocked_this_device`) plus eigenem Bereich: `IOSOptions(accountName: 'digiro_demo')`, `AndroidOptions(storageNamespace: 'digiro_demo')` (in 11.x ersetzt `storageNamespace` das entfernte `sharedPreferencesName` und trennt Daten, Schlüssel-Aliasse und Konfiguration). `Geraetespeicher` nimmt den Speicher schon heute als Parameter an und bleibt unverändert; `loeschen()` (`deleteAll`) wirkt damit nur im Demo-Bereich.

### `DemoKontoApi implements KontoApi` (K11 bis K21, K26)
```dart
class DemoKontoApi implements KontoApi {
  new({required Geraetespeicher speicher});
  static const String code = '123456';
  static const String geraeteToken = 'demo-geraet';
  static const int maxFehlversuche = 5;
}
```
Kein Import von `dart:io` oder einem HTTP-Paket; kein Logging. Vorgänge liegen in einer `Map<String, _Vorgang>` (`kontodaten`, je Kanal `fehlversuche` und `bestaetigt`); IDs `demo-1`, `demo-2`, …

| Methode | Verhalten | REQ-020 |
|---|---|---|
| `rechtstexte()` | `Erfolg`, Versionen `demo`, URLs `https://digiro.invalid/demo/nutzungsbedingungen` und `…/datenschutz` (`.invalid` ist nach RFC 2606 nie auflösbar) | K20 |
| `registrieren(d)` | Prüft mit `Eingaben.pruefeName/-Email/-Mobilnummer` sowie Volljährigkeit und Zustimmungen; Fehler: `ApiFehler('eingabe_ungueltig', felder: {feld: grund})` mit Feldnamen wie im Vertrag; sonst neuer Vorgang mit den Angaben aus `d`, `Erfolg(id)` | K17, K18 |
| `anmelden(email)` | `pruefeEmail`; Fehler wie oben; sonst Vorgang mit Beispielkonto `Erika Mustermann`, eingegebener E-Mail, Mobilnummer `+4915100000000`, `Erfolg(id)` | K17, K19 |
| `neuerCode(id, k)` | unbekannte ID: `ApiFehler('vorgang_unbekannt')`; sonst `fehlversuche[k] = 0`, `Erfolg` (keine Wartezeit, kein Versand) | K16 |
| `bestaetige(id, k, c)` | unbekannte ID: `vorgang_unbekannt`; `fehlversuche[k] >= 5`: `ApiFehler('code_ungueltig', details: {kanal, grund: 'zu_viele_versuche'})`; `c != code`: `fehlversuche[k]++`, `ApiFehler('code_falsch', details: {kanal, verbleibendeVersuche: 5 - fehlversuche[k]})`; sonst `bestaetigt[k] = true`, `Erfolg(Bestaetigt(…))`. Gleiche Reihenfolge wie `KontoDienst` im Backend | K13 bis K15 |
| `abschliessen(id, zugestimmt:)` | unbekannte ID: `vorgang_unbekannt`; nicht beide Kanäle bestätigt: `ApiFehler('nicht_bestaetigt')`; sonst Vorgang entfernen, `Erfolg(Bindung(geraeteToken, kontodaten))` | K18, K19 |
| `konto(token)` | `token != geraeteToken`: `NichtGebunden` (Sitzung löscht und zeigt „Bitte neu anmelden“); sonst `Erfolg(await speicher.kontodaten() ?? Beispielkonto)` | K24, K26 |
| `abmelden(token)`, `selbstSperren(token)` | `Erfolg` (Sitzung löscht alle Demo-Daten) | K22, K23 |
| `sperrLinkAnfordern(email)` | `pruefeEmail`; Fehler wie oben; sonst `Erfolg`, nichts wird gesendet | K21 |

Vertrag: Jede `ApiFehler`-Antwort der Demo verwendet einen Fehlercode und Detailschlüssel, die in `vertraege/konto.json` vorkommen (Vertragstest T1).

### Kennzeichnung (K6 bis K10)
- `DigiroApp({…, bool demo = false})`. Bei `demo`: `title: 'Digiro Demo'` (Android übernimmt den Titel in die App-Übersicht, K9) und `builder: (context, kind) => Column(children: [const DemoHinweis(), Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: kind!))])`. Weil `builder` den Navigator umschließt, liegen alle Seiten und Dialoge unterhalb des Streifens (K6). Der Navigator steckt in einem eigenen `Semantics(container: true)`, weil Dialoge per `BlockSemantics` sonst alles davor Gemalte im selben Container für Screenreader ausblenden würden (K7). Ohne `demo` bleibt `builder` `null` und der Titel `Digiro` (K10).
- `DemoHinweis` (`lib/src/demo/demo_hinweis.dart`, `Key('demo_hinweis')`): `Material` in Bernstein (`Colors.amber`) mit schwarzem Text (Kontrast über 4,5:1), `SafeArea(bottom: false)`, Text `Demo: Es wird nichts gesendet. Bestätigungscode 123456` ohne `maxLines`, bricht bei großer Schrift um (K8). `Semantics(container: true)` macht ihn zu einem eigenen, vorlesbaren Element (K7); keine `liveRegion`, damit er nicht bei jedem Seitenwechsel erneut angesagt wird.
- Verworfen: Flutters `Banner` (Eckband wie das Debug-Band): kleiner gedrehter Text, wächst nicht mit der Schriftgröße, verdeckt Inhalt und wird nicht vorgelesen (verletzt K7, K8).

### Make-Target
`build-demo: cd app && $(FLUTTER) build apk --release --dart-define=DIGIRO_DEMO=true` (braucht Android-SDK, keine Secrets, keine URL; nicht Teil von `check`). Grundlage für die spätere Vorab-Version pro PR und für die manuelle Prüfung.

## Datenmodell
Keine Änderung am Backend oder am Vertrag. In der App: Vorgänge der Demo nur im Arbeitsspeicher (nach einem Neustart weg; die Seiten beginnen dann ohnehin auf der Willkommensseite). Geräte-Token `demo-geraet`, PIN-Prüfwert, Fehlversuche, Biometrie-Merker und Kontodaten legt die unveränderte `Sitzung` wie bisher im geschützten Speicher ab, aber im Demo-Bereich (K24, K25).

## Fehlerbehandlung
| Fehlerfall | Erkennung | Reaktion | REQ |
|---|---|---|---|
| Kein Demo-Schalter, keine gültige https-Adresse | `startartBestimmen` | `StateError` vor `runApp`, Text wie heute | 020 K3 |
| Demo-Schalter und Backend-Adresse zugleich | `startartBestimmen`: `demo == 'true'` und `apiUrl` nicht leer | `StateError` mit Grund, ohne die Adresse zu nennen | 020 K4 |
| Demo-Schalter mit ungültigem Wert | `startartBestimmen`: Wert nicht `''`, `true`, `false` | `StateError` mit erlaubten Werten | 020 K5 |
| Falscher Code | `bestaetige`: `c != code` | `code_falsch` mit verbleibenden Versuchen; bestehende Meldung der Code-Seite | 020 K14 |
| Fünf falsche Codes | `fehlversuche[k] >= 5` | `code_ungueltig`/`zu_viele_versuche`; Seite bietet neuen Code an | 020 K15 |
| Ungültige Eingaben | Seiten prüfen vorher mit `Eingaben`; `DemoKontoApi` prüft zusätzlich | Feld markiert, Grund genannt; Demo liefert `eingabe_ungueltig` wie das Backend | 020 K17 |
| Fünf falsche PINs | `Sitzung` (unverändert) | `selbstSperren` → `Erfolg` → alle Demo-Daten gelöscht, Willkommensseite | 020 K23 |
| Fremdes Token im Demo-Bereich (z. B. von älterer Demo-Version) | `konto(token)`: Token ≠ `demo-geraet` | `NichtGebunden` → Sitzung löscht, „Bitte neu anmelden“ | 020 K26 |
| Unbekannter Vorgang (nach Neustart oder Abschluss) | Map ohne ID | `vorgang_unbekannt` → bestehende allgemeine Meldung | 020 K11 |
| Abschluss vor beiden Codes | `bestaetigt` nicht für beide Kanäle | `nicht_bestaetigt` → bestehende allgemeine Meldung | 020 K11 |
| Geschützter Speicher defekt | Ausnahme aus `Geraetespeicher` | wie bisher `Sitzung._speicherDefekt` (REQ-003 K12) | 020 K11 |

## Sicherheit
Eingaben von außen: nur die Build-Schalter (beim Bauen) und die Eingaben in die Seiten; beide werden geprüft. Vertrauensgrenze: keine nach außen, die Demo verlässt das Gerät nicht. Schützenswert: von Testenden eingegebene echte Namen, Adressen und Nummern sowie eine auf demselben Gerät vorhandene echte Bindung.

| Bedrohung | Gegenmaßnahme |
|---|---|
| Ein Build für das echte Backend läuft versehentlich als Demo | Schalter nur zur Bauzeit als Konstante, Standard aus, nur exakt `true` schaltet ein; Tippfehler verweigern den Start (K5); Demo und Backend-Adresse zusammen verweigern den Start (K4). Kein Schalter zur Laufzeit (keine Einstellung, kein Deep-Link, keine Umgebungsvariable) |
| Demo-Build wird für die echte App gehalten oder als solche weitergegeben | Hinweis auf jeder Seite und über Dialogen (K6), „Digiro Demo“ in der App-Übersicht (K9); ein Demo-Build kann kein Backend ansprechen, also auch keine echten Konten oder Zahlungen auslösen. Restrisiko: gleicher Name auf dem Startbildschirm, bis es eine eigene App-Kennung gibt (frühestens mit Store-Veröffentlichung) |
| Fester Code 123456 als Hintertür | Der Code existiert nur in `DemoKontoApi` auf dem Gerät; das Backend kennt weder Demo-Schalter noch Demo-Code und bleibt unverändert |
| Demo löscht oder überschreibt eine echte Bindung auf demselben Gerät (heute signiert auch `release` mit dem Debug-Schlüssel, Demo und echte APK können sich also gegenseitig ersetzen) | Eigener Speicherbereich (K25), `deleteAll` nur dort. Restrisiko: Die Trennung durch das Betriebssystem ist unter Linux nicht prüfbar, deshalb manuelle Prüfung auf einem Android-Gerät |
| Echter Build findet Demo-Daten | Eigener Bereich; selbst wenn: `demo-geraet` ergibt am Backend 401 und das bestehende „Bitte neu anmelden“ |
| Personenbezogene Daten verlassen das Gerät (Art. 13) | Kein Netz in der Demo (K12, Test mit `HttpOverrides`); `DemoKontoApi` loggt nichts; Daten nur im geschützten Speicher, beim Abmelden gelöscht (K22) |
| Secrets für den Demo-Build | Keine nötig (K2); nichts im Repo |
| Demo-Code im echten Binary | Nur im Zweig `DemoStart` erzeugt und ohne Neubau nicht erreichbar. Ein manipuliertes Binary liegt außerhalb des Bedrohungsmodells, weil ein Angreifer dann ohnehin beliebigen Code ausführt |

## Test-Eigenschaften
App mit `kiri_check`.
- E1 (K14): Für jeden Text `c` ≠ `123456` (beliebige Texte, auch leer, Unicode und sechsstellige Ziffernfolgen) und jeden Kanal liefert die erste Bestätigung eines frischen Vorgangs `code_falsch` mit `verbleibendeVersuche` 4, und der Kanal bleibt unbestätigt.
- E2 (K13 bis K16): Für jede Folge aus „richtiger Code“, „falscher Code“ und „neuer Code“ je Kanal stimmt jede Antwort mit einem Modell überein: Fehlversuche seit dem letzten neuen Code `n`; `n >= 5` → `code_ungueltig`; falsch → `code_falsch` mit `5 - (n + 1)`; richtig → bestätigt.
- E3 (K1 bis K5): Für jedes Paar (`demo`, `apiUrl`) aus besonderen Werten (`''`, `true`, `false`, `TRUE`, `1`, https-/http-Adressen, Leerzeichen) und beliebigen Texten gilt: `DemoStart` genau dann, wenn `demo == 'true'` und `apiUrl` leer; `BackendStart` genau dann, wenn `demo` leer oder `false` und `apiUrl` eine https-Adresse mit Host ist; sonst `StateError`.
- E4 (K18): Für jede gültige Registrierung (Generatoren aus `eingaben_eigenschaften_test.dart`) ergibt Registrieren, beide Codes `123456` und Abschließen eine `Bindung` mit genau den eingegebenen Kontodaten und dem Token `demo-geraet`.

## Verfassungs-Check
- [x] Einfachheit (Art. 7): keine neue Abhängigkeit, keine neue Abstraktion; eine weitere Implementierung der vorhandenen `KontoApi`, ein Widget, eine reine Funktion. Keine auslösbaren Fehlerfälle.
- [x] Echt vor Attrappe (Art. 6): Demo-Tests laufen mit echter `Sitzung`, echtem `Geraetespeicher` (Plugin-Speicher wie in den bestehenden Tests) und `FakeBiometrie` (Plattform unter Linux nicht verfügbar). `DemoKontoApi` ist keine Testattrappe; ihr Vertragstest bindet sie an `vertraege/konto.json`.
- [x] Sicher als Standard (Art. 8): Bedrohungsbetrachtung oben; Build-Schalter validiert.
- [x] Ehrlich scheitern (Art. 9): Startfehler mit Grund; alle FALLS-Kriterien in der Tabelle.
- [x] Kein Schlüssel auf dem Gerät (Art. 11) und Datenschutz (Art. 13): Demo braucht keine Zugangsdaten und sendet nichts.
- [x] Barrierefrei (Art. 14): Hinweis vorlesbar, wächst mit der Schrift, Kontrast über 4,5:1.

## Abweichungen
Keine. Keine neue Abhängigkeit, keine Strukturänderung. Das neue Make-Target `build-demo` regelt ADR 0007. Eine spätere eigene App-Kennung bräuchte Android-Build-Varianten (und für iOS Schemes); das wäre eine Strukturänderung mit ADR und Änderungsgröße L.

## Aufgaben
Reihenfolge verbindlich; Beginn erst nach Freigabe (REQ-020 `approved`).

### Tests (rot)
- [x] T1 Vertrag: `test/unit/demo/demo_vertrag_test.dart`: jede `ApiFehler`-Antwort der `DemoKontoApi` (falscher Code, zu viele Versuche, ungültige Eingaben je Feld, unbekannter Vorgang, nicht bestätigt) hat Fehlercode und Detailschlüssel aus `vertraege/konto.json` (K14, K15, K17)
- [x] T2 Akzeptanz: `test/acceptance/demo_szenario_test.dart` mit `DigiroApp(demo: true)`, echter `Sitzung`, `DemoKontoApi`, `Geraetespeicher` über `FlutterSecureStorage.setMockInitialValues`, `FakeBiometrie`:
  - Registrierung bis Startseite mit eingegebenen Angaben (K11, K13, K18); Rechtstexte mit `digiro.invalid` (K20)
  - Anmeldung zeigt „Erika Mustermann“ mit eingegebener E-Mail (K19)
  - falscher Code zeigt „Der Code ist falsch. Noch 4 Versuche.“ (K14); fünfmal falsch, dann „Zu viele falsche Eingaben …“, neuer Code, dann `123456` gilt (K15, K16)
  - Sperr-Link-Bestätigung (K21); Abmelden führt zur Willkommensseite, Speicher leer (K22); fünf falsche PINs führen zur Willkommensseite, Speicher leer (K23)
  - Neustart: neue `Sitzung` auf demselben Speicher verlangt PIN, danach dieselben Kontodaten (K24); fremdes Token im Speicher ergibt „Bitte neu anmelden“ (K26)
  - in keinem Demo-Szenario wird ein `HttpClient` erzeugt (globaler `HttpOverrides`-Zähler, geprüft nach jedem Test) (K12)
  - `Key('demo_hinweis')` mit Text auf Willkommens-, Registrierungs-, Code-, PIN-, Start-, Einstellungs- und Entsperrseite und über dem PIN-Dialog (K6); als eigener Semantik-Knoten mit dem Text (K7); bei `TextScaler.linear(2)` ohne Überlauf-Ausnahme und vollständig sichtbar, Bedienelemente der Seite weiterhin erreichbar (K8); `MaterialApp.title == 'Digiro Demo'` (K9)
  - ohne `demo`: kein `Key('demo_hinweis')`, Titel `Digiro` (K10)
- [x] T3 Eigenschaften: `test/unit/demo/demo_eigenschaften_test.dart` E1, E2, E4; `test/unit/startart_test.dart` E3
- [x] T4 Unit: `test/unit/startart_test.dart` je Zeile der Tabelle „Build-Schalter und Start“, Fehlermeldung enthält die Adresse nicht (K1 bis K5); `test/unit/demo/demo_konto_api_test.dart`: `konto` ohne gespeicherte Kontodaten liefert Beispielkonto, `sperrLinkAnfordern` mit ungültiger E-Mail, `demoPlattformSpeicher` hat einen eigenen Bereich ungleich dem Standardbereich (K25)

### Umsetzung (grün)
- [x] U1 `lib/src/startart.dart` mit `startartBestimmen` (K1 bis K5)
- [x] U2 `lib/src/demo/demo_konto_api.dart`: `DemoKontoApi` und `demoPlattformSpeicher` (K11 bis K21, K24 bis K26)
- [x] U3 `lib/src/demo/demo_hinweis.dart` und `DigiroApp(demo:)` mit `builder` und Titel (K6 bis K10)
- [x] U4 `lib/main.dart` auf `startartBestimmen` umstellen und Demo verdrahten (K1 bis K5, K12)
- [x] U5 `Makefile`: Target `build-demo` (K2)

### Abschluss
- [ ] Manuelle Prüfung auf einem Android-Gerät mit `make build-demo`: App-Übersicht zeigt „Digiro Demo“ (K9); Entsperren mit Biometrie nach Neustart (K24); echte und Demo-APK nacheinander installiert, die Daten der anderen bleiben unberührt (K25); TalkBack liest den Hinweis (K7)
- [x] REQ-020 auf `active`, Änderungshistorie ergänzt; `make check` grün
