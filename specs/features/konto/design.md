# Design: Konto und Anmeldung

Umsetzt: REQ-001, REQ-002, REQ-003, REQ-019

Entscheidungen, auf denen dieses Design aufbaut (alle akzeptiert am 2026-12-11):
- `decisions/0003-persistenz-postgresql.md`: PostgreSQL ab jetzt, Tests gegen echtes PostgreSQL ohne Docker
- `decisions/0004-nachrichtenversand.md`: E-Mail per SMTP (Angus Mail) an ein Relay in der EU, SMS über die HTTP-API eines Anbieters in der EU, beides hinter der Schnittstelle `Nachrichtenversand`
- `decisions/0005-geraeteschutz-app.md`: geschützter Speicher und Biometrie in der App, App-PIN nur auf dem Gerät
- `decisions/0006-geraetebindung-und-api-vertrag.md`: Geräte-Token statt Sitzungen, gemeinsame Vertragsbeispiele für App und Backend

## Ansatz

**Grundidee.** Ein Konto hat höchstens ein Geräte-Token. Das Backend kennt nur dessen Hash. Binden heißt: neues Token erzeugen und den Hash am Konto ersetzen; Sperren und Abmelden heißt: den Hash löschen. Damit ist "ein Gerät pro Konto" (REQ-019 K3) eine Eigenschaft des Datenmodells, und jede Anfrage eines gesperrten Geräts scheitert sofort, weil das Backend das Token bei jeder Anfrage in der Datenbank nachschlägt (kein Cache).

Die App-PIN verlässt das Gerät nie. Sie wird lokal geprüft (Hash im geschützten Speicher), damit das Entsperren ohne Netz funktioniert (REQ-002 K12). Das Backend sieht nur bestätigte E-Mail-Adresse und Mobilnummer und gibt danach ein Geräte-Token aus.

**Backend (Kotlin, Ktor).** Neue Pakete unter `eu.digiro.backend`:
- `konto`: Routen, Ablauflogik (Registrierung, Anmeldung, Codes, Sperr-Links, Gerätebindung), reine Prüfregeln (`Eingaben`, `Versandgrenze`), SQL-Zugriff mit JDBC, HTML der Sperrseite, Aufräumjob.
- `versand`: Schnittstelle `Nachrichtenversand`, implementiert von `Versand`. `Versand` gibt jede Nachricht nach Kanal weiter: `SmsCode` an `SmsApiVersand` (JDK-`HttpClient`), alles andere an `SmtpVersand` (Angus Mail). Beide sind einfache Klassen ohne eigene Schnittstelle (ADR 0004).
- `datenbank`: `DataSource` und Flyway-Migrationen (`src/main/resources/db/migration/V1__konto.sql`).
- `Application.module(abh: Abhaengigkeiten)` bekommt Datenquelle, `java.time.Clock`, `Nachrichtenversand`, HMAC-Schlüssel, öffentliche URL, aktuelle Fassungen der Rechtstexte, Versandbudget und Mindestantwortzeit übergeben; `Main.kt` baut sie über `Konfiguration.ausUmgebung()` aus Umgebungsvariablen. Fehlt eine Pflichtvariable, bricht der Start mit einer Meldung ab, die den Variablennamen nennt (nicht den Wert). Die Attrappe für den Versand gibt es nur im Testcode.

**Ablauf Registrierung (REQ-001) und Anmeldung (REQ-019).** Beide sind ein "Vorgang" mit zwei Kanälen (`email`, `sms`):
1. Registrierung: Die App lädt die aktuellen Fassungen der Nutzungsbedingungen und des Datenschutzhinweises (`GET /v1/rechtstexte`, Version und URL) und zeigt ihre URLs als kopierbaren Text (`SelectableText`) neben den Zustimmungs-Häkchen; anklickbare Links bräuchten `url_launcher` und ein ADR (offen vor dem Livegang). Die URLs müssen mit `https://` beginnen, sonst startet das Backend nicht. Sie sendet Angaben und die zugestimmten Versionen. Anmeldung: nur die E-Mail-Adresse.
2. Backend prüft, legt einen Vorgang an, erzeugt pro Kanal einen 6-stelligen Code und versendet ihn. Gibt es die E-Mail-Adresse bei der Registrierung schon, geht statt des E-Mail-Codes ein Anmelde-Hinweis raus (K23). Gibt es bei der Anmeldung kein Konto, wird nichts versendet (REQ-019 K6). In beiden Fällen legt das Backend trotzdem Code-Einträge (mit nie versendetem Zufallscode) und Versand-Einträge an, damit sich Antworten, Fehlversuchszähler und Wartezeiten nicht unterscheiden.
3. App sendet je Kanal den Code. Backend zählt Fehlversuche atomar, prüft Alter (10 Minuten) und Versuche (5).
4. Sind beide Kanäle bestätigt, lässt die App die PIN zweimal eingeben (REQ-001 K5, K6, K22), dann ruft sie den Abschluss auf, bei der Registrierung mit den zugestimmten Versionen. Weichen sie von den aktuellen ab, antwortet das Backend `zustimmung_veraltet`; die App zeigt die aktuelle Fassung, lässt erneut zustimmen und wiederholt den Abschluss (K30). Das Backend legt das Konto an (Registrierung, mit Zeitpunkt und Versionen der Zustimmung, K29) bzw. ersetzt das Geräte-Token (Anmeldung, sperrt damit das alte Gerät) und gibt das neue Token zurück. Bei der Anmeldung geht danach eine Benachrichtigung mit Sperr-Link für das neue Gerät an die E-Mail-Adresse des Kontos (REQ-019 K5); war vorher ein Gerät gebunden, steht in derselben E-Mail, dass es gesperrt wurde (REQ-003 K7). Eine E-Mail statt zwei.
5. App speichert Token, PIN-Hash und Kontodaten im geschützten Speicher.

**Sperr-Link (REQ-003).** "Gerät verloren?" schickt `POST /v1/sperrlinks`. Antwort ist immer gleich (K8, K15). Jeder Sperr-Link merkt sich den Token-Hash des Geräts, das bei seiner Erzeugung gebunden war (bei "Gerät verloren?" das aktuell gebundene oder keins, in der Bindungs-Benachrichtigung das neu gebundene). Die E-Mail enthält `https://<öffentliche URL>/sperren?t=<Token>`. `GET /sperren` zeigt eine HTML-Seite mit einem Knopf "Gerät jetzt sperren"; erst `POST /sperren` sperrt, und zwar nur, wenn noch genau dieses Gerät gebunden ist (K3, K17). Grund für den Knopf: Virenscanner von E-Mail-Diensten rufen Links automatisch ab und würden sonst Links verbrauchen und das gerade neu gebundene Gerät sperren (E5). Die Seite enthält kein Formular außer dem Knopf; für einen neuen Link verweist sie auf "Gerät verloren?" in der App.

**Versandgrenzen (REQ-001 K17, K18, K31; REQ-003 K11; REQ-019 K8).** Je Empfänger (HMAC der normalisierten Adresse bzw. Nummer) werden Versandzeitpunkte gespeichert. Vor jedem Versand nimmt das Backend in einer kurzen Transaktion `pg_advisory_xact_lock` für alle Empfänger der Anfrage (in fester Reihenfolge nach Hash, gegen Verklemmungen), prüft alle mit `pruefeVersand` und reserviert nur, wenn alle erlaubt sind. Ist einer nicht erlaubt, wird an keinen gesendet; die Antwort nennt den Kanal mit dem späteren `wartenBis` (K31). Versendet wird außerhalb der Transaktion. Scheitert der Versand von Code oder Anmelde-Hinweis, wird die Reservierung zurückgenommen (der Fehler wird ohnehin gemeldet); bei Sperr-Links bleibt sie bestehen, sonst verriete die spätere Wartezeit, dass ein Versand versucht wurde (K15). Gezählt werden Codes, Anmelde-Hinweise und angeforderte Sperr-Links. Benachrichtigungen, die das System selbst auslöst (neue Gerätebindung, Sperre), zählen nicht und werden nie zurückgehalten, sonst käme die Sicherheits-E-Mail direkt nach einer Anmeldung wegen der 60-Sekunden-Regel nicht an.

**Versand und Antwortzeiten (gegen den zeitlichen Seitenkanal).** Einfachste sichere Variante, zwei Regeln:
1. Wo die Antwort unabhängig vom Versand immer gleich ist, wird im Hintergrund versendet (Coroutine im `Application`-Scope, Fehler geloggt): `POST /v1/sperrlinks` (antwortet 202 direkt nach der Reservierung) und alle Benachrichtigungen über Bindung und Sperre (nach dem Commit).
2. Wo ein Versandfehler gemeldet werden muss (REQ-001 K26, REQ-019 K10), wird synchron versendet, aber mit festem Budget: alle Nachrichten einer Anfrage laufen parallel, die Antwort wartet höchstens `abh.versandbudget` (3 s, `withTimeoutOrNull` um das Warten auf die Versand-Jobs). Was bis dahin nicht bestätigt ist, wird als Versandfehler gemeldet (503); die Reservierung in `versand` wird aber nur bei einem bestätigten `VersandFehler` zurückgenommen, bei Zeitüberschreitung bleibt sie, weil die Nachricht noch zugestellt werden kann (REQ-001 K18). `POST /v1/registrierungen`, `POST /v1/anmeldungen` und `POST /v1/vorgaenge/{id}/codes` antworten mit 202 und 503 frühestens nach `abh.mindestantwortzeit` (3,5 s, also über dem Budget). Damit dauert jede erfolgreiche Antwort gleich lang, ob versendet wurde oder nicht.
Die Socket-Zeitgrenzen der Versandklassen (je 3 s) sorgen dafür, dass Hintergrund-Jobs nach einem Budget-Ablauf von selbst enden.

**Rechtstexte (REQ-001 K29, K30).** Versionen und URLs der aktuellen Fassungen kommen aus der Konfiguration (`DIGIRO_NUTZUNGSBEDINGUNGEN_VERSION`, `DIGIRO_NUTZUNGSBEDINGUNGEN_URL`, `DIGIRO_DATENSCHUTZ_VERSION`, `DIGIRO_DATENSCHUTZ_URL`). Geprüft wird beim Start der Registrierung (damit niemand Codes für eine veraltete Zustimmung bestätigt) und beim Abschluss (Fassung kann sich in den bis zu 24 h geändert haben). Gespeichert werden am Konto die beim Abschluss mitgesendeten Versionen und der Zeitpunkt des Abschlusses. Die Texte selbst fehlen noch und sind vor dem Livegang nötig.

**App (Flutter).** Neues Verzeichnis `app/lib/src/konto/`:
- `eingaben.dart`: Prüfregeln für Namen, E-Mail, Mobilnummer, App-PIN (gleiche Regeln wie im Backend; das Backend entscheidet).
- `pin_hash.dart`: PBKDF2-HMAC-SHA256 mit `package:crypto`, 16 Byte Salz.
- `konto_api.dart`: abstrakte Klasse `KontoApi` mit Ergebnis-Typen; `http_konto_api.dart` implementiert sie mit `dart:io` `HttpClient` (keine neue Abhängigkeit). Basis-URL per `--dart-define=DIGIRO_API_URL`.
- `geraetespeicher.dart`: typisierter Zugriff auf `FlutterSecureStorage` (Token, PIN-Hash, Fehlversuche, Biometrie an/aus, Kontodaten-Cache, ausstehende Selbstsperre), `loeschen()` und `loeschenAusserSelbstsperre()`.
- `biometrie.dart`: abstrakte Klasse `Biometrie` (`verfuegbar`, `einschalten`, `entsperren`, `ausschalten`) und `PlattformBiometrie` mit `local_auth` (nur Verfügbarkeit) und einem biometrisch geschützten Eintrag in `flutter_secure_storage` (ADR 0005).
- `sitzung.dart`: `Sitzung extends ChangeNotifier` mit Zustand `ohneKonto | selbstsperreAusstehend | gesperrt | entsperrt(offline: bool)`, PIN-Prüfung, Fehlversuchszähler, Selbstsperre, 5-Minuten-Regel über `AppLifecycleListener` und eine übergebene Uhr (`DateTime Function()`).
- `seiten/`: Willkommen, Registrierung, Codes, PIN festlegen, Zustimmung erneuern, Entsperren, Anmelden, Gerät verloren, Start (zeigt die Kontodaten), Einstellungen (Biometrie, Abmelden).
- `app.dart` entscheidet anhand von `Sitzung` per `ListenableBuilder`, welche Seite sichtbar ist. Kein State-Management-Paket.

**Selbstsperre nach fünf falschen PINs (REQ-002 K10).** Die App setzt `selbstsperre_ausstehend`, löscht alle Daten außer `geraete_token` und `selbstsperre_ausstehend` und ruft `POST /v1/geraet/sperre`. Erst bei 204 oder 401 (Sperre bestätigt oder Gerät schon gesperrt) löscht sie auch diese beiden. Ohne Netz oder bei anderen Fehlern bleiben sie; die App wiederholt den Aufruf bei jedem Start und vor jeder Anmeldung und zeigt bis dahin nur Willkommen und Anmeldung. Bindet eine Anmeldung (REQ-019) das Gerät neu, ist das alte Token im Backend ohnehin ersetzt; die App überschreibt das Token und löscht den Merker.

Native Teile, nur auf echten Geräten prüfbar:
- Android `MainActivity.kt`: erbt von `FlutterFragmentActivity` (Biometrie-Dialog braucht das) und setzt `WindowManager.LayoutParams.FLAG_SECURE`, damit die Vorschau der zuletzt genutzten Apps keine Kontodaten zeigt (REQ-002 K4).
- iOS `SceneDelegate.swift`: legt bei `sceneWillResignActive` eine deckende Ansicht über das Fenster und entfernt sie bei `sceneDidBecomeActive` (REQ-002 K4). `Info.plist`: `NSFaceIDUsageDescription`.

**Nicht automatisierbar unter Linux** (manuell auf Gerät oder Emulator prüfen, Protokoll im PR):

| Kriterium | Was manuell geprüft wird | Automatisiert wird trotzdem |
|---|---|---|
| REQ-002 K4 | App-Vorschau im App-Umschalter (Android, iOS) zeigt keine Kontodaten | Entsperrseite enthält im Widget-Baum keine Kontodaten |
| REQ-002 K6, K7 | echter Biometrie-Dialog, Abbruch, Fehlschlag | Ablauf mit `Biometrie`-Attrappe |
| REQ-002 K8 | neuen Finger/neues Gesicht anlegen, danach öffnen: Biometrie aus, PIN verlangt (Android und iOS getrennt) | Ablauf mit Attrappen-Ergebnis `merkmaleGeaendert` |
| REQ-001 K1, REQ-003 K2, REQ-019 K1, K5 | Zustellung echter E-Mails über das SMTP-Relay und echter SMS über den Anbieter (Staging) | Versand über aufzeichnende Attrappe; `SmtpVersand` und `SmsApiVersand` per Vertragstest |
| REQ-003 K3 | Sperr-Link aus echter E-Mail im Browser des Telefons öffnen und bestätigen | GET/POST `/sperren` per API-Test |
| Artikel 14 | TalkBack und VoiceOver auf allen neuen Seiten | Semantik-Richtlinien und 200 % Schrift in Widget-Tests |

## Schnittstellen und Verträge

### HTTP-API (App ↔ Backend)
Alle Anfragen und Antworten JSON, UTF-8. Beispiele für jede Zeile stehen in `vertraege/konto.json` (ADR 0006); App und Backend prüfen ihre Seite gegen dieselben Beispiele. `kanal` ist `"email"` oder `"sms"`. Zeitpunkte als ISO-8601 in UTC.

| Methode, Pfad | Anfrage | Erfolg | Fehler | REQ |
|---|---|---|---|---|
| `GET /v1/rechtstexte` | – | 200 `rechtstexte` | 503 | 001 K1, K30 |
| `POST /v1/registrierungen` | `{vorname, nachname, email, mobilnummer, volljaehrig: bool, zustimmungNutzungsbedingungen: bool, zustimmungDatenschutz: bool, nutzungsbedingungenVersion, datenschutzVersion}` | 202 `{vorgangId}` | 422 `eingabe_ungueltig`, 409 `zustimmung_veraltet`, 429 `warten`, 503 `versand_fehlgeschlagen` | 001 |
| `POST /v1/anmeldungen` | `{email}` | 202 `{vorgangId}` | 422, 429, 503 | 019 |
| `POST /v1/vorgaenge/{id}/codes` | `{kanal}` | 202 `{}` | 404 `vorgang_unbekannt`, 429, 503 | 001 K16-18, 019 K8 |
| `POST /v1/vorgaenge/{id}/bestaetigungen` | `{kanal, code}` | 200 `{emailBestaetigt, smsBestaetigt}` | 400 `code_falsch`, 410 `code_ungueltig`, 409 `mobilnummer_vergeben`, 404 | 001 K5, K13-15, K24; 019 K7 |
| `POST /v1/vorgaenge/{id}/abschluss` | Registrierung: `{nutzungsbedingungenVersion, datenschutzVersion}`; Anmeldung: `{}` | 201 `{geraeteToken, konto}` | 409 `nicht_bestaetigt`, 409 `konto_existiert`, 409 `zustimmung_veraltet`, 404 | 001 K7, K25, K29, K30; 019 K2-5 |
| `GET /v1/konto` | Token | 200 `konto` | 401 `geraet_nicht_gebunden` | 002 K12, 003 K12 |
| `DELETE /v1/geraet` | Token | 204 | 401 | 003 K1 |
| `POST /v1/geraet/sperre` | Token | 204 | 401 | 002 K10, 003 K6, K7 |
| `POST /v1/sperrlinks` | `{email}` | 202 `{}` | 422, 429 | 003 K2, K8, K11, K15 |
| `GET /sperren?t=…` | Link aus E-Mail | 200 HTML: Knopf "Gerät jetzt sperren", oder ohne Knopf "abgelaufen", "bereits verwendet", "ungültiger Link" | | 003 K3, K9, K10 |
| `POST /sperren` | Formularfeld `t` (vom Knopf) | 200 HTML "Gerät gesperrt" | 200 HTML "kein zu sperrendes Gerät mehr gebunden", "abgelaufen", "bereits verwendet", "ungültiger Link" | 003 K3, K5, K9, K10, K17 |

- `konto` = `{vorname, nachname, email, mobilnummer}`.
- `rechtstexte` = `{nutzungsbedingungen: {version, url}, datenschutz: {version, url}}`.
- Token: Kopfzeile `Authorization: Bearer <geraeteToken>`, geprüft mit dem Ktor-Plugin `Authentication` (`bearer`).
- Fehlerform: `{fehler: <code>, …}` mit diesen Zusatzfeldern:
  - `eingabe_ungueltig`: `felder: {<feld>: <grund>}`, Gründe `leer`, `ungueltig`, `nicht_unterstuetzt`, `zu_lang`, `fehlt`.
  - `zustimmung_veraltet`: `aktuell: rechtstexte`.
  - `warten`: `kanal`, `grund: "frist" | "limit"`, `wartenBis`. `frist` = 60-Sekunden-Regel (App zeigt Sekunden), `limit` = 5 pro Stunde (App zeigt Uhrzeit). Bei zwei Empfängern der Kanal mit dem späteren `wartenBis` (K31).
  - `versand_fehlgeschlagen`: `kanal`, optional `vorgangId` (wenn der Vorgang angelegt wurde und nur ein Kanal fehlte).
  - `code_falsch`: `kanal`, `verbleibendeVersuche`.
  - `code_ungueltig`: `kanal`, `grund: "zu_viele_versuche" | "abgelaufen"`.
- Mindestantwortzeit und Versandbudget: siehe Ansatz, "Versand und Antwortzeiten".
- Die Sperrseiten setzen `Content-Security-Policy: default-src 'none'; form-action 'self'; frame-ancestors 'none'`, `Referrer-Policy: no-referrer`, `Cache-Control: no-store`, `X-Content-Type-Options: nosniff`. Der Token wird nur in das versteckte Feld des Knopfs übernommen und nur, wenn er dem Base64url-Format von 32 Byte entspricht.

### Backend-intern
```kotlin
interface Nachrichtenversand {
    /** Wirft VersandFehler, wenn das Relay bzw. der Anbieter die Nachricht nicht angenommen hat. */
    suspend fun sende(nachricht: Nachricht)
}
sealed interface Nachricht {
    data class EmailCode(val an: String, val code: String) : Nachricht
    data class SmsCode(val an: String, val code: String) : Nachricht
    data class AnmeldeHinweis(val an: String) : Nachricht
    data class SperrLink(val an: String, val link: String) : Nachricht
    data class NeueBindung(val an: String, val sperrLink: String, val altesGeraetGesperrt: Boolean) : Nachricht
    data class GeraetGesperrt(val an: String) : Nachricht
}
class VersandFehler(val kanal: String, cause: Throwable?) : Exception(cause)

/** Einzige echte Implementierung; verteilt nach Kanal. */
class Versand(private val smtp: SmtpVersand, private val sms: SmsApiVersand) : Nachrichtenversand {
    override suspend fun sende(nachricht: Nachricht) = when (nachricht) {
        is Nachricht.SmsCode -> sms.sende(nachricht.an, Texte.sms(nachricht))
        else -> smtp.sende(nachricht.an, Texte.betreff(nachricht), Texte.text(nachricht))
    }
}
class SmtpVersand(einstellungen: SmtpEinstellungen) { suspend fun sende(an: String, betreff: String, text: String) }
data class SmtpEinstellungen(
    val host: String, val port: Int = 587, val benutzer: String, val passwort: String, val absender: String,
    val zeitgrenze: Duration = 3.seconds,
    val tlsPflicht: Boolean = true,   // nur Testcode setzt false; Konfiguration.ausUmgebung() nie
)
class SmsApiVersand(apiUrl: URI, schluessel: String, zeitgrenze: Duration = 3.seconds) { suspend fun sende(an: String, text: String) }

sealed interface Versandpruefung { data object Erlaubt; data class Warten(val grund: Grund, val bis: Instant) }
fun pruefeVersand(bisher: List<Instant>, jetzt: Instant): Versandpruefung   // reine Funktion, REQ-001 K17, K18
```
- `SmtpVersand` setzt für Angus Mail: `mail.smtp.auth=true`, `mail.smtp.starttls.enable=true`, `mail.smtp.starttls.required=true` (bei `tlsPflicht`), `mail.smtp.ssl.checkserveridentity=true`, `mail.smtp.connectiontimeout`, `mail.smtp.timeout`, `mail.smtp.writetimeout` = Zeitgrenze. Kein `mail.smtp.ssl.trust`; es gilt der Truststore des JDK. Der blockierende Aufruf läuft auf `Dispatchers.IO`.
- `SmsApiVersand`: `HttpClient` mit `connectTimeout` und Anfrage-`timeout` = Zeitgrenze; `Konfiguration.ausUmgebung()` akzeptiert nur `https://`-URLs.
- Texte der Nachrichten (deutsch, nur Text, kein HTML, keine Namen) liegen in `Texte` im Paket `versand`. `toString()` von `Nachricht` gibt Empfänger und Code nicht aus.

### Konfiguration und Präzisierungen aus der Testphase (2026-12-11)
- `Konfiguration.ausUmgebung(env: Map<String, String> = System.getenv())`. Pflichtvariablen zusätzlich zu den oben genannten: `DIGIRO_DATENBANK_URL` (JDBC-URL), `DIGIRO_DATENBANK_BENUTZER`, `DIGIRO_DATENBANK_PASSWORT`, `DIGIRO_OEFFENTLICHE_URL`. Versandbudget (3 s) und Mindestantwortzeit (3,5 s) sind feste Werte im Code, keine Umgebungsvariablen; Tests setzen kleinere Werte nur über `Abhaengigkeiten`.
- `DIGIRO_OEFFENTLICHE_URL` ist nur der Hostname (optional mit Port), ohne Schema. Das Backend baut Links immer mit `https://`; ein Wert mit Schema, Pfad oder Leerzeichen bricht den Start mit Meldung ab. So kann kein `http://`-Link entstehen.
- Aufräumjob: `Aufraeumen.einmal(datenquelle, clock)` ist eine öffentliche Funktion, die die `DELETE`-Anweisungen einmal ausführt; die Coroutine ruft sie alle 10 Minuten auf. Tests rufen `einmal` direkt mit der Test-Uhr auf.
- Fünfter Fehlversuch: Die Antwort ist `code_falsch` mit `verbleibendeVersuche: 0`; ab dann ist der Code ungültig, und jede weitere Eingabe, auch die richtige, ergibt `zu_viele_versuche` (K13, K14).
- `GET /v1/rechtstexte` liest nur die beim Start geprüfte Konfiguration und erzeugt selbst nie 503. Das Vertragsbeispiel `rechtstexte_nicht_verfuegbar` (503) steht für einen Ausfall vor dem Backend (z. B. Proxy, Wartung) und wird nur in der App geprüft: sie behandelt es wie "keine Verbindung" mit erneutem Versuch.

### App-intern
```dart
abstract class KontoApi {
  Future<Ergebnis<Rechtstexte>> rechtstexte();
  Future<Ergebnis<String>> registrieren(Registrierungsdaten d);   // vorgangId; d enthält die zugestimmten Versionen
  Future<Ergebnis<String>> anmelden(String email);
  Future<Ergebnis<void>> neuerCode(String vorgangId, Kanal k);
  Future<Ergebnis<Bestaetigt>> bestaetige(String vorgangId, Kanal k, String code);
  Future<Ergebnis<Bindung>> abschliessen(String vorgangId, {Versionen? zugestimmt});  // Token + Kontodaten
  Future<Ergebnis<Kontodaten>> konto(String token);
  Future<Ergebnis<void>> abmelden(String token);
  Future<Ergebnis<void>> selbstSperren(String token);
  Future<Ergebnis<void>> sperrLinkAnfordern(String email);
}
// Ergebnis = Erfolg(wert) | ApiFehler(code, felder, …) | KeineVerbindung | NichtGebunden

abstract class Biometrie {
  Future<bool> verfuegbar();
  Future<BioErgebnis> einschalten();   // erfolg | abgebrochen | nichtVerfuegbar
  Future<BioErgebnis> entsperren();    // erfolg | abgebrochen | fehlgeschlagen | merkmaleGeaendert
  Future<void> ausschalten();
}
```
`KeineVerbindung` = `SocketException`, `HandshakeException` oder Zeitüberschreitung (10 s, über der Mindestantwortzeit). `NichtGebunden` = 401; die App löscht dann alle Daten und zeigt die Anmeldung (REQ-003 K12).

## Datenmodell

### PostgreSQL (`V1__konto.sql`)
| Tabelle | Spalten | Regeln |
|---|---|---|
| `konto` | `id uuid pk`, `vorname text`, `nachname text`, `email text unique`, `mobilnummer text unique`, `geraet_token_hash bytea unique null`, `angelegt_am timestamptz`, `zustimmung_am timestamptz`, `nutzungsbedingungen_version text`, `datenschutz_version text` | `email` klein geschrieben und getrimmt; `mobilnummer` in E.164. Eindeutigkeit per Constraint (K4, K25). Ein Token-Feld = höchstens ein Gerät (019 K3). Zustimmung = beim Abschluss mitgesendete und geprüfte Versionen, Zeitpunkt des Abschlusses (001 K29, K30). |
| `vorgang` | `id uuid pk` (zufällig, UUIDv4), `art text check in ('registrierung','anmeldung')`, `konto_id uuid null fk on delete cascade`, `vorname`, `nachname`, `email`, `mobilnummer` (alle null bei Anmeldung), `email_bestaetigt bool`, `sms_bestaetigt bool`, `erstellt_am` | älter als 24 h = unbekannt und wird gelöscht (K27) |
| `code` | `empfaenger_hash bytea pk`, `vorgang_id uuid fk on delete cascade`, `kanal text`, `code_hash bytea`, `erstellt_am`, `fehlversuche int check (fehlversuche between 0 and 5)` | ein gültiger Code je Empfänger; neuer Code ersetzt den alten (K16) |
| `versand` | `empfaenger_hash bytea`, `gesendet_am timestamptz`, Index auf beiden | Einträge älter als 60 min werden gelöscht |
| `sperrlink` | `token_hash bytea pk`, `konto_id uuid fk on delete cascade`, `geraet_token_hash bytea null`, `erstellt_am`, `benutzt_am null` | `geraet_token_hash` = beim Erzeugen gebundenes Gerät (003 K3, K17); gültig bis `erstellt_am + 30 min`, einmal (003 K5); nach Ablauf gelöscht |

Eine Spalte `gebunden_am` gibt es nicht; kein Requirement braucht den Zeitpunkt der Bindung.

- `empfaenger_hash`, `code_hash` = HMAC-SHA256 mit dem Server-Schlüssel `DIGIRO_HMAC_SCHLUESSEL` (mindestens 32 Byte, Base64). Bei der Anmeldung ohne Konto ist der SMS-Empfänger `HMAC("sms-ohne-konto:" + email)`.
- `geraet_token_hash`, `sperrlink.token_hash` = SHA-256 eines 32-Byte-Zufallswerts (`SecureRandom`); das Token selbst wird nur einmal ausgegeben (Base64url).
- Code: 6 Ziffern aus `SecureRandom`, Vergleich über `MessageDigest.isEqual` der HMACs.
- Fehlversuch: `UPDATE code SET fehlversuche = fehlversuche + 1 WHERE empfaenger_hash = ? AND fehlversuche < 5 RETURNING fehlversuche` (atomar, auch bei parallelen Eingaben).
- Binden (Anmeldung): in einer Transaktion `SELECT … FROM konto WHERE id = ? FOR UPDATE`, alten Hash merken, neuen setzen, Vorgang löschen, Sperrlink-Eintrag mit dem neuen Hash anlegen. Nach dem Commit Benachrichtigung im Hintergrund senden.
- Registrierung abschließen: Versionen prüfen, dann `INSERT INTO konto` mit neuem Token-Hash; Verletzung des Unique-Constraints → `konto_existiert` (K25).
- Sperr-Link bestätigen: in einer Transaktion `sperrlink` und `konto` `FOR UPDATE`; abgelaufen oder benutzt → nichts ändern; sonst `benutzt_am` setzen und, nur wenn `konto.geraet_token_hash` nicht null und gleich `sperrlink.geraet_token_hash` ist, den Hash am Konto löschen und nach dem Commit `GeraetGesperrt` senden; andernfalls Seite "kein zu sperrendes Gerät mehr gebunden" (K17).
- Aufräumjob: Coroutine im `Application`-Scope, alle 10 Minuten `DELETE` für Vorgänge > 24 h, Versand-Einträge > 60 min, Sperrlinks > 30 min. Zusätzlich gelten abgelaufene Einträge beim Zugriff sofort als nicht vorhanden. Damit sind Registrierungsangaben spätestens 24 h 10 min nach Beginn physisch gelöscht.

Eingaberegeln (Backend und App gleich, Backend maßgeblich):
- Vor- und Nachname: zuerst Leerraum außen entfernen. Danach nicht leer (K10); höchstens 100 Zeichen (K28); jedes Zeichen ist ein Buchstabe (`\p{L}`), ein kombinierendes Zeichen (`\p{M}`), Bindestrich, Apostroph (`'` oder `’`) oder Leerzeichen (K3, K28). "Zeichen" heißt Unicode-Codepoint ohne Normalisierung: Dart `runes.length` und `RegExp(…, unicode: true)`, Kotlin `codePointCount(0, length)` und `Character.getType` bzw. `\p{…}`. Ein zerlegtes "é" (e + Akzent) zählt also als 2.
- E-Mail: getrimmt, höchstens 254 Zeichen, genau ein `@`, nicht leerer lokaler Teil, Domain mit mindestens einem Punkt, keine Leer- oder Steuerzeichen (damit auch kein CR/LF für SMTP-Kopfzeilen). Danach klein geschrieben.
- Mobilnummer (Entscheidung 2026-12-11: erste Version nur Deutschland): App zeigt die feste Vorwahl +49, nimmt die Nummer mit oder ohne führende 0 und setzt E.164 zusammen. Backend: `^\+[1-9][0-9]{7,14}$` sonst `ungueltig` (K8); keine deutsche Mobilfunknummer, also nicht `^\+491[5-7][0-9]{8,9}$` → `nicht_unterstuetzt` (K9). Quelle der Bereiche: Bundesnetzagentur, Mobile Dienste (0)15, (0)16, (0)17 (https://www.bundesnetzagentur.de/DE/Fachthemen/Telekommunikation/Nummerierung/MobileDienste/start.html), Stand 2026-12-11. Weitere Länder kommen als eigenes Requirement. Ob eine Nummer wirklich erreichbar ist, zeigt erst die Zustellung der SMS (E4).
- App-PIN: genau 6 ASCII-Ziffern (K19), nicht sechs gleiche (K20), keine der Folgen 012345, 123456, 234567, 345678, 456789, 987654, 876543, 765432, 654321, 543210 (K21). Es bleiben 999 980 gültige PINs.

### Gerät (`flutter_secure_storage`)
| Schlüssel | Inhalt |
|---|---|
| `geraete_token` | Token aus dem Abschluss |
| `pin_hash` | `pbkdf2-sha256$<iterationen>$<salz b64>$<hash b64>` |
| `pin_fehlversuche` | Zahl 0 bis 5 (REQ-002 K11) |
| `biometrie_an` | `true`/fehlt |
| `kontodaten` | JSON von `konto`, zuletzt geladen (REQ-002 K12) |
| `selbstsperre_ausstehend` | `true`/fehlt (REQ-002 K10, bis das Backend die Sperre bestätigt) |

Zweiter Speicherbereich `storageNamespace: 'digiro_bio'` mit einem Zufallswert, biometrisch geschützt: Android `AndroidOptions.biometric(enforceBiometrics: true, biometricType: strongBiometricOnly, requireBiometricsPerOperation: true, resetOnError: false)`, iOS `accessControlFlags: [biometryCurrentSet]`, `accessibility: unlocked_this_device`. Hauptbereich iOS ebenfalls `unlocked_this_device` (kein iCloud-Abgleich, nicht im Backup); Android-Backup ist schon abgeschaltet.

PBKDF2-Iterationen: Startwert 100 000; die Umsetzung misst auf einem Mittelklasse-Android-Gerät und senkt den Wert, bis eine Prüfung höchstens 500 ms dauert. Der Wert steht im gespeicherten Hash, spätere Änderungen bleiben lesbar. Die Berechnung läuft vorerst synchron; die Messung erfolgt bei der manuellen Prüfung (T48). Ist sie zu langsam, wird sie per `Isolate.run` ausgelagert (dann brauchen die Widget-Tests einen injizierbaren Hasher oder `tester.runAsync`).

## Fehlerbehandlung
| Fehlerfall | Erkennung | Reaktion | REQ |
|---|---|---|---|
| E-Mail oder Mobilnummer ungültig | App-Regel vor dem Senden; Backend 422 `ungueltig` | Feld markieren, Grund nennen, nichts senden | 001 K8 |
| keine deutsche Mobilfunknummer | App-Regel und Backend 422 `nicht_unterstuetzt` | Feld markieren, Grund nennen, nichts senden | 001 K9 |
| Vor- oder Nachname leer oder nur Leerzeichen | App-Regel; Backend 422 `leer` | Feld markieren, nicht fortsetzen, nichts senden | 001 K10 |
| Vor- oder Nachname über 100 Zeichen oder mit nicht erlaubtem Zeichen | App-Regel; Backend 422 `zu_lang` bzw. `ungueltig` | Feld markieren, Grund nennen ("höchstens 100 Zeichen" bzw. "nur Buchstaben, Akzente, Bindestriche, Apostrophe und Leerzeichen"), nichts senden | 001 K28 |
| Volljährigkeit nicht bestätigt | App: Knopf "Weiter" meldet fehlende Bestätigung; Backend 422 `volljaehrig: fehlt` | nicht fortsetzen | 001 K11 |
| Zustimmung fehlt | App wie oben; Backend 422 `fehlt` | nicht fortsetzen | 001 K12 |
| Fassung der Rechtstexte veraltet | Vergleich der mitgesendeten Versionen mit der Konfiguration beim Start und beim Abschluss | 409 `zustimmung_veraltet` mit `aktuell`; beim Start nichts senden, beim Abschluss kein Konto anlegen; App zeigt die aktuelle Fassung, verlangt Zustimmung erneut und wiederholt die Anfrage | 001 K30 |
| Rechtstexte nicht ladbar | `rechtstexte()` → `KeineVerbindung` oder 503 | Meldung, erneut versuchen; Registrierung erst mit geladenen Fassungen | 001 K26 |
| Code falsch | HMAC ungleich, Zähler < 5 | 400 `code_falsch` mit `verbleibendeVersuche`; App zeigt die Zahl | 001 K13, 019 K7 |
| Code fünfmal falsch | Zähler erreicht 5 | 410 `zu_viele_versuche`; App bietet "Neuen Code anfordern" | 001 K14, 019 K7 |
| Code älter als 10 Minuten | `jetzt - erstellt_am > 10 min` | 410 `abgelaufen`; App bietet neuen Code | 001 K15, 019 K7 |
| Neuer Code innerhalb von 60 s | `pruefeVersand` → `Warten(frist)` | 429, nichts senden; App zeigt Restsekunden | 001 K17, 019 K8, 003 K11 |
| 5 Nachrichten in 60 min | `pruefeVersand` → `Warten(limit)` | 429, nichts senden; App zeigt Uhrzeit | 001 K18, 019 K8, 003 K11 |
| nur einer der beiden Empfänger an der Grenze | `pruefeVersand` für beide unter Advisory-Lock | 429 mit Kanal und `wartenBis` des späteren, an keinen senden, nichts reservieren | 001 K31, 019 K8 |
| PIN nicht genau 6 Ziffern | App-Regel | ablehnen, Regel nennen | 001 K19 |
| PIN sechs gleiche Ziffern | App-Regel | ablehnen, Regel nennen | 001 K20 |
| PIN lückenlose Folge | App-Regel | ablehnen, Regel nennen | 001 K21 |
| zweite PIN-Eingabe weicht ab | App-Vergleich | beide verwerfen, neu festlegen | 001 K22 |
| E-Mail-Adresse gehört schon zu einem Konto (Registrierung) | `SELECT` auf `konto.email` | gleiche Antwort 202, Anmelde-Hinweis statt Code, Platzhaltercode, Mindestantwortzeit | 001 K23 |
| Mobilnummer gehört zu anderem Konto | nach korrektem SMS-Code `SELECT` auf `konto.mobilnummer` | 409 `mobilnummer_vergeben`, Vorgang löschen; App verweist auf Anmeldung | 001 K24 |
| gleichzeitige Registrierung derselben Adresse/Nummer | Unique-Constraint beim `INSERT` | eine gewinnt, die andere 409 `konto_existiert`; App verweist auf Anmeldung | 001 K25 |
| keine Verbindung (App) | `KeineVerbindung` | Meldung "Keine Verbindung", Eingaben bleiben, Knopf "Erneut versuchen" | 001 K26, 019 K10 |
| Code nicht versendbar | `VersandFehler` oder Versandbudget überschritten; Reservierung zurücknehmen | 503 `versand_fehlgeschlagen` mit `kanal` (und `vorgangId`), nach der Mindestantwortzeit; App: Meldung, Eingaben bleiben, erneut versuchen sendet nur den fehlenden Kanal; Log mit Kanal und Vorgang-ID, ohne Empfänger | 001 K26, 019 K10 |
| SMTP-Relay bietet kein STARTTLS an oder Zertifikat ungültig bzw. passt nicht zum Host | Angus Mail wirft `MessagingException` | wie "nicht versendbar" (je nach Nachricht 001 K26, 019 K10, 003 K15, K16); Log nennt Ursache (TLS), nicht Empfänger; nie Rückfall auf Klartext | 001 K26 |
| Adresse existiert nicht, Relay nimmt die Nachricht trotzdem an (Rückläufer kommt später) | nicht erkennbar | **bekannte Grenze**: gilt als versendet, K26 greift nicht; die Person bekommt keinen Code und kann nach 60 s einen neuen anfordern. Rückläufer gehen an das Absender-Postfach und werden nicht ausgewertet. Gleiches gilt für SMS, die der Anbieter annimmt, aber nicht zustellen kann | 001 K26 |
| Registrierung nach 24 h nicht abgeschlossen | Alter beim Zugriff; Aufräumjob | 404 `vorgang_unbekannt`, Daten gelöscht; App startet Registrierung neu mit noch eingegebenen Feldern | 001 K27 |
| Biometrie nicht verfügbar, aus, fehlgeschlagen oder abgebrochen | `verfuegbar() == false`, `biometrie_an` fehlt, `BioErgebnis` | PIN-Eingabe anbieten | 002 K7 |
| biometrische Merkmale geändert | `BioErgebnis.merkmaleGeaendert` (Android: Schlüssel dauerhaft ungültig; iOS: Eintrag mit `biometryCurrentSet` nicht mehr lesbar) | `biometrie_an` löschen, Bio-Bereich löschen, PIN verlangen mit Hinweis | 002 K8 |
| PIN falsch | Hash ungleich | Zähler +1 persistent, und zwar vor der Prüfung (ein Abbruch während der Prüfung zählt als Fehlversuch); bei Erfolg zurück auf 0; verbleibende Versuche anzeigen; gilt auch für die PIN-Abfrage beim Einschalten der Biometrie | 002 K9, K11, K15 |
| PIN fünfmal falsch | Zähler = 5 | Selbstsperre wie im Ansatz: alles außer `geraete_token` und `selbstsperre_ausstehend` löschen, `POST /v1/geraet/sperre`; erst bei 204 oder 401 auch diese löschen; sonst bei jedem Start und vor jeder Anmeldung wiederholen; Anmeldung (REQ-019) zeigen | 002 K10 |
| kein Netz beim Entsperren | `GET /v1/konto` → `KeineVerbindung` | entsperren, `kontodaten` aus dem Speicher mit Hinweis "Keine Verbindung" | 002 K12 |
| Dienst antwortet nicht oder mit Fehler beim Entsperren | `GET /v1/konto` → `ApiFehler` | entsperren, `kontodaten` aus dem Speicher mit Hinweis "Dienst gerade nicht erreichbar" (`SitzungsHinweis.dienstNichtErreichbar`) | 002 K14 |
| Anfragekörper zu groß | mehr als 16 384 Byte | 413 ohne Verarbeitung, nichts versendet | alle |
| Aktion braucht Netz, keines da | `KeineVerbindung` | ablehnen, Grund nennen | 002 K13 |
| keine Kontodaten im Speicher und kein Netz | `kontodaten` fehlt | Startseite ohne Daten mit Hinweis "Keine Verbindung" | 002 K12 |
| Sperr-Link für unbekannte E-Mail | kein Konto | 202 wie sonst, nichts senden, Versand-Eintrag trotzdem | 003 K8 |
| Sperr-Link nicht versendbar | `VersandFehler` im Hintergrund-Job | Antwort war schon 202; Reservierung bleibt; Fehler-Log mit Konto-ID und Nachrichtentyp | 003 K15 |
| Sperr-Link älter als 30 min | Zeitvergleich | nichts sperren, Seite "abgelaufen" mit Verweis auf "Gerät verloren?" in der App | 003 K9 |
| Sperr-Link schon benutzt | `benutzt_am` gesetzt (Prüfung unter `FOR UPDATE`) | nichts sperren, Seite "bereits verwendet" | 003 K10 |
| Sperr-Link bestätigt, aber das damals gebundene Gerät ist nicht mehr gebunden oder es war keins gebunden | `sperrlink.geraet_token_hash` null oder ≠ `konto.geraet_token_hash` | nichts sperren, Link als benutzt markieren, keine Benachrichtigung, Seite "kein zu sperrendes Gerät mehr gebunden" | 003 K17 |
| Sperr-Link-Token unbekannt oder kein gültiges Base64url | Format- und DB-Prüfung | Seite "ungültiger Link" mit Verweis auf "Gerät verloren?"; Token wird nicht in die Seite übernommen | 003 K3 |
| gesperrtes Gerät versucht Aktion | Token-Hash nicht am Konto → 401 | App löscht alle Daten, zeigt Anmeldung mit Hinweis | 003 K12 |
| Sperre während laufender Aktion | Token-Prüfung bei jeder Anfrage aus der DB, kein Cache | jede danach eintreffende Anfrage 401 | 003 K13 |
| Abmelden oder Sperr-Link-Anforderung ohne Verbindung | `KeineVerbindung` | Meldung, Vorgang nicht als erledigt anzeigen; beim Abmelden bleiben die Daten | 003 K14 |
| Abmelden, Gerät war schon gesperrt | 401 | als erledigt behandeln, Daten löschen | 003 K1 |
| Benachrichtigung (neue Bindung, Sperre) nicht versendbar | `VersandFehler` im Hintergrund-Job nach dem Commit | Bindung bzw. Sperre bleibt bestehen; Fehler-Log mit Konto-ID und Nachrichtentyp; keine Wiederholung (E8) | 003 K16, 019 K5, 003 K7 |
| Anmeldung mit unbekannter E-Mail | kein Konto | 202 wie sonst, nichts senden, Platzhaltercodes, Versand-Einträge, Mindestantwortzeit | 019 K6 |
| zwei Geräte schließen die Anmeldung gleichzeitig ab | `FOR UPDATE` auf `konto` serialisiert; das zuletzt gebundene gewinnt | das andere bekommt bei der nächsten Anfrage 401 und verhält sich wie gesperrt | 019 K9 |
| Vorgang-ID unbekannt | kein Eintrag | 404 `vorgang_unbekannt` | 001, 019 |
| Abschluss vor Bestätigung beider Codes | Flags | 409 `nicht_bestaetigt` | 001 K7, 019 K2 |
| ungültiges JSON oder fehlende Felder | Ktor `BadRequestException` | 400 ohne Echo der Eingabe | alle |
| Datenbank nicht erreichbar | `SQLException` | 503 `nicht_verfuegbar`, Log mit Ursache ohne Daten; App zeigt "Dienst gerade nicht erreichbar" | alle |
| Pflichtkonfiguration fehlt oder SMS-URL ohne `https://` | Start | Start bricht mit Name der Variable ab | alle |
| geschützter Speicher defekt | Ausnahme von `flutter_secure_storage` | Daten löschen, Willkommensseite mit Hinweis "Bitte neu anmelden" | 002, 003 |

## Sicherheit

Vertrauensgrenzen: App ↔ Backend (Internet, TLS am vorgelagerten Proxy), Backend ↔ SMTP-Relay (SMTP mit STARTTLS-Pflicht, Port 587), Backend ↔ SMS-Anbieter (HTTPS), Backend ↔ PostgreSQL, E-Mail-Postfach ↔ Sperrseite (Browser). Schützenswert: Codes, Geräte-Token, Sperr-Link-Token, App-PIN, Name, E-Mail-Adresse, Mobilnummer, SMTP- und SMS-Zugangsdaten.

| Bedrohung | Gegenmaßnahme |
|---|---|
| Code erraten | 6 Ziffern, 5 Versuche je Code, höchstens 5 Codes je Empfänger und Stunde: höchstens 25 Versuche pro Stunde bei 10^6 Möglichkeiten; atomarer Zähler; konstanter Vergleich |
| Konto übernehmen über neues Gerät | beide Kanäle müssen bestätigt sein; altes Gerät wird gesperrt und per E-Mail mit Sperr-Link informiert |
| Herausfinden, ob eine Adresse ein Konto hat (Antworten) | gleiche Antworten, Platzhaltercodes, gleiche Versandgrenzen, Sperrlink-Reservierung bleibt auch nach Versandfehler (001 K23, 003 K8, K15, 019 K6) |
| Herausfinden, ob eine Adresse ein Konto hat (Laufzeit) | Versand im Hintergrund, wo die Antwort ohnehin gleich ist (Sperr-Links, Benachrichtigungen); sonst Versandbudget 3 s und Mindestantwortzeit 3,5 s für Registrierung, Anmeldung und neue Codes. Restrisiko: (a) ein Versandfehler bei der Anmeldung (019 K10) zeigt sich nur bei existierendem Konto (E7); (b) Unterschiede bei Datenbankzugriffen im Millisekundenbereich, die im Netzrauschen untergehen |
| SMS- oder E-Mail-Bombing | Versandgrenzen je Empfänger; zusätzlich Ratenbegrenzung je IP am vorgelagerten Proxy (Betrieb, kein Code) |
| Mitlesen oder Umleiten von E-Mails mit Codes und Sperr-Links zwischen Backend und Relay | STARTTLS ist Pflicht (`starttls.required`), Prüfung von Zertifikat und Hostname, JDK-Truststore, kein Rückfall auf Klartext. Abschalten der TLS-Pflicht nur über `SmtpEinstellungen` im Testcode, nie über eine Umgebungsvariable; ein Test belegt, dass ein Server ohne STARTTLS zu `VersandFehler` führt |
| Hängender Mail- oder SMS-Dienst blockiert das Backend | Zeitgrenzen für Verbindung, Lesen und Schreiben (je 3 s), Versandbudget pro Anfrage |
| Kopfzeilen-Einschleusung in E-Mails | Empfänger ist eine geprüfte Adresse ohne Leer- und Steuerzeichen; Betreff und Text sind feste Texte plus Code bzw. Link aus dem Backend; keine Namen in Nachrichten |
| Diebstahl der Datenbank | Codes und Empfänger nur als HMAC mit Server-Schlüssel, Tokens nur als SHA-256; Namen, E-Mail und Nummer im Klartext (für Versand und REQ-004 nötig), Schutz durch Verschlüsselung des Datenträgers beim Hoster |
| gestohlenes Gerät | PIN oder Biometrie; nach 5 Fehlversuchen Selbstsperre (Token bleibt bis zur Bestätigung, damit die Sperre im Backend ankommt); Sperr-Link per E-Mail; Anmeldung auf neuem Gerät sperrt das alte |
| alter Sperr-Link sperrt ein später gebundenes Gerät | Sperr-Link wirkt nur auf das Gerät, das bei seiner Erzeugung gebunden war (003 K3, K17) |
| gestohlenes und gerootetes Gerät | Restrisiko: Token und PIN-Hash liegen hardwaregestützt verschlüsselt, ein Angreifer mit Root kann sie dennoch auslesen und die 10^6 PINs offline durchprobieren. Zahlungen brauchen zusätzlich die starke Authentifizierung der Bank (REQ-009). Sperr-Link hilft. Root-Erkennung ist REQ-016 K3 (noch `draft`) |
| Virenscanner verbraucht Sperr-Link | Sperren nur per POST nach Knopfdruck |
| Sperr-Link landet in Logs oder Referer | `Referrer-Policy: no-referrer`, `Cache-Control: no-store`; Backend loggt keine Anfragen mit Query; Proxy-Zugriffslogs ohne Query (Betrieb) |
| Einschleusen in die Sperrseite | Seite übernimmt keine Eingaben außer einem formatgeprüften Token; kein Eingabeformular; Sicherheits-Kopfzeilen wie oben |
| Fremde Vorgänge abschließen | Vorgang-ID ist UUIDv4 (122 Bit Zufall) und wird nur über TLS übertragen; Abschluss erst nach beiden Codes |
| Daten in Logs (Art. 13) | Logs nur mit Vorgang-ID, Konto-ID, Kanal und Fehlerart; `toString` der Datenklassen ohne personenbezogene Felder; Angus-Mail-Debug-Ausgabe aus; Eigenschaftstest prüft die Log-Ausgabe |
| Secrets im Repo | DB-Zugang, HMAC-Schlüssel, SMTP- und SMS-Zugangsdaten nur als Umgebungsvariablen; Tests erzeugen eigene Zufallswerte |
| Kontodaten in der App-Vorschau | `FLAG_SECURE` (Android), deckende Ansicht (iOS) |
| Neuinstallation auf iOS | Schlüsselbund-Einträge überleben die Deinstallation; nach Neuinstallation ist dasselbe Gerät weiter gebunden und verlangt die PIN. Hingenommen, weil es dasselbe Gerät bleibt |

## Test-Eigenschaften
Backend mit `kotest-property`, App mit `kiri_check`.

1. Für jede Zeichenkette gilt: die PIN-Regel akzeptiert genau dann, wenn sie aus 6 ASCII-Ziffern besteht, nicht aus sechs gleichen und keine der 10 lückenlosen Folgen ist. Zusätzlich vollständig: von allen 10^6 Ziffernfolgen sind genau 999 980 gültig. (REQ-001 K19-21, App)
2. Für jeden Namen aus 1 bis 100 Codepoints, die alle Buchstaben, kombinierende Zeichen, Bindestriche, Apostrophe oder Leerzeichen sind, mit mindestens einem Buchstaben und ohne Leerraum außen, gilt: er wird angenommen. (REQ-001 K3, K28, App und Backend)
3. Gegeneigenschaft: Für jede Zeichenkette, die nach dem Trimmen leer ist, mehr als 100 Codepoints hat oder mindestens einen Codepoint außerhalb der erlaubten Menge enthält, gilt: sie wird mit `leer`, `zu_lang` bzw. `ungueltig` abgelehnt, und es wird nichts versendet. Grenzwerte 100 und 101 Codepoints, auch mit Zeichen außerhalb der BMP und mit zerlegten Akzenten. (REQ-001 K10, K28, App und Backend)
4. Für jede E-Mail-Adresse gilt: Normalisieren ist idempotent, und zwei Adressen, die sich nur in Groß- und Kleinschreibung oder äußeren Leerzeichen unterscheiden, landen beim selben Konto. (REQ-001 K4)
5. Für jede Nummer `+49` gefolgt von `15`, `16` oder `17` und dann 8 oder 9 weiteren Ziffern (nationale Rufnummer ohne 0 also 10 oder 11 Stellen, z. B. `+491701234567`, `+4915112345678`) wird die Nummer angenommen; für jede andere formal gültige Nummer (andere Ländervorwahl, deutsches Festnetz) wird sie mit `nicht_unterstuetzt` abgelehnt. (REQ-001 K8, K9)
6. Für jede Folge von Versandanfragen an einen Empfänger gilt: zwei erlaubte liegen mindestens 60 s auseinander, in keinem 60-Minuten-Fenster sind mehr als 5 erlaubt, und jede abgelehnte Anfrage hätte eine der beiden Regeln verletzt. `wartenBis` liegt nie in der Vergangenheit. Für zwei Empfänger gilt zusätzlich: entweder an beide oder an keinen, und `wartenBis` ist das spätere der beiden. (REQ-001 K17, K18, K31)
7. Für jede Folge von Code-Eingaben gilt: höchstens 5 falsche werden gezählt, `verbleibendeVersuche` = 5 − Fehlversuche, nach dem fünften Fehlversuch wird auch der richtige Code abgelehnt. (REQ-001 K13, K14)
8. Für jedes Code-Alter a gilt: angenommen genau dann, wenn a ≤ 10 min; für jedes Sperr-Link-Alter a: gültig genau dann, wenn a ≤ 30 min und unbenutzt. (REQ-001 K15, REQ-003 K5, K9)
9. Für jede Hintergrunddauer d gilt: die App verlangt Entsperren genau dann, wenn d > 5 min. (REQ-002 K2, K3, App)
10. Für jede Folge von PIN-Eingaben, auch mit App-Neustarts dazwischen, gilt: der Zähler ist die Zahl der Fehlversuche seit der letzten richtigen Eingabe, und gesperrt wird genau beim fünften Fehlversuch in Folge. Für jede Folge von Antworten auf die Selbstsperre (keine Verbindung, 5xx, 204, 401) gilt: `geraete_token` und `selbstsperre_ausstehend` sind genau dann gelöscht, wenn eine Antwort 204 oder 401 war. (REQ-002 K9-11, App)
11. Für jede Folge von n Bindungen an ein Konto, auch parallel, gilt: danach ist genau ein Token gültig, alle anderen bekommen 401. (REQ-019 K3, K4, K9, REQ-003 K6, K13)
12. Für jede Folge aus Bindungen, Abmeldungen, Sperren und Sperr-Link-Erzeugungen gilt: ein bestätigter Sperr-Link sperrt genau dann ein Gerät, wenn das bei seiner Erzeugung gebundene Gerät noch gebunden ist. (REQ-003 K3, K17)
13. Für n parallele Registrierungen mit derselben E-Mail-Adresse oder Mobilnummer entsteht höchstens ein Konto. (REQ-001 K25)
14. Für jede gültige Registrierungs- und Anmeldeeingabe gilt: die Log-Ausgabe enthält weder Namen, E-Mail-Adresse, Mobilnummer, Code noch Token. (Artikel 13)
15. Für jede E-Mail-Adresse gilt: Antwortstatus und Antwortkörper von `POST /v1/anmeldungen`, `POST /v1/vorgaenge/{id}/codes` und `POST /v1/sperrlinks` sind gleich, egal ob ein Konto existiert und ob der Sperr-Link-Versand scheitert. (REQ-019 K6, REQ-003 K8, K15)
16. Für jede Antwort von `POST /v1/registrierungen`, `POST /v1/anmeldungen` und `POST /v1/vorgaenge/{id}/codes` und jede Versanddauer (sofort, langsam, länger als das Budget, Fehler) gilt: die Antwortzeit liegt zwischen Mindestantwortzeit und Mindestantwortzeit plus einer kleinen Toleranz (Test mit verkleinerten Werten). (REQ-001 K23, REQ-019 K6)

## Verfassungs-Check
- [x] Einfachheit (Art. 7): neue Abhängigkeiten nur mit ADR 0003 bis 0006 (`angus-mail` in ADR 0004). Kein ORM, kein State-Management-Paket, kein HTTP-Client-Paket (JDK `HttpClient`, `dart:io`), keine Bibliothek für Telefonnummern, kein SDK eines Versandanbieters. Drei Schnittstellen mit nur einer echten Implementierung, siehe Abweichungen.
- [x] Echt vor Attrappe (Art. 6): Backend-Tests laufen gegen echtes PostgreSQL (eingebettet, ohne Docker) und die echte Ktor-Anwendung. Attrappen nur für den Versand (mit Vertragstests: `SmtpVersand` gegen einen minimalen SMTP-Testserver über echtes SMTP, `SmsApiVersand` gegen einen Ktor-Stub, der die dokumentierten Anfragen und Antworten des Anbieters nachbildet), für das Backend in den Widget-Tests der App (mit Vertragsbeispielen, die das Backend selbst prüft) und für Biometrie (Plattform unter Linux nicht vorhanden, manuelle Prüfung oben).
- [x] Sicher als Standard (Art. 8): Bedrohungsbetrachtung oben; alle Eingaben im Backend geprüft; TLS zum Relay und zum SMS-Anbieter Pflicht; keine Secrets im Repo.
- [x] Ehrlich scheitern (Art. 9): jeder FALLS-Fall hat eine Zeile; technische Fehler werden mit Kontext ohne personenbezogene Daten geloggt; die App zeigt für jede Fehlerart eine eigene verständliche Meldung. Ausnahmen, bei denen die Person bewusst keinen Fehler sieht (003 K15, K16), sind von der Spec verlangt und werden geloggt.
- [x] Kein Kundengeld, keine Schlüssel auf dem Gerät (Art. 11): auf dem Gerät liegt nur das eigene Geräte-Token, kein Anbieter-Schlüssel.
- [x] Datenschutz (Art. 13): PIN bleibt auf dem Gerät; Empfänger in Versandgrenzen nur als HMAC; Registrierungsdaten nach 24 h gelöscht; Relay, SMS-Anbieter und Datenbank mit Verarbeitung in der EU (ADR 0003, 0004).
- [x] Barrierefrei (Art. 14): jede neue Seite mit Semantik-Labels; Widget-Tests mit `labeledTapTargetGuideline`, `androidTapTargetGuideline`, `textContrastGuideline` und `TextScaler.linear(2.0)` ohne Überlauf; die Sperrseite ist schlichtes HTML mit Überschrift und einem beschrifteten Knopf; TalkBack und VoiceOver manuell.

## Abweichungen
- Art. 7, Schnittstelle `Nachrichtenversand` mit einer echten Implementierung (`Versand`, verteilt auf `SmtpVersand` und `SmsApiVersand`) und einer Attrappe im Testcode: Relay und SMS-Anbieter sind in Tests nicht verfügbar und kosten pro Nachricht; Art. 6 verlangt dafür eine Attrappe mit Vertragstest. Begründung wie ADR 0002, festgehalten in ADR 0004. `SmtpVersand` und `SmsApiVersand` bekommen keine eigene Schnittstelle. Verworfen: Relay und Anbieter direkt aus der Ablauflogik aufrufen (nicht testbar ohne echte Nachrichten).
- Art. 7, Schnittstellen `KontoApi` und `Biometrie` in der App: Widget-Tests können weder das Backend noch die Biometrie der Plattform erreichen. Verworfen: `HttpOverrides` in allen Widget-Tests (koppelt jeden Akzeptanztest an HTTP-Details).

## Entscheidungen des Nutzers (2026-12-11)
| Nr. | Frage | Entscheidung |
|---|---|---|
| E1 | Datenbank jetzt oder zuerst im Speicher? | PostgreSQL jetzt (ADR 0003). |
| E2 | Versandweg für E-Mail und SMS | E-Mail per SMTP (Angus Mail), zuerst über ein EU-Relay, später eigener Mailserver per Konfiguration möglich; SMS über HTTP-API eines EU-Anbieters (ADR 0004). Anbieterwahl vor dem ersten Deployment. |
| E3 | Wo laufen Backend und Datenbank? | später Hetzner; vorerst Deployment auf einem Ubuntu-Server in Docker, langfristig Kubernetes. Nicht Teil dieses Features. |
| E4 | Mobilnummer ohne Bibliothek prüfen | ja, nur Format; Bereich nach Entscheidung vom 2026-12-11 nur deutsche Mobilfunknummern. |
| E5 | Sperr-Link erst nach Knopfdruck | ja, REQ-003 K3 präzisiert. |
| E6 | Namen höchstens 100 Zeichen, nur erlaubte Zeichen | ja, REQ-001 K28. |
| E7 | Restrisiko Versandfehler bei Anmeldung verrät Konto | hingenommen. |
| E8 | Sicherheits-Benachrichtigungen ohne Wiederholung | ja für die erste Version, REQ-003 K16. |
| E9 | `FLAG_SECURE` in der ganzen App | hingenommen, bei REQ-010 neu bewerten. |
| E10 | Zustimmung mit Zeitpunkt und Version speichern | ja, REQ-001 K29 und K30. |
