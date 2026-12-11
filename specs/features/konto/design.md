# Design: Konto und Anmeldung

Umsetzt: REQ-001, REQ-002, REQ-003, REQ-019

Vorgeschlagene Entscheidungen, auf denen dieses Design aufbaut (Status "vorgeschlagen", der Nutzer muss sie annehmen, bevor die Umsetzung beginnt):
- `decisions/0003-persistenz-postgresql.md`: PostgreSQL ab jetzt, Tests gegen echte PostgreSQL ohne Docker
- `decisions/0004-nachrichtenversand.md`: E-Mail und SMS über einen Anbieter in der EU hinter einer eigenen Schnittstelle
- `decisions/0005-geraeteschutz-app.md`: geschützter Speicher und Biometrie in der App, App-PIN nur auf dem Gerät
- `decisions/0006-geraetebindung-und-api-vertrag.md`: Geräte-Token statt Sitzungen, gemeinsame Vertragsbeispiele für App und Backend

## Ansatz

**Grundidee.** Ein Konto hat höchstens ein Geräte-Token. Das Backend kennt nur dessen Hash. Binden heißt: neues Token erzeugen und den Hash am Konto ersetzen; Sperren und Abmelden heißt: den Hash löschen. Damit ist "ein Gerät pro Konto" (REQ-019 K3) eine Eigenschaft des Datenmodells, und jede Anfrage eines gesperrten Geräts scheitert sofort, weil das Backend das Token bei jeder Anfrage in der Datenbank nachschlägt (kein Cache).

Die App-PIN verlässt das Gerät nie. Sie wird lokal geprüft (Hash im geschützten Speicher), damit das Entsperren ohne Netz funktioniert (REQ-002 K12). Das Backend sieht nur bestätigte E-Mail-Adresse und Mobilnummer und gibt danach ein Geräte-Token aus.

**Backend (Kotlin, Ktor).** Neue Pakete unter `eu.digiro.backend`:
- `konto`: Routen, Ablauflogik (Registrierung, Anmeldung, Codes, Sperr-Links, Gerätebindung), reine Prüfregeln (`Eingaben`, `Versandgrenze`), SQL-Zugriff mit JDBC, HTML der Sperrseite, Aufräumjob.
- `versand`: Schnittstelle `Nachrichtenversand` mit der Implementierung für den gewählten Anbieter (ADR 0004).
- `datenbank`: `DataSource` und Flyway-Migrationen (`src/main/resources/db/migration/V1__konto.sql`).
- `Application.module(abh: Abhaengigkeiten)` bekommt Datenquelle, `java.time.Clock`, `Nachrichtenversand`, HMAC-Schlüssel, öffentliche URL und Mindestantwortzeit übergeben; `Main.kt` baut sie aus Umgebungsvariablen. Fehlt eine Pflichtvariable, bricht der Start mit einer Meldung ab, die den Variablennamen nennt (nicht den Wert).

**Ablauf Registrierung (REQ-001) und Anmeldung (REQ-019).** Beide sind ein "Vorgang" mit zwei Kanälen (`email`, `sms`):
1. App sendet Angaben (Registrierung) bzw. nur die E-Mail-Adresse (Anmeldung). Backend prüft, legt einen Vorgang an, erzeugt pro Kanal einen 6-stelligen Code und versendet ihn. Gibt es die E-Mail-Adresse bei der Registrierung schon, geht statt des E-Mail-Codes ein Anmelde-Hinweis raus (K23). Gibt es bei der Anmeldung kein Konto, wird nichts versendet (REQ-019 K6). In beiden Fällen legt das Backend trotzdem Code-Einträge (mit nie versendetem Zufallscode) und Versand-Einträge an, damit sich Antworten, Fehlversuchszähler und Wartezeiten nicht unterscheiden.
2. App sendet je Kanal den Code. Backend zählt Fehlversuche atomar, prüft Alter (10 Minuten) und Versuche (5).
3. Sind beide Kanäle bestätigt, lässt die App die PIN zweimal eingeben (REQ-001 K5, K6, K22), dann ruft sie den Abschluss auf. Das Backend legt das Konto an (Registrierung) bzw. ersetzt das Geräte-Token (Anmeldung, sperrt damit das alte Gerät) und gibt das neue Token zurück. Bei der Anmeldung geht danach eine Benachrichtigung mit Sperr-Link an die E-Mail-Adresse des Kontos (REQ-019 K5); war vorher ein Gerät gebunden, steht in derselben E-Mail, dass es gesperrt wurde (REQ-003 K7). Eine E-Mail statt zwei.
4. App speichert Token, PIN-Hash und Kontodaten im geschützten Speicher.

**Sperr-Link (REQ-003).** "Gerät verloren?" schickt `POST /v1/sperrlinks`. Antwort ist immer gleich (K8). Die E-Mail enthält `https://<öffentliche URL>/sperren?t=<Token>`. `GET /sperren` zeigt eine HTML-Seite mit einem Knopf "Gerät jetzt sperren"; erst `POST /sperren` sperrt. Grund: Virenscanner von E-Mail-Diensten rufen Links automatisch ab und würden sonst Links verbrauchen und das gerade neu gebundene Gerät sperren (siehe offene Entscheidung E5).

**Versandgrenzen (REQ-001 K17, K18; REQ-003 K11; REQ-019 K8).** Je Empfänger (HMAC der normalisierten Adresse bzw. Nummer) werden Versandzeitpunkte gespeichert. Vor jedem Versand reserviert das Backend in einer kurzen Transaktion unter `pg_advisory_xact_lock` einen Platz, versendet außerhalb der Transaktion und löscht die Reservierung, falls der Versand scheitert. Gezählt werden Codes, Anmelde-Hinweise und angeforderte Sperr-Links. Benachrichtigungen, die das System selbst auslöst (neue Gerätebindung, Sperre), zählen nicht und werden nie zurückgehalten, sonst käme die Sicherheits-E-Mail direkt nach einer Anmeldung wegen der 60-Sekunden-Regel nicht an.

**App (Flutter).** Neues Verzeichnis `app/lib/src/konto/`:
- `eingaben.dart`: Prüfregeln für Namen, E-Mail, Mobilnummer, App-PIN (gleiche Regeln wie im Backend; das Backend entscheidet).
- `pin_hash.dart`: PBKDF2-HMAC-SHA256 mit `package:crypto`, 16 Byte Salz.
- `konto_api.dart`: abstrakte Klasse `KontoApi` mit Ergebnis-Typen; `http_konto_api.dart` implementiert sie mit `dart:io` `HttpClient` (keine neue Abhängigkeit). Basis-URL per `--dart-define=DIGIRO_API_URL`.
- `geraetespeicher.dart`: typisierter Zugriff auf `FlutterSecureStorage` (Token, PIN-Hash, Fehlversuche, Biometrie an/aus, Kontodaten-Cache, ausstehende Selbstsperre) und `loeschen()`.
- `biometrie.dart`: abstrakte Klasse `Biometrie` (`verfuegbar`, `einschalten`, `entsperren`, `ausschalten`) und `PlattformBiometrie` mit `local_auth` (nur Verfügbarkeit) und einem biometrisch geschützten Eintrag in `flutter_secure_storage` (ADR 0005).
- `sitzung.dart`: `Sitzung extends ChangeNotifier` mit Zustand `ohneKonto | gesperrt | entsperrt(offline: bool)`, PIN-Prüfung, Fehlversuchszähler, 5-Minuten-Regel über `AppLifecycleListener` und eine übergebene Uhr (`DateTime Function()`).
- `seiten/`: Willkommen, Registrierung, Codes, PIN festlegen, Entsperren, Anmelden, Gerät verloren, Start (zeigt die Kontodaten), Einstellungen (Biometrie, Abmelden).
- `app.dart` entscheidet anhand von `Sitzung` per `ListenableBuilder`, welche Seite sichtbar ist. Kein State-Management-Paket.

Native Teile, nur auf echten Geräten prüfbar:
- Android `MainActivity.kt`: erbt von `FlutterFragmentActivity` (Biometrie-Dialog braucht das) und setzt `WindowManager.LayoutParams.FLAG_SECURE`, damit die Vorschau der zuletzt genutzten Apps keine Kontodaten zeigt (REQ-002 K4).
- iOS `SceneDelegate.swift`: legt bei `sceneWillResignActive` eine deckende Ansicht über das Fenster und entfernt sie bei `sceneDidBecomeActive` (REQ-002 K4). `Info.plist`: `NSFaceIDUsageDescription`.

**Nicht automatisierbar unter Linux** (manuell auf Gerät oder Emulator prüfen, Protokoll im PR):

| Kriterium | Was manuell geprüft wird | Automatisiert wird trotzdem |
|---|---|---|
| REQ-002 K4 | App-Vorschau im App-Umschalter (Android, iOS) zeigt keine Kontodaten | Sperrseite enthält im Widget-Baum keine Kontodaten |
| REQ-002 K6, K7 | echter Biometrie-Dialog, Abbruch, Fehlschlag | Ablauf mit `Biometrie`-Fake |
| REQ-002 K8 | neuen Finger/neues Gesicht anlegen, danach öffnen: Biometrie aus, PIN verlangt (Android und iOS getrennt) | Ablauf mit Fake-Ergebnis `merkmaleGeaendert` |
| REQ-001 K1, REQ-003 K2, REQ-019 K1, K5 | Zustellung echter E-Mails und SMS beim gewählten Anbieter (Staging) | Versand über aufzeichnenden Fake, Anbieter-Client per Vertragstest |
| REQ-003 K3 | Sperr-Link aus echter E-Mail im Browser des Telefons öffnen | GET/POST `/sperren` per API-Test |
| Artikel 14 | TalkBack und VoiceOver auf allen neuen Seiten | Semantik-Richtlinien und 200 % Schrift in Widget-Tests |

## Schnittstellen und Verträge

### HTTP-API (App ↔ Backend)
Alle Anfragen und Antworten JSON, UTF-8. Beispiele für jede Zeile stehen in `vertraege/konto.json` (ADR 0006); App und Backend prüfen ihre Seite gegen dieselben Beispiele. `kanal` ist `"email"` oder `"sms"`. Zeitpunkte als ISO-8601 in UTC.

| Methode, Pfad | Anfrage | Erfolg | Fehler | REQ |
|---|---|---|---|---|
| `POST /v1/registrierungen` | `{vorname, nachname, email, mobilnummer, volljaehrig: bool, zustimmungNutzungsbedingungen: bool, zustimmungDatenschutz: bool}` | 202 `{vorgangId}` | 422 `eingabe_ungueltig`, 429 `warten`, 503 `versand_fehlgeschlagen` | 001 |
| `POST /v1/anmeldungen` | `{email}` | 202 `{vorgangId}` | 422, 429, 503 | 019 |
| `POST /v1/vorgaenge/{id}/codes` | `{kanal}` | 202 `{}` | 404 `vorgang_unbekannt`, 429, 503 | 001 K16-18, 019 K8 |
| `POST /v1/vorgaenge/{id}/bestaetigungen` | `{kanal, code}` | 200 `{emailBestaetigt, smsBestaetigt}` | 400 `code_falsch`, 410 `code_ungueltig`, 409 `mobilnummer_vergeben`, 404 | 001 K5, K13-15, K24; 019 K7 |
| `POST /v1/vorgaenge/{id}/abschluss` | `{}` | 201 `{geraeteToken, konto}` | 409 `nicht_bestaetigt`, 409 `konto_existiert`, 404 | 001 K7, K25; 019 K2-5 |
| `GET /v1/konto` | Token | 200 `konto` | 401 `geraet_nicht_gebunden` | 002 K12, 003 K12 |
| `DELETE /v1/geraet` | Token | 204 | 401 | 003 K1 |
| `POST /v1/geraet/sperre` | Token | 204 | 401 | 002 K10, 003 K6, K7 |
| `POST /v1/sperrlinks` | `{email}` | 202 `{}` | 422, 429 | 003 K2, K8, K11 |
| `GET /sperren?t=…` | Link aus E-Mail | 200 HTML: Bestätigungsknopf, oder "abgelaufen" mit Formular für einen neuen Link, oder "bereits verwendet" | | 003 K3, K9, K10 |
| `POST /sperren` | Formular `t` | 200 HTML "Gerät gesperrt" | 200 HTML "abgelaufen"/"bereits verwendet" | 003 K3, K5, K9, K10 |

- `konto` = `{vorname, nachname, email, mobilnummer}`.
- Token: Kopfzeile `Authorization: Bearer <geraeteToken>`, geprüft mit dem Ktor-Plugin `Authentication` (`bearer`).
- Fehlerform: `{fehler: <code>, …}` mit diesen Zusatzfeldern:
  - `eingabe_ungueltig`: `felder: {<feld>: <grund>}`, Gründe `leer`, `ungueltig`, `nicht_sepa`, `zu_lang`, `fehlt`.
  - `warten`: `kanal`, `grund: "frist" | "limit"`, `wartenBis`. `frist` = 60-Sekunden-Regel (App zeigt Sekunden), `limit` = 5 pro Stunde (App zeigt Uhrzeit).
  - `versand_fehlgeschlagen`: `kanal`, optional `vorgangId` (wenn der Vorgang angelegt wurde und nur ein Kanal fehlte).
  - `code_falsch`: `kanal`, `verbleibendeVersuche`.
  - `code_ungueltig`: `kanal`, `grund: "zu_viele_versuche" | "abgelaufen"`.
- Mindestantwortzeit: `POST /v1/registrierungen`, `POST /v1/anmeldungen` und `POST /v1/sperrlinks` antworten frühestens nach `abh.mindestantwortzeit` (Standard 1500 ms, per `delay`), damit die Laufzeit nicht verrät, ob ein Konto existiert.
- `POST /v1/sperrlinks` antwortet auch dann 202, wenn der Versand scheitert (Fehler wird geloggt). REQ-003 K14 verlangt eine Meldung nur bei fehlender Verbindung der App; ein Versandfehler nur bei existierendem Konto würde die Existenz verraten.

### Backend-intern
```kotlin
interface Nachrichtenversand {
    /** Wirft VersandFehler, wenn der Anbieter die Nachricht nicht angenommen hat. */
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

sealed interface Versandpruefung { data object Erlaubt; data class Warten(val grund: Grund, val bis: Instant) }
fun pruefeVersand(bisher: List<Instant>, jetzt: Instant): Versandpruefung   // reine Funktion, REQ-001 K17, K18
```
Texte der Nachrichten (deutsch, nur Text, kein HTML, keine Namen) liegen im Paket `versand`. `toString()` von `Nachricht` gibt Empfänger und Code nicht aus.

### App-intern
```dart
abstract class KontoApi {
  Future<Ergebnis<String>> registrieren(Registrierungsdaten d);   // vorgangId
  Future<Ergebnis<String>> anmelden(String email);
  Future<Ergebnis<void>> neuerCode(String vorgangId, Kanal k);
  Future<Ergebnis<Bestaetigt>> bestaetige(String vorgangId, Kanal k, String code);
  Future<Ergebnis<Bindung>> abschliessen(String vorgangId);        // Token + Kontodaten
  Future<Ergebnis<Kontodaten>> konto(String token);
  Future<Ergebnis<void>> abmelden(String token);
  Future<Ergebnis<void>> selbstSperren(String token);
  Future<Ergebnis<void>> sperrLinkAnfordern(String email);
}
// Ergebnis = Erfolg(wert) | ApiFehler(code, felder) | KeineVerbindung | NichtGebunden

abstract class Biometrie {
  Future<bool> verfuegbar();
  Future<BioErgebnis> einschalten();   // erfolg | abgebrochen | nichtVerfuegbar
  Future<BioErgebnis> entsperren();    // erfolg | abgebrochen | fehlgeschlagen | merkmaleGeaendert
  Future<void> ausschalten();
}
```
`KeineVerbindung` = `SocketException`, `HandshakeException` oder Zeitüberschreitung (10 s). `NichtGebunden` = 401; die App löscht dann alle Daten und zeigt die Anmeldung (REQ-003 K12).

## Datenmodell

### PostgreSQL (`V1__konto.sql`)
| Tabelle | Spalten | Regeln |
|---|---|---|
| `konto` | `id uuid pk`, `vorname text`, `nachname text`, `email text unique`, `mobilnummer text unique`, `geraet_token_hash bytea unique null`, `gebunden_am timestamptz null`, `angelegt_am timestamptz` | `email` klein geschrieben und getrimmt; `mobilnummer` in E.164. Eindeutigkeit per Constraint (K4, K25). Ein Token-Feld = höchstens ein Gerät (019 K3). |
| `vorgang` | `id uuid pk` (zufällig, UUIDv4), `art text check in ('registrierung','anmeldung')`, `konto_id uuid null fk on delete cascade`, `vorname`, `nachname`, `email`, `mobilnummer` (alle null bei Anmeldung), `email_bestaetigt bool`, `sms_bestaetigt bool`, `erstellt_am` | älter als 24 h = unbekannt und wird gelöscht (K27) |
| `code` | `empfaenger_hash bytea pk`, `vorgang_id uuid fk on delete cascade`, `kanal text`, `code_hash bytea`, `erstellt_am`, `fehlversuche int check (fehlversuche between 0 and 5)` | ein gültiger Code je Empfänger; neuer Code ersetzt den alten (K16) |
| `versand` | `empfaenger_hash bytea`, `gesendet_am timestamptz`, Index auf beiden | Einträge älter als 60 min werden gelöscht |
| `sperrlink` | `token_hash bytea pk`, `konto_id uuid fk on delete cascade`, `erstellt_am`, `benutzt_am null` | gültig bis `erstellt_am + 30 min`, einmal (003 K5); nach Ablauf gelöscht |

- `empfaenger_hash`, `code_hash` = HMAC-SHA256 mit dem Server-Schlüssel `DIGIRO_HMAC_SCHLUESSEL` (mindestens 32 Byte, Base64). Bei der Anmeldung ohne Konto ist der SMS-Empfänger `HMAC("sms-ohne-konto:" + email)`.
- `geraet_token_hash`, `sperrlink.token_hash` = SHA-256 eines 32-Byte-Zufallswerts (`SecureRandom`); das Token selbst wird nur einmal ausgegeben (Base64url).
- Code: 6 Ziffern aus `SecureRandom`, Vergleich über `MessageDigest.isEqual` der HMACs.
- Fehlversuch: `UPDATE code SET fehlversuche = fehlversuche + 1 WHERE empfaenger_hash = ? AND fehlversuche < 5 RETURNING fehlversuche` (atomar, auch bei parallelen Eingaben).
- Binden (Anmeldung): in einer Transaktion `SELECT … FROM konto WHERE id = ? FOR UPDATE`, alten Hash merken, neuen setzen, Vorgang löschen, Sperrlink-Eintrag anlegen. Nach dem Commit Benachrichtigung senden.
- Registrierung abschließen: `INSERT INTO konto` mit neuem Token-Hash; Verletzung des Unique-Constraints → `konto_existiert` (K25).
- Aufräumjob: Coroutine im `Application`-Scope, alle 10 Minuten `DELETE` für Vorgänge > 24 h, Versand-Einträge > 60 min, Sperrlinks > 30 min. Zusätzlich gelten abgelaufene Einträge beim Zugriff sofort als nicht vorhanden. Damit sind Registrierungsangaben spätestens 24 h 10 min nach Beginn physisch gelöscht.

Eingaberegeln (Backend und App gleich, Backend maßgeblich):
- Vor- und Nachname: nach Trimmen nicht leer (K10); erlaubt sind Buchstaben (`\p{L}`), kombinierende Zeichen (`\p{M}`), Bindestrich, Apostroph (`'` und `’`), Leerzeichen (K3); höchstens 100 Zeichen (siehe E6).
- E-Mail: getrimmt, höchstens 254 Zeichen, genau ein `@`, nicht leerer lokaler Teil, Domain mit mindestens einem Punkt, keine Leer- oder Steuerzeichen. Danach klein geschrieben.
- Mobilnummer: App wählt die Ländervorwahl aus einer Liste der SEPA-Länder und setzt E.164 zusammen. Backend: `^\+[1-9][0-9]{7,14}$` sonst `ungueltig` (K8); Ländervorwahl nicht in der SEPA-Liste → `nicht_sepa` (K9). Die Liste der Vorwahlen wird aus der aktuellen EPC-Liste der SEPA-Länder (EPC409-09) abgeleitet und mit Quelle und Stand im Code vermerkt. Ob eine Nummer wirklich ein Mobilanschluss ist, zeigt erst die Zustellung der SMS (siehe E4).
- App-PIN: genau 6 ASCII-Ziffern (K19), nicht sechs gleiche (K20), keine der Folgen 012345, 123456, 234567, 345678, 456789, 987654, 876543, 765432, 654321, 543210 (K21). Es bleiben 999 980 gültige PINs.

### Gerät (`flutter_secure_storage`)
| Schlüssel | Inhalt |
|---|---|
| `geraete_token` | Token aus dem Abschluss |
| `pin_hash` | `pbkdf2-sha256$<iterationen>$<salz b64>$<hash b64>` |
| `pin_fehlversuche` | Zahl 0 bis 5 (REQ-002 K11) |
| `biometrie_an` | `true`/fehlt |
| `kontodaten` | JSON von `konto`, zuletzt geladen (REQ-002 K12) |
| `selbstsperre_ausstehend` | `true`/fehlt (REQ-002 K10 ohne Netz) |

Zweiter Speicherbereich `storageNamespace: 'digiro_bio'` mit einem Zufallswert, biometrisch geschützt: Android `AndroidOptions.biometric(enforceBiometrics: true, biometricType: strongBiometricOnly, requireBiometricsPerOperation: true, resetOnError: false)`, iOS `accessControlFlags: [biometryCurrentSet]`, `accessibility: unlocked_this_device`. Hauptbereich iOS ebenfalls `unlocked_this_device` (kein iCloud-Abgleich, nicht im Backup); Android-Backup ist schon abgeschaltet.

PBKDF2-Iterationen: Startwert 100 000; die Umsetzung misst auf einem Mittelklasse-Android-Gerät und senkt den Wert, bis eine Prüfung höchstens 500 ms dauert. Der Wert steht im gespeicherten Hash, spätere Änderungen bleiben lesbar.

## Fehlerbehandlung
| Fehlerfall | Erkennung | Reaktion | REQ |
|---|---|---|---|
| E-Mail oder Mobilnummer ungültig | App-Regel vor dem Senden; Backend 422 `ungueltig` | Feld markieren, Grund nennen, nichts senden | 001 K8 |
| Mobilnummer nicht aus dem SEPA-Raum | Backend 422 `nicht_sepa` (App bietet nur SEPA-Vorwahlen an) | Feld markieren, Grund nennen, nichts senden | 001 K9 |
| Vor- oder Nachname leer oder nur Leerzeichen | App-Regel; Backend 422 `leer` | Feld markieren, nicht fortsetzen | 001 K10 |
| Volljährigkeit nicht bestätigt | App: Knopf "Weiter" meldet fehlende Bestätigung; Backend 422 `volljaehrig: fehlt` | nicht fortsetzen | 001 K11 |
| Zustimmung fehlt | App wie oben; Backend 422 `fehlt` | nicht fortsetzen | 001 K12 |
| Code falsch | HMAC ungleich, Zähler < 5 | 400 `code_falsch` mit `verbleibendeVersuche`; App zeigt die Zahl | 001 K13, 019 K7 |
| Code fünfmal falsch | Zähler erreicht 5 | 410 `zu_viele_versuche`; App bietet "Neuen Code anfordern" | 001 K14, 019 K7 |
| Code älter als 10 Minuten | `jetzt - erstellt_am > 10 min` | 410 `abgelaufen`; App bietet neuen Code | 001 K15, 019 K7 |
| Neuer Code innerhalb von 60 s | `pruefeVersand` → `Warten(frist)` | 429, nichts senden; App zeigt Restsekunden | 001 K17, 019 K8, 003 K11 |
| 5 Nachrichten in 60 min | `pruefeVersand` → `Warten(limit)` | 429, nichts senden; App zeigt Uhrzeit | 001 K18, 019 K8, 003 K11 |
| PIN nicht genau 6 Ziffern | App-Regel | ablehnen, Regel nennen | 001 K19 |
| PIN sechs gleiche Ziffern | App-Regel | ablehnen, Regel nennen | 001 K20 |
| PIN lückenlose Folge | App-Regel | ablehnen, Regel nennen | 001 K21 |
| zweite PIN-Eingabe weicht ab | App-Vergleich | beide verwerfen, neu festlegen | 001 K22 |
| E-Mail-Adresse gehört schon zu einem Konto (Registrierung) | `SELECT` auf `konto.email` | gleiche Antwort 202, Anmelde-Hinweis statt Code, Platzhaltercode, Mindestantwortzeit | 001 K23 |
| Mobilnummer gehört zu anderem Konto | nach korrektem SMS-Code `SELECT` auf `konto.mobilnummer` | 409 `mobilnummer_vergeben`, Vorgang löschen; App verweist auf Anmeldung | 001 K24 |
| gleichzeitige Registrierung derselben Adresse/Nummer | Unique-Constraint beim `INSERT` | eine gewinnt, die andere 409 `konto_existiert`; App verweist auf Anmeldung | 001 K25 |
| keine Verbindung (App) | `KeineVerbindung` | Meldung "Keine Verbindung", Eingaben bleiben, Knopf "Erneut versuchen" | 001 K26, 019 K10 |
| Code nicht versendbar | `VersandFehler`, Reservierung zurücknehmen | 503 `versand_fehlgeschlagen` mit `kanal` (und `vorgangId`); App: Meldung, Eingaben bleiben, erneut versuchen sendet nur den fehlenden Kanal; Log mit Kanal und Vorgang-ID, ohne Empfänger | 001 K26, 019 K10 |
| Registrierung nach 24 h nicht abgeschlossen | Alter beim Zugriff; Aufräumjob | 404 `vorgang_unbekannt`, Daten gelöscht; App startet Registrierung neu mit noch eingegebenen Feldern | 001 K27 |
| Biometrie nicht verfügbar, aus, fehlgeschlagen oder abgebrochen | `verfuegbar() == false`, `biometrie_an` fehlt, `BioErgebnis` | PIN-Eingabe anbieten | 002 K7 |
| biometrische Merkmale geändert | `BioErgebnis.merkmaleGeaendert` (Android: Schlüssel dauerhaft ungültig; iOS: Eintrag mit `biometryCurrentSet` nicht mehr lesbar) | `biometrie_an` löschen, Bio-Bereich löschen, PIN verlangen mit Hinweis | 002 K8 |
| PIN falsch | Hash ungleich | Zähler +1 persistent, verbleibende Versuche anzeigen | 002 K9, K11 |
| PIN fünfmal falsch | Zähler = 5 | `selbstsperre_ausstehend` setzen, alle anderen Daten löschen, `POST /v1/geraet/sperre`; bei Erfolg oder 401 Rest löschen; ohne Netz beim nächsten Start erneut; Anmeldung (REQ-019) zeigen | 002 K10 |
| kein Netz beim Entsperren | `GET /v1/konto` → `KeineVerbindung` | entsperren, `kontodaten` aus dem Speicher mit Hinweis "Keine Verbindung" | 002 K12 |
| Aktion braucht Netz, keines da | `KeineVerbindung` | ablehnen, Grund nennen | 002 K13 |
| keine Kontodaten im Speicher und kein Netz | `kontodaten` fehlt | Startseite ohne Daten mit Hinweis "Keine Verbindung" | 002 K12 |
| Sperr-Link für unbekannte E-Mail | kein Konto | 202 wie sonst, nichts senden, Versand-Eintrag trotzdem, Mindestantwortzeit | 003 K8 |
| Sperr-Link älter als 30 min | Zeitvergleich | nichts sperren, Seite "abgelaufen" mit Formular für neuen Link | 003 K9 |
| Sperr-Link schon benutzt | `benutzt_am` gesetzt (Prüfung unter `FOR UPDATE`) | nichts sperren, Seite "bereits verwendet" | 003 K10 |
| Sperr-Link-Token unbekannt oder kein gültiges Base64url | Format- und DB-Prüfung | Seite "ungültiger Link" mit Formular für neuen Link; Token wird nicht in die Seite übernommen | 003 K3 |
| gesperrtes Gerät versucht Aktion | Token-Hash nicht am Konto → 401 | App löscht alle Daten, zeigt Anmeldung mit Hinweis | 003 K12 |
| Sperre während laufender Aktion | Token-Prüfung bei jeder Anfrage aus der DB, kein Cache | jede danach eintreffende Anfrage 401 | 003 K13 |
| Abmelden oder Sperr-Link-Anforderung ohne Verbindung | `KeineVerbindung` | Meldung, Vorgang nicht als erledigt anzeigen; beim Abmelden bleiben die Daten | 003 K14 |
| Abmelden, Gerät war schon gesperrt | 401 | als erledigt behandeln, Daten löschen | 003 K1 |
| Anmeldung mit unbekannter E-Mail | kein Konto | 202 wie sonst, nichts senden, Platzhaltercodes, Versand-Einträge, Mindestantwortzeit | 019 K6 |
| zwei Geräte schließen die Anmeldung gleichzeitig ab | `FOR UPDATE` auf `konto` serialisiert; das zuletzt gebundene gewinnt | das andere bekommt bei der nächsten Anfrage 401 und verhält sich wie gesperrt | 019 K9 |
| Benachrichtigung (neue Bindung, Sperre) nicht versendbar | `VersandFehler` nach Commit | Bindung bzw. Sperre bleibt bestehen; Fehler-Log mit Konto-ID und Nachrichtentyp; kein erneuter Versuch (siehe E8) | 019 K5, 003 K7 |
| Vorgang-ID unbekannt | kein Eintrag | 404 `vorgang_unbekannt` | 001, 019 |
| Abschluss vor Bestätigung beider Codes | Flags | 409 `nicht_bestaetigt` | 001 K7, 019 K2 |
| ungültiges JSON oder fehlende Felder | Ktor `BadRequestException` | 400 ohne Echo der Eingabe | alle |
| Datenbank nicht erreichbar | `SQLException` | 503 `nicht_verfuegbar`, Log mit Ursache ohne Daten; App zeigt "Dienst gerade nicht erreichbar" | alle |
| Pflichtkonfiguration fehlt | Start | Start bricht mit Name der Variable ab | alle |
| geschützter Speicher defekt | Ausnahme von `flutter_secure_storage` | Daten löschen, Willkommensseite mit Hinweis "Bitte neu anmelden" | 002, 003 |

## Sicherheit

Vertrauensgrenzen: App ↔ Backend (Internet, TLS am vorgelagerten Proxy), Backend ↔ Versandanbieter (HTTPS), Backend ↔ PostgreSQL, E-Mail-Postfach ↔ Sperrseite (Browser). Schützenswert: Codes, Geräte-Token, Sperr-Link-Token, App-PIN, Name, E-Mail-Adresse, Mobilnummer.

| Bedrohung | Gegenmaßnahme |
|---|---|
| Code erraten | 6 Ziffern, 5 Versuche je Code, höchstens 5 Codes je Empfänger und Stunde: höchstens 25 Versuche pro Stunde bei 10^6 Möglichkeiten; atomarer Zähler; konstanter Vergleich |
| Konto übernehmen über neues Gerät | beide Kanäle müssen bestätigt sein; altes Gerät wird gesperrt und per E-Mail mit Sperr-Link informiert |
| Herausfinden, ob eine Adresse ein Konto hat | gleiche Antworten, Platzhaltercodes, gleiche Versandgrenzen, Mindestantwortzeit (001 K23, 003 K8, 019 K6). Restrisiko: ein Versandfehler bei der Anmeldung (019 K10) zeigt sich nur bei existierendem Konto (E7) |
| SMS- oder E-Mail-Bombing | Versandgrenzen je Empfänger; zusätzlich Ratenbegrenzung je IP am vorgelagerten Proxy (Betrieb, kein Code) |
| Diebstahl der Datenbank | Codes und Empfänger nur als HMAC mit Server-Schlüssel, Tokens nur als SHA-256; Namen, E-Mail und Nummer im Klartext (für Versand und REQ-004 nötig), Schutz durch Verschlüsselung des Datenträgers beim Hoster |
| gestohlenes Gerät | PIN oder Biometrie; nach 5 Fehlversuchen Selbstsperre; Sperr-Link per E-Mail; Anmeldung auf neuem Gerät sperrt das alte |
| gestohlenes und gerootetes Gerät | Restrisiko: Token und PIN-Hash liegen hardwaregestützt verschlüsselt, ein Angreifer mit Root kann sie dennoch auslesen und die 10^6 PINs offline durchprobieren. Zahlungen brauchen zusätzlich die starke Authentifizierung der Bank (REQ-009). Sperr-Link hilft. Root-Erkennung ist REQ-016 K3 (noch `draft`) |
| Virenscanner verbraucht Sperr-Link | Sperren nur per POST nach Knopfdruck |
| Sperr-Link landet in Logs oder Referer | `Referrer-Policy: no-referrer`, `Cache-Control: no-store`; Backend loggt keine Anfragen mit Query; Proxy-Zugriffslogs ohne Query (Betrieb) |
| Einschleusen in die Sperrseite | Seite übernimmt keine Eingaben; `Content-Security-Policy: default-src 'none'; form-action 'self'; frame-ancestors 'none'`, `X-Content-Type-Options: nosniff` |
| Fremde Vorgänge abschließen | Vorgang-ID ist UUIDv4 (122 Bit Zufall) und wird nur über TLS übertragen; Abschluss erst nach beiden Codes |
| Daten in Logs (Art. 13) | Logs nur mit Vorgang-ID, Konto-ID, Kanal und Fehlerart; `toString` der Datenklassen ohne personenbezogene Felder; Eigenschaftstest prüft die Log-Ausgabe |
| Secrets im Repo | DB-Zugang, HMAC-Schlüssel, Anbieter-Schlüssel nur als Umgebungsvariablen; Tests erzeugen eigene Zufallswerte |
| Kontodaten in der App-Vorschau | `FLAG_SECURE` (Android), deckende Ansicht (iOS) |
| Neuinstallation auf iOS | Schlüsselbund-Einträge überleben die Deinstallation; nach Neuinstallation ist dasselbe Gerät weiter gebunden und verlangt die PIN. Hingenommen, weil es dasselbe Gerät bleibt |

## Test-Eigenschaften
Backend mit `kotest-property`, App mit `kiri_check`.

1. Für jede Zeichenkette gilt: die PIN-Regel akzeptiert genau dann, wenn sie aus 6 ASCII-Ziffern besteht, nicht aus sechs gleichen und keine der 10 lückenlosen Folgen ist. Zusätzlich vollständig: von allen 10^6 Ziffernfolgen sind genau 999 980 gültig. (REQ-001 K19-21, App)
2. Für jeden Namen aus Buchstaben, kombinierenden Zeichen, Bindestrichen, Apostrophen und Leerzeichen mit mindestens einem Buchstaben gilt: er wird angenommen; für jede Zeichenkette nur aus Leerraum gilt: er wird abgelehnt. (REQ-001 K3, K10, App und Backend)
3. Für jede E-Mail-Adresse gilt: Normalisieren ist idempotent, und zwei Adressen, die sich nur in Groß- und Kleinschreibung oder äußeren Leerzeichen unterscheiden, landen beim selben Konto. (REQ-001 K4)
4. Für jede Vorwahl aus der SEPA-Liste und jede Teilnehmernummer passender Länge wird die Nummer angenommen; für jede andere Vorwahl wird sie mit `nicht_sepa` abgelehnt. (REQ-001 K8, K9)
5. Für jede Folge von Versandanfragen an einen Empfänger gilt: zwei erlaubte liegen mindestens 60 s auseinander, in keinem 60-Minuten-Fenster sind mehr als 5 erlaubt, und jede abgelehnte Anfrage hätte eine der beiden Regeln verletzt. `wartenBis` liegt nie in der Vergangenheit. (REQ-001 K17, K18)
6. Für jede Folge von Code-Eingaben gilt: höchstens 5 falsche werden gezählt, `verbleibendeVersuche` = 5 − Fehlversuche, nach dem fünften Fehlversuch wird auch der richtige Code abgelehnt. (REQ-001 K13, K14)
7. Für jedes Code-Alter a gilt: angenommen genau dann, wenn a ≤ 10 min; für jedes Sperr-Link-Alter a: gültig genau dann, wenn a ≤ 30 min und unbenutzt. (REQ-001 K15, REQ-003 K5, K9)
8. Für jede Hintergrunddauer d gilt: die App verlangt Entsperren genau dann, wenn d > 5 min. (REQ-002 K2, K3, App)
9. Für jede Folge von PIN-Eingaben, auch mit App-Neustarts dazwischen, gilt: der Zähler ist die Zahl der Fehlversuche seit der letzten richtigen Eingabe, und gesperrt wird genau beim fünften Fehlversuch in Folge. (REQ-002 K9-11, App)
10. Für jede Folge von n Bindungen an ein Konto, auch parallel, gilt: danach ist genau ein Token gültig, alle anderen bekommen 401. (REQ-019 K3, K4, K9, REQ-003 K6, K13)
11. Für n parallele Registrierungen mit derselben E-Mail-Adresse oder Mobilnummer entsteht höchstens ein Konto. (REQ-001 K25)
12. Für jede gültige Registrierungs- und Anmeldeeingabe gilt: die Log-Ausgabe enthält weder Namen, E-Mail-Adresse, Mobilnummer, Code noch Token. (Artikel 13)
13. Für jede E-Mail-Adresse gilt: Antwortstatus und Antwortkörper von `POST /v1/anmeldungen` und `POST /v1/sperrlinks` sind gleich, egal ob ein Konto existiert. (REQ-019 K6, REQ-003 K8)

## Verfassungs-Check
- [x] Einfachheit (Art. 7): neue Abhängigkeiten nur mit ADR 0003, 0005, 0006. Kein ORM, kein State-Management-Paket, kein HTTP-Client-Paket (JDK `HttpClient`, `dart:io`), keine Bibliothek für Telefonnummern. Zwei Schnittstellen ohne zweite Implementierung, siehe Abweichungen.
- [x] Echt vor Attrappe (Art. 6): Backend-Tests laufen gegen echtes PostgreSQL (eingebettet, ohne Docker) und die echte Ktor-Anwendung. Attrappen nur für den Versandanbieter (mit Vertragstest gegen einen Stub, der die dokumentierten Anfragen und Antworten des Anbieters nachbildet), für das Backend in den Widget-Tests der App (mit Vertragsbeispielen, die das Backend selbst prüft) und für Biometrie (Plattform unter Linux nicht vorhanden, manuelle Prüfung oben).
- [x] Sicher als Standard (Art. 8): Bedrohungsbetrachtung oben; alle Eingaben im Backend geprüft; keine Secrets im Repo.
- [x] Ehrlich scheitern (Art. 9): jeder FALLS-Fall hat eine Zeile; technische Fehler werden mit Kontext ohne personenbezogene Daten geloggt; die App zeigt für jede Fehlerart eine eigene verständliche Meldung.
- [x] Kein Kundengeld, keine Schlüssel auf dem Gerät (Art. 11): auf dem Gerät liegt nur das eigene Geräte-Token, kein Anbieter-Schlüssel.
- [x] Datenschutz (Art. 13): PIN bleibt auf dem Gerät; Empfänger in Versandgrenzen nur als HMAC; Registrierungsdaten nach 24 h gelöscht; Versand- und Datenbankanbieter mit Verarbeitung in der EU (ADR 0003, 0004).
- [x] Barrierefrei (Art. 14): jede neue Seite mit Semantik-Labels; Widget-Tests mit `labeledTapTargetGuideline`, `androidTapTargetGuideline`, `textContrastGuideline` und `TextScaler.linear(2.0)` ohne Überlauf; TalkBack und VoiceOver manuell.

## Abweichungen
- Art. 7, Schnittstelle `Nachrichtenversand` mit nur einer echten Implementierung: Der Anbieter ist in Tests nicht verfügbar und kostet pro Nachricht; Art. 6 verlangt dafür eine Attrappe mit Vertragstest. Begründung wie ADR 0002, festgehalten in ADR 0004. Verworfen: Anbieter direkt aus der Ablauflogik aufrufen (nicht testbar ohne echte SMS).
- Art. 7, Schnittstellen `KontoApi` und `Biometrie` in der App: Widget-Tests können weder das Backend noch die Biometrie der Plattform erreichen. Verworfen: `HttpOverrides` in allen Widget-Tests (koppelt jeden Akzeptanztest an HTTP-Details).
- Art. 1, zwei Präzisierungen, die die Spec noch nicht nennt: Bestätigungsknopf auf der Sperrseite (E5) und Längen- und Zeichengrenze für Namen (E6). Beide brauchen vor der Umsetzung ein Kriterium in `spec.md` (Größe S, im selben PR) oder ein Nein des Nutzers.

## Offene Entscheidungen für den Nutzer
| Nr. | Frage | Vorschlag |
|---|---|---|
| E1 | Datenbank jetzt oder zuerst im Speicher? | PostgreSQL jetzt (ADR 0003). Im Speicher verlöre jeder Neustart alle Konten, und Eindeutigkeit und Nebenläufigkeit müssten zweimal gebaut werden. |
| E2 | Versandanbieter für E-Mail und SMS (Verarbeitung in der EU, AV-Vertrag) | ein Anbieter für beides, Kandidat Brevo (Frankreich); Alternative getrennt: Scaleway Transactional Email (Frankreich) und seven.io (Deutschland). Vor der Wahl Serverstandort und AV-Vertrag prüfen (ADR 0004). |
| E3 | Wo laufen Backend und Datenbank? | Hoster mit Rechenzentrum und Sitz in der EU, verwaltetes PostgreSQL 18; Entscheidung erst vor dem ersten Deployment nötig, nicht für die Umsetzung. |
| E4 | Mobilnummer ohne Bibliothek prüfen (nur Format und SEPA-Vorwahl) oder mit libphonenumber (erkennt Festnetz und falsche Längen je Land)? | ohne Bibliothek; ungültige Nummern scheitern beim SMS-Versand und werden nach K26 gemeldet. |
| E5 | Sperr-Link: Sperre erst nach Knopfdruck auf der geöffneten Seite? | ja; REQ-003 K3 ändern in "WENN eine Person einen gültigen Sperr-Link öffnet und die Sperre bestätigt, …". |
| E6 | Namen: höchstens 100 Zeichen, andere Zeichen als in K3 (z. B. Ziffern) ablehnen? | ja; neues Kriterium REQ-001 K28 "FALLS Vor- oder Nachname länger als 100 Zeichen ist oder andere Zeichen als Buchstaben, Akzente, Bindestriche, Apostrophe und Leerzeichen enthält, DANN SOLL das System das Feld markieren und den Grund nennen." |
| E7 | Restrisiko: Versandfehler bei der Anmeldung (REQ-019 K10) verrät, dass ein Konto existiert. | hinnehmen; tritt nur bei Ausfall des Anbieters auf. |
| E8 | Sicherheits-Benachrichtigungen (neue Bindung, Sperre) ohne Wiederholung bei Versandfehler? | ja für die erste Version, Fehler wird geloggt; ein Postausgang mit Wiederholung kommt, wenn der Betrieb es zeigt. |
| E9 | `FLAG_SECURE` verhindert auf Android auch Bildschirmfotos der ganzen App (später z. B. vom QR-Code, REQ-010). | hinnehmen; bei REQ-010 neu bewerten. |
| E10 | Zeitpunkt und Version der Zustimmung zu Nutzungsbedingungen und Datenschutzhinweis speichern? | ja, als Nachweis; braucht ein Kriterium in REQ-001 und die Texte selbst (liegen noch nicht vor, nötig vor dem Livegang). Bis zur Entscheidung wird nichts gespeichert. |
