# Aufgaben: Konto und Anmeldung

Reihenfolge ist verbindlich. Jede Aufgabe ist klein genug für einen Commit und nennt die REQ-IDs, die sie betrifft. Abhaken, sobald erledigt.

Testorte (CLAUDE.md): App-Unit-, Eigenschafts- und Widget-Tests in `app/test/unit/` (nur dort misst `make test` die Coverage, deshalb liegen die Widget-Tests der einzelnen Seiten hier), App-Szenarien in `app/test/acceptance/`, Backend-Unit- und Integrationstests in `backend/src/test/kotlin/eu/digiro/backend/`, Backend-Szenarien in `backend/src/test/kotlin/eu/digiro/backend/acceptance/`. Jeder Testname nennt die REQ-ID.

## 0. Vorbereitung (blockiert alles Weitere)
- [x] T0a: Nutzer hat E1 und E3 bis E10 entschieden (2026-12-11); ADR 0003, 0005, 0006 akzeptiert; REQ-003 K3 präzisiert, REQ-001 K28 und K29 ergänzt. E2: E-Mail per SMTP, SMS per HTTP-API; ADR 0004 akzeptiert.
- [ ] T0b: Machbarkeit auf echten Geräten (manuell durch den Nutzer, Android: Samsung Galaxy S25; iOS offen): biometrisch geschützter Eintrag mit `flutter_secure_storage` 11.2.0 anlegen, Fingerabdruck/Gesicht neu anlegen, Fehlercode beim Lesen notieren; Abbruch und Fehlschlag unterscheiden. Ergebnis in ADR 0005 festhalten; wird nicht ungültig → neues ADR vor T42 (REQ-002 K6-8)
- [x] T0c: Abhängigkeiten eintragen und Lockfiles aktualisieren: Backend `postgresql`, `flyway-core`, `flyway-database-postgresql`, `ktor-server-auth`, `angus-mail` 2.0.5, Test `embedded-postgres` mit `embedded-postgres-binaries-bom`; App `flutter_secure_storage`, `local_auth`, `crypto` (direkt). `make setup`, `make lint` grün (REQ-001, REQ-002, REQ-003, REQ-019)
- [x] T0d: entfällt: nur Deutschland, Entscheidung 2026-12-11 (keine SEPA-Vorwahlliste nötig; Regel `^\+491[5-7][0-9]{8,9}$`, Grund `nicht_unterstuetzt`, siehe design.md, Eingaberegeln)
- [x] T0e: Signaturen aus `design.md` (Schnittstellen und Verträge) als Stummel mit `TODO()` bzw. `UnimplementedError` anlegen, damit Tests kompilieren und aus dem richtigen Grund fehlschlagen (alle)

## 1. Tests (rot)

### Vertrag
- [x] T1: `vertraege/konto.json` mit einem Beispiel je Zeile der API-Tabelle (Anfrage, Status, Antwort) inkl. aller Fehlercodes, `GET /v1/rechtstexte` und `zustimmung_veraltet` (REQ-001, REQ-002, REQ-003, REQ-019)
- [x] T2: Backend-Vertragstest: jede Route liefert für das Beispiel Status und Struktur aus `vertraege/konto.json` (gegen echte Ktor-Anwendung und eingebettetes PostgreSQL) (REQ-001, REQ-003, REQ-019)
- [x] T3: App-Vertragstest: `HttpKontoApi` gegen lokalen `HttpServer` mit den Beispielen; sendet die Beispiel-Anfragen, liest jede Antwort in den richtigen `Ergebnis`-Fall; `SocketException` und Zeitüberschreitung → `KeineVerbindung`; 401 → `NichtGebunden` (REQ-001 K26, K30, REQ-002 K12, REQ-003 K12, REQ-019 K10)
- [x] T4: Vertragstest `Nachrichtenversand`: `SmtpVersand` gegen minimalen SMTP-Testserver (mit `tlsPflicht = false`: Anfrage, Erfolg, Ablehnung, Zeitüberschreitung → `VersandFehler`; mit `tlsPflicht = true` gegen denselben Server ohne STARTTLS → `VersandFehler`, keine Nachricht im Klartext angekommen) und `SmsApiVersand` gegen Ktor-Stub-Server (Anfrage, Erfolg, Ablehnung, Zeitüberschreitung → `VersandFehler`); `Versand` verteilt `SmsCode` an SMS, alles andere an SMTP; dieselbe Reihe gegen die aufzeichnende Attrappe (REQ-001 K1, K26, REQ-003 K15, K16) Hinweis: Das Anbieterformat der SMS-API steht erst nach der Anbieterwahl fest; der Stub prüft nur, dass Nummer, Text und Schlüssel übermittelt werden.
- [x] T5: Migrationstest: Flyway läuft auf leerem PostgreSQL; Unique-Constraints auf `konto.email`, `konto.mobilnummer`, `konto.geraet_token_hash`; Check auf `code.fehlversuche`; `sperrlink.geraet_token_hash` vorhanden (REQ-001 K4, REQ-019 K3, REQ-003 K17)

### Integration und Akzeptanz (Backend, API gegen echte Anwendung)
- [x] T6: Registrierung: gültige Angaben → je ein Code an E-Mail und SMS (Attrappe); beide Codes → Abschluss → Konto mit Token; ungültige E-Mail, Nummer, keine deutsche Mobilfunknummer (`nicht_unterstuetzt`), leere Namen, fehlende Bestätigungen, Namen mit 101 Codepoints oder Ziffern → 422 mit Feld und Grund, nichts versendet; Konto speichert Zeitpunkt und beim Abschluss gesendete Versionen; Versionswechsel: Start mit alter Version → 409 `zustimmung_veraltet`, nichts versendet; Fassung ändert sich zwischen Start und Abschluss → Abschluss mit alter Version 409, kein Konto, mit neuer Version 201 und neue Version gespeichert (REQ-001 K1, K3, K5, K7-12, K28-30)
- [x] T7: Codes: falsch → verbleibende Versuche; fünfmal falsch → `zu_viele_versuche`, auch richtiger Code abgelehnt; 10 min 0 s angenommen, 10 min 1 s abgelehnt (feste `Clock`); neuer Code macht alten ungültig (REQ-001 K13-16, REQ-019 K7)
- [x] T8: Versandgrenzen: zweiter Code nach 59 s → 429 `frist`, nach 60 s erlaubt; sechste Nachricht in 60 min → 429 `limit` mit `wartenBis`; Anmelde-Hinweis zählt mit; Sperr-Link-Anforderungen gleich, Reservierung bleibt auch nach Versandfehler; Benachrichtigungen zählen nicht; Registrierung, bei der nur die Mobilnummer (bzw. nur die E-Mail) an der Grenze ist → 429 mit dem späteren `wartenBis`, an keinen gesendet, nichts reserviert (REQ-001 K17, K18, K31, REQ-003 K11, K15, REQ-019 K8)
- [x] T9: E-Mail schon vergeben → gleiche Antwort wie neu, Anmelde-Hinweis statt Code; Mobilnummer vergeben → erst nach richtigem SMS-Code 409, kein Konto (REQ-001 K23, K24)
- [x] T10: Nebenläufigkeit: 20 parallele Abschlüsse mit derselben E-Mail bzw. Nummer → genau ein Konto; parallele falsche Code-Eingaben → Zähler nie über 5; parallele Versandanfragen → höchstens eine erlaubt (REQ-001 K14, K17, K25)
- [x] T11: Versandfehler und Versand länger als das Budget → 503 mit Kanal nach der Mindestantwortzeit, Reservierung zurückgenommen, Vorgang bleibt, erneuter Versuch sendet nur fehlenden Kanal; Vorgang nach 24 h → 404 und Aufräumjob löscht ihn (REQ-001 K26, K27, REQ-019 K10) **Teilweise erledigt**; offen: "Aufräumjob löscht ihn" (kein Auslöser im Design, z. B. `Aufraeumen.einmal(...)`; bis zur Festlegung in T37 nicht testbar).
- [x] T12: Anmeldung: bekannte E-Mail → Codes an E-Mail und Nummer des Kontos; unbekannte → gleiche Antwort, nichts versendet, Code-Eingaben und neue Codes verhalten sich gleich; Abschluss → neues Token, altes Token 401, eine E-Mail mit Sperr-Link und Hinweis auf Sperre des alten Geräts; Versand dieser E-Mail scheitert → Bindung bleibt, Fehler geloggt, kein zweiter Versuch; zwei parallele Abschlüsse → genau ein Token gültig (REQ-019 K1-6, K9, REQ-003 K4, K7, K16)
- [x] T13: Gerät: `GET /v1/konto` mit Token → Kontodaten, ohne/fremdes Token → 401; `DELETE /v1/geraet` → danach 401; `POST /v1/geraet/sperre` → danach 401 und Sperr-Benachrichtigung; deren Versand scheitert → Sperre bleibt, kein zweiter Versuch (REQ-003 K1, K6, K7, K12, K13, K16, REQ-002 K10)
- [x] T14: Sperr-Link: Anforderung für bekannte E-Mail → Link versendet; unbekannte → gleiche Antwort, nichts versendet; Versand scheitert → gleiche Antwort (K15); GET zeigt Knopf und sperrt nicht; POST sperrt, Bestätigungsseite, Benachrichtigung; zweiter POST → "bereits verwendet"; nach 30 min 1 s → "abgelaufen" mit Verweis auf die App, ohne Formular; zwei parallele POST → genau eine Sperre; Link aus Bindungs-Benachrichtigung für Gerät A, danach Gerät B gebunden → POST sperrt B nicht, Seite "kein zu sperrendes Gerät mehr gebunden", Link benutzt; Link angefordert ohne gebundenes Gerät → gleich; Sicherheits-Kopfzeilen gesetzt (REQ-003 K2, K3, K5, K7-10, K15, K17)
- [x] T15: Sperre während laufender Aktion: Anfrage nach der Sperre mit altem Token → 401, auch wenn eine Anfrage desselben Tokens gerade läuft (REQ-003 K13)

### Integration und Akzeptanz (App)
Je Aufgabe zwei Teile: (a) Szenario von Seite zu Seite in `app/test/acceptance/` mit `KontoApi`- und `Biometrie`-Attrappe und `FlutterSecureStorage.setMockInitialValues`; (b) Widget-Tests der einzelnen Seiten in `app/test/unit/konto/seiten/` (dort misst `make test` die Coverage).
- [x] T16a: Szenario Registrierung: Rechtstexte laden, Formular ausfüllen, Codes bestätigen, PIN zweimal, Startseite; keine Verbindung → Meldung, Eingaben bleiben, erneut versuchen; Mobilnummer/Konto vergeben → Verweis auf Anmeldung; `zustimmung_veraltet` beim Abschluss → aktuelle Fassung, erneute Zustimmung, Konto angelegt (REQ-001 K1, K5-7, K24-26, K30) **Offen**: Seiten und `DigiroApp`-Verdrahtung fehlen als Stummel; Sitzung-Szenarien liegen in `app/test/acceptance/konto_sitzung_szenario_test.dart`.
- [x] T16b: Seiten Registrierung, Codes, PIN festlegen, Zustimmung erneuern: Hinweis "wie bei deinem Girokonto", Feldfehler mit Grund ohne API-Aufruf (inkl. 101 Codepoints, Ziffern), Pflicht-Häkchen, verbleibende Versuche, neuer Code mit Restsekunden bzw. Uhrzeit (auch bei K31), PIN-Regeln mit Nennung der Regel, Abweichung → neu festlegen (REQ-001 K2, K3, K8-22, K28, K30, K31) **Offen**: Seiten fehlen als Stummel (Lint verbietet Tests gegen nicht vorhandene Klassen).
- [x] T17a: Szenario Entsperren: Start mit Token → Entsperrseite ohne Kontodaten im Widget-Baum → PIN → Startseite; fünf falsche PINs → Selbstsperre, Anmeldeseite; Hintergrund 5 min 0 s → weiter, 5 min 1 s → Entsperren (REQ-002 K1-4, K10) **Teilweise**: Szenarien auf Ebene `Sitzung` (Start, PIN, Selbstsperre, 5-Minuten-Regel) liegen vor; offen: Entsperrseite ohne Kontodaten im Widget-Baum.
- [x] T17b: Seiten Entsperren und Einstellungen: Biometrie an → zuerst Biometrie; Abbruch/Fehlschlag → PIN; `merkmaleGeaendert` → Biometrie aus, PIN mit Hinweis; falsche PIN → verbleibende Versuche; Biometrie einschalten verlangt PIN (REQ-002 K5-9) **Offen**: Seiten und Biometrie-Ablauf in `Sitzung` fehlen als Signatur.
- [x] T18a: Szenario ohne Netz: Entsperren klappt, zuletzt geladene Kontodaten mit Hinweis; Selbstsperre ohne Netz → Token und Merker bleiben, beim nächsten Start nachgeholt, erst nach 204/401 gelöscht (REQ-002 K10, K12) **Teilweise**: Entsperren ohne Netz und Selbstsperre ohne Netz auf Ebene `Sitzung` liegen vor; offen: Hinweis "Keine Verbindung" auf der Seite.
- [x] T18b: Seiten Start und Einstellungen ohne Netz: Hinweis "Keine Verbindung"; Abmelden ohne Netz → Meldung, nicht erledigt, Daten bleiben (REQ-002 K12, K13, REQ-003 K14)
- [x] T19a: Szenario Sperren und Anmelden: Abmelden → Daten gelöscht, Willkommensseite; 401 bei beliebiger Aktion → Daten gelöscht, Anmeldeseite mit Hinweis; Anmeldung auf neuem Gerät bis zur Startseite (REQ-003 K1, K12, REQ-019 K1, K2) **Teilweise**: 401 → Daten gelöscht liegt vor; offen: Abmelden (`Sitzung.abmelden` fehlt), Seiten, Anmeldung auf neuem Gerät.
- [x] T19b: Seiten Anmelden und Gerät verloren: E-Mail eingeben → gleiche Bestätigung unabhängig vom Ergebnis; keine Verbindung → Meldung, nicht als erledigt angezeigt, erneut versuchen (REQ-003 K2, K8, K14, REQ-019 K10)
- [x] T20: Barrierefreiheit aller neuen Seiten (in `app/test/unit/`): `labeledTapTargetGuideline`, `androidTapTargetGuideline`, `textContrastGuideline`; mit `TextScaler.linear(2.0)` keine Überlauf-Ausnahme (Artikel 14; REQ-001, REQ-002, REQ-003, REQ-019)

### Eigenschaften (`design.md`, Test-Eigenschaften)
- [x] T21: App (`kiri_check`): Eigenschaften 1 (inkl. vollständiger Zählung 999 980), 2, 3 (Länge mit `runes.length`), 9, 10 (REQ-001 K3, K10, K19-21, K28, REQ-002 K2, K3, K9-11)
- [x] T22: Backend (`kotest-property`): Eigenschaften 2, 3 (Länge mit `codePointCount`), 4, 5, 6, 7, 8 (REQ-001 K3, K4, K8-10, K13-15, K17, K18, K28, K31, REQ-003 K5, K9) Hinweis: Eigenschaft 6 für zwei Empfänger (K31) nur über die API (T8), `pruefeVersand` prüft einen Empfänger; Eigenschaften 7 und 8 laufen über die API gegen PostgreSQL.
- [x] T23: Backend gegen eingebettetes PostgreSQL: Eigenschaften 11 bis 16, Antwortzeiten mit verkleinerten Werten (z. B. Budget 100 ms, Mindestantwortzeit 150 ms) (REQ-001 K23, K25, REQ-003 K3, K6, K8, K13, K15, K17, REQ-019 K3, K4, K6, K9, Artikel 13)

### Unit (Fehlerfälle und Grenzwerte)
- [x] T24: App: PBKDF2-HMAC-SHA256 gegen veröffentlichte Testvektoren; PIN-Prüfwert mit falschem Format → Daten löschen; geschützter Speicher wirft → Willkommensseite mit Hinweis; Namen mit 100/101 Codepoints, zerlegtem Akzent und Zeichen außerhalb der BMP (REQ-001 K28, REQ-002 K9, REQ-003 K12) Hinweis: der Teil "mit Hinweis" (Willkommensseite zeigt "Bitte neu anmelden") ist offen, bis `Sitzung` einen Hinweis bereitstellt.
- [x] T25: Backend: Konfiguration ohne Pflichtvariable → Fehlermeldung nennt Variable, nicht Wert; SMS-URL ohne `https://` → Start bricht ab; keine Umgebungsvariable schaltet die TLS-Pflicht ab; ungültiges JSON → 400 ohne Echo; Datenbank weg → 503; Sperrlink-Token mit ungültigem Format → Seite "ungültig" ohne Echo; Namen mit 100/101 Codepoints, zerlegtem Akzent und Zeichen außerhalb der BMP (REQ-001 K8, K10, K28, REQ-003 K3) **Teilweise erledigt** (Konfiguration ohne Variable, Nur-Quelltext-Wächter TLS, ungültiges JSON, Datenbank weg, Sperrlink-Format, Namensgrenzen); offen: "SMS-URL ohne `https://`" und "jede Pflichtvariable einzeln", weil design.md nicht alle Variablennamen nennt und `Konfiguration.ausUmgebung()` keinen `env`-Parameter hat.

## 2. Umsetzung (grün)
Backend:
- [x] T26: `Abhaengigkeiten` (inkl. Versandbudget, Mindestantwortzeit, Rechtstexte), `Konfiguration.ausUmgebung()`, `Main.kt`, `HealthAcceptanceTest` auf eingebettetes PostgreSQL umstellen (alle)
- [x] T27: Migration `V1__konto.sql`, Flyway beim Start (REQ-001 K4, REQ-019 K3, REQ-003 K17)
- [x] T28: `Eingaben` (Namen mit Länge in Codepoints und erlaubten Zeichen, E-Mail, Mobilnummer: deutsche Mobilfunknummer, Grund `nicht_unterstuetzt`) (REQ-001 K3, K8-10, K28)
- [x] T29: `pruefeVersand` und Reservierung für einen oder zwei Empfänger unter Advisory-Lock (REQ-001 K17, K18, K31)
- [x] T30: Codes: erzeugen, HMAC, ersetzen, prüfen mit atomarem Zähler und Alter (REQ-001 K13-16)
- [x] T31: `Nachrichtenversand`, `Versand`, `Texte`, aufzeichnende Attrappe (Testcode), `SmtpVersand` mit STARTTLS-Pflicht und Zeitgrenzen, `SmsApiVersand` (REQ-001 K1, K23, K26, REQ-003 K2, K7, REQ-019 K5)
- [x] T32: Versandbudget, Mindestantwortzeit, Hintergrundversand mit Fehler-Log (REQ-001 K23, K26, REQ-003 K15, K16, REQ-019 K6, K10)
- [x] T33: Routen Rechtstexte, Registrierung, Codes, Bestätigung, Abschluss inkl. K23, K24, K25, K29, K30 (REQ-001 K1, K5, K7, K23-26, K29, K30)
- [x] T34: Routen Anmeldung inkl. Platzhaltercodes, Binden unter `FOR UPDATE`, Sperrlink für das neue Gerät, Benachrichtigung (REQ-019 K1-10, REQ-003 K4, K7, K16)
- [x] T35: `Authentication` (bearer) mit Nachschlagen pro Anfrage; `GET /v1/konto`, `DELETE /v1/geraet`, `POST /v1/geraet/sperre` (REQ-003 K1, K6, K7, K12, K13, REQ-002 K10)
- [x] T36: Sperr-Links: Anforderung mit Geräte-Hash, Sperrseite GET/POST ohne Formular, mit Kopfzeilen, Abgleich des Geräts (REQ-003 K2, K3, K5, K8-11, K15, K17)
- [x] T37: Aufräumjob (REQ-001 K27) `Aufraeumen.einmal(datenquelle, clock)`; ihr Test fehlt noch (test-engineer)

App:
- [x] T38: `eingaben.dart`, `pin_hash.dart` (REQ-001 K3, K8-10, K19-21, K28) **Hinweis**: `eingaben_test.dart` "andere formal gültige Nummern sind nicht unterstützt" widerspricht sich selbst (siehe Notizen App-Umsetzung).
- [x] T39: `KontoApi`, `HttpKontoApi`, `Ergebnis` (REQ-001 K26, K30, REQ-019 K10)
- [x] T40: `Geraetespeicher` (REQ-002 K10-12, REQ-003 K1)
- [x] T41: `Sitzung`: Zustände, PIN-Prüfung, Zähler, Selbstsperre mit Bestätigung, 5-Minuten-Regel, 401-Behandlung (REQ-002 K1-3, K9-13, REQ-003 K12)
- [x] T42: `Biometrie` und `PlattformBiometrie` nach Ergebnis von T0b (REQ-002 K5-8) **Gerätenachweis T0b offen** (Fehlerzuordnung nach Quelltext von `flutter_secure_storage` 11.2.0, auf echtem Gerät unbestätigt; nativ T47 noch offen).
- [x] T43: Seiten Willkommen, Registrierung, Codes, PIN festlegen, Zustimmung erneuern (REQ-001)
- [x] T44: Seiten Entsperren, Start, Einstellungen (REQ-002, REQ-003 K1)
- [x] T45: Seiten Anmelden, Gerät verloren (REQ-019, REQ-003 K2, K8, K14)
- [x] T46: `app.dart` verdrahten; `DIGIRO_API_URL` per `--dart-define` (alle)
- [x] T47: Nativ: `MainActivity` als `FlutterFragmentActivity` mit `FLAG_SECURE`; iOS `SceneDelegate` mit deckender Ansicht, `NSFaceIDUsageDescription` (REQ-002 K4, K6) **Nur unter Linux nicht prüfbar**: Kotlin und Swift sind nicht kompiliert (Android-SDK fehlt, iOS nur auf macOS); `SceneDelegate`-Überschreibungen von `sceneWillResignActive`/`sceneDidBecomeActive` gegen `FlutterSceneDelegate` in der CI und in T48 prüfen. `INTERNET` fehlte im Release-Manifest und ist ergänzt.

## 3. Abschluss
- [ ] T48: Manuelle Prüfung nach `design.md` (Tabelle "Nicht automatisierbar"): Android-Gerät oder Emulator und iOS-Gerät; Ergebnis im PR (REQ-002 K4, K6-8, REQ-003 K3, Artikel 14)
- [x] Status von REQ-001, REQ-002, REQ-003, REQ-019 in `spec.md` auf `active`, Änderungshistorie ergänzt
- [ ] `make check` grün

## Offene Punkte der Testaufgaben (Stand: Tests geschrieben, alle rot)
Für den Implementer und für die Nachlieferung der Seiten-Tests:
- **Platzhalter löschen**: `backend/src/test/kotlin/eu/digiro/backend/SignaturLuecken.kt` definiert `Application.module(abh: Abhaengigkeiten)` nur testseitig. Mit T26 den Produktivcode anlegen und die Datei löschen (sonst "conflicting overloads"); `HealthTest` und `HealthAcceptanceTest` dann auf `module(abh)` umstellen.
- **Stummel anpassen (Mobilnummer nur Deutschland)**: `EingabeGrund.NICHT_SEPA("nicht_sepa")` in `backend/.../konto/Eingaben.kt` muss `NICHT_UNTERSTUETZT("nicht_unterstuetzt")` heißen; Kommentare in `eingaben.dart` und `Eingaben.kt` nennen noch SEPA. Tests vergleichen den Code-String (`nicht_unterstuetzt`).
- **`Konfiguration.ausUmgebung(env: Map<String, String> = System.getenv())`**: die Tests rufen die Variante mit `env` per Reflexion auf; ohne diesen Parameter scheitern sie an der Signatur. design.md sollte alle Umgebungsvariablen nennen (DB, öffentliche URL, Versandbudget, Mindestantwortzeit fehlen).
- **`oeffentlicheUrl`**: Tests übergeben `digiro.example` (ohne Schema) und erwarten Links `https://digiro.example/sperren?t=<43 Zeichen Base64url>`. design.md sagt "`https://<öffentliche URL>/sperren`"; bitte festlegen, ob der Wert das Schema enthält.
- **Aufräumjob** braucht einen Auslöser für Tests (T37), z. B. eine Funktion, die einen Durchlauf ausführt.
- **`GET /v1/rechtstexte` 503**: design.md nennt keinen Auslöser; das Beispiel `rechtstexte_nicht_verfuegbar` prüft nur die App.
- **Fünfter Fehlversuch**: ob die Antwort `code_falsch` mit `verbleibendeVersuche: 0` oder gleich `code_ungueltig` ist, legt design.md nicht fest; die Tests akzeptieren beides, verlangen aber `zu_viele_versuche` ab dem sechsten Versuch und für den richtigen Code danach.
- **App, fehlende Signaturen** (Voraussetzung für T16 bis T20): `Sitzung`-Methoden für Registrierung/Anmeldung abschließen, `abmelden()`, Biometrie ein-/ausschalten und Entsperren mit Biometrie, Hinweis ("Bitte neu anmelden", "Keine Verbindung"); Seiten-Klassen (Willkommen, Registrierung, Codes, PIN festlegen, Zustimmung erneuern, Entsperren, Start, Einstellungen, Anmelden, Gerät verloren) und `DigiroApp(...)` mit eingespeister `Sitzung`/`KontoApi`; Stummel mit `UnimplementedError`, damit Seiten-Tests kompilieren. `ApiFehler.details['aktuell']` und `['wartenBis']` werden als Map bzw. ISO-String oder `DateTime` gelesen (Test parst mit `DateTime.parse`).
- Nur-Wächter-Tests, die schon vor der Umsetzung grün sind: `KonfigurationTest` (TLS-Quelltext-Wächter), Vertragsreihe der Attrappe in `VersandVertragTest`.

## Stand nach der Backend-Umsetzung (T26 bis T37)
Backend: `test` 103 Tests, 98 grün; `acceptanceTest` 96 Tests, 95 grün; Coverage 91,6 % Zeilen. Die 6 roten Tests sind nach Ansicht des Implementers Fehler in den Tests (nicht geändert, für den test-engineer):
- `EingabenTest` "Grenzwerte der Länge" und "Beispiele nicht unterstützter Nummern": zählen "15x + 8/9 Ziffern" (Nummern mit 15 und 16 Ziffern), design.md legt aber `^\+491[5-7][0-9]{8,9}$` fest (10 bis 11 Ziffern nach +49, wie die Nummern der Bundesnetzagentur). `+491511234567` soll abgelehnt werden, `+491512000000` (VersandgrenzenAcceptanceTest K18) angenommen; beides ist nicht zugleich möglich. `+4915112345678901` hat 16 Ziffern und ist als E.164 `ungueltig`.
- `KontoEigenschaftenTest` Eigenschaft 14 und 15: der Generator `"+49151" + 9 Ziffern` erzeugt Nummern, die nach design.md `nicht_unterstuetzt` sind (Registrierung ergibt 422). Mit `"+49151" + 8 Ziffern` laufen beide grün (geprüft mit vorübergehend gelockerter Regel).
- `KontoVertragTest` Beispiel `sperrlink_ok`: fordert den Sperr-Link unmittelbar nach `legeKontoAn()` an; design.md zählt Codes, Anmelde-Hinweise und Sperr-Links je E-Mail-Adresse gemeinsam, daher 429 `frist`. Es fehlt `env.uhr.vor(61.seconds)`.
- `SperrlinkAcceptanceTest` "REQ-003 K8: unbekannte Adresse": liest `vorher` direkt nach der Anforderung für die bekannte Adresse; deren Link wird im Hintergrund versendet und ist je nach Zeitpunkt schon in `vorher` enthalten (Wettlauf). Erst `warteAuf<SperrLink>()`, dann `vorher` lesen.
- Fehlende Tests (nicht vom Implementer geschrieben): `Aufraeumen.einmal(datenquelle, clock)` (T11, T37), erfolgreiche `Konfiguration.ausUmgebung(env)` mit allen Pflichtvariablen (Namen siehe `Konfiguration.kt`; `DIGIRO_SMTP_PORT` optional, Standard 587), "SMS-URL ohne https" und jede Pflichtvariable einzeln (T25).
- design.md: `Aufraeumen.einmal` braucht die Datenquelle (`einmal(datenquelle, clock)`); SMTP- und Mail-Variablen heißen wie in ADR 0004 (`DIGIRO_MAIL_ABSENDER`, nicht `DIGIRO_SMTP_ABSENDER`), Datenbankvariablen wie im Abschnitt "Konfiguration" (`DIGIRO_DATENBANK_*`, ADR 0003 nennt noch `DIGIRO_DB_*`).

### Nachtrag test-engineer (nach der Backend-Umsetzung)
- Die 6 roten Backend-Tests waren Abweichungen der Tests vom Design und sind angeglichen (Prüfschärfe erhalten): Mobilnummer-Grenzwerte nach `^\+491[5-7][0-9]{8,9}$` (8 und 9 Ziffern ok, 7 und 10 `nicht_unterstuetzt`, 16 Ziffern `ungueltig`; gleiche Korrektur in `eingaben_test.dart` der App), Generator der Eigenschaften 14 und 15 mit 8 Ziffern, Frist in `sperrlink_ok`, Wettlauf in "K8 unbekannte Adresse".
- Neu: `AufraeumenTest` (T11, T37), `KonfigurationTest` mit Erfolgsfall, jeder Pflichtvariable einzeln fehlend oder leer, SMS-URL ohne `https://`, `DIGIRO_OEFFENTLICHE_URL` (nur Hostname), HMAC-Schlüssel, SMTP-Port (T25). T11 und T25 damit vollständig.
- Backend: `test` und `acceptanceTest` grün.

## Nachtrag implementer (App-Umsetzung T38 bis T42, Stummel T43 bis T46)
- Umgesetzt: `eingaben.dart`, `pin_hash.dart` (100 000 Iterationen als Startwert, Messung auf dem Gerät offen), `HttpKontoApi`, `Geraetespeicher`, `Sitzung` (Zähler wird vor der Prüfung geschrieben; ein Zähler von 5 beim Start löst die Selbstsperre nach; `ApiFehler` beim Laden der Kontodaten entsperrt wie "keine Verbindung"), `PlattformBiometrie` (neuer Test `plattform_biometrie_test.dart` für Ablauf und Fehlerzuordnung; die Zuordnung der Plattformfehler folgt dem Quelltext von `flutter_secure_storage` 11.2.0 und ist erst mit T0b bestätigt).
- **Roter Test (Fehler im Test, nicht geändert)**: `eingaben_test.dart` "REQ-001 K9: andere formal gültige Nummern sind nicht unterstützt" nennt `+491511234567` (nach design.md gültig, `^\+491[5-7][0-9]{8,9}$`; derselbe Wert steht im Test davor unter "angenommen") und `+4915112345678901` (16 Ziffern, nach K8 `ungueltig`, so auch im Test "formal ungültige Nummern") in der Liste `nicht_unterstuetzt`. Beide Werte müssen aus dieser Liste (test-engineer).
- Stummel für die Seiten-Tests (alle `UnimplementedError`): Seiten in `app/lib/src/konto/seiten/` (`WillkommenSeite`, `RegistrierungSeite`, `CodesSeite`, `PinFestlegenSeite`, `ZustimmungErneuernSeite`, `EntsperrenSeite`, `StartSeite`, `EinstellungenSeite`, `AnmeldenSeite`, `GeraetVerlorenSeite`); `DigiroApp({sitzung, api})` wirft bei eingespeister Sitzung oder API; `Sitzung.binden(Bindung, pin)`, `abmelden()` (`AbmeldeErgebnis`), `biometrieAngeboten()`, `mitBiometrieEntsperren()`, `biometrieEinschalten(pin)`, `biometrieAusschalten()`. Umgesetzt sind `hinweis` (`SitzungsHinweis`), `kontodaten`, `verbleibendeVersuche`, `selbstsperreWiederholen()`.
- Offen für T47: Android `USE_BIOMETRIC` im Manifest, `FlutterFragmentActivity`.

## Nachtrag test-engineer (Seiten-Tests T16 bis T20)
- `eingaben_test.dart` angeglichen (`+491511234567` gültig, `+4915112345678901` `ungueltig`, Liste `nicht_unterstuetzt` mit `+49151123456` und `+49151123456789`). Auch T24-Rest ("Bitte neu anmelden", auch bei defektem Speicher) steht in `anmelden_seiten_test.dart`.
- Dateien: `app/test/unit/konto/seiten/` (Registrierung, Zustimmung erneuern, Codes, PIN festlegen, Entsperren, Start/Einstellungen, Anmelden/Willkommen/Gerät verloren, Barrierefreiheit) und `app/test/acceptance/konto_{registrierung,entsperren,anmelden}_szenario_test.dart`. Alle neuen Tests sind rot, weil Seiten, `DigiroApp(sitzung, api)` und `Sitzung.binden/abmelden/biometrie*` `UnimplementedError` werfen (einige Folgefehler: Key nicht gefunden).
- **UI-Konventionen der Seiten-Tests (Vertrag Test/Umsetzung)**:
  - Felder und Knöpfe tragen `Key('<name>')`; Meldungen `Key('meldung')`, Feldfehler `Key('fehler-<feld>')` (auch für `ApiFehler.felder`).
  - Registrierung: `vorname`, `nachname`, `email`, `mobilnummer` (feste Vorwahl +49; Eingabe mit oder ohne führende 0; API bekommt `+49...`), `volljaehrig`, `zustimmungNutzungsbedingungen`, `zustimmungDatenschutz`, `weiter`, `erneut`; Text "wie bei deinem Girokonto".
  - Codes: `code-email`, `code-sms`, `pruefen-email`, `pruefen-sms`, `neuer-code-email`, `neuer-code-sms` (Text "Neuen Code anfordern"), `erneut`, `zur-anmeldung`, `neu-starten`.
  - PIN festlegen: zwei Schritte auf einer Seite (`pin`, `weiter`, dann `pin-wiederholung`, `weiter`), verdeckt (`obscureText`); Fehlertexte sind `Eingaben.pinLaenge`, `pinGleich`, `pinFolge`.
  - Zustimmung erneuern: `zustimmungNutzungsbedingungen`, `zustimmungDatenschutz`, `weiter`, `fehler-<key>`.
  - Entsperren: `pin`, `entsperren`; Biometrie zuerst, wenn `biometrieAngeboten()`.
  - Einstellungen: `biometrie` (Schalter, PIN-Dialog mit `pin` und `bestaetigen`), `abmelden`; Start führt über `einstellungen` dorthin.
  - Anmelden: `email`, `weiter`, `erneut`, `geraet-verloren`. Gerät verloren: `email`, `senden`, `bestaetigung`, `erneut`. Willkommen: `registrieren`, `anmelden`.
  - Wartezeit: bei Frist Sekunden (z. B. "42"), beim Limit lokale Uhrzeit ("11:07") aus `details['wartenBis']`; `zustimmung_veraltet`: `details['aktuell']` als Map im JSON-Format der Rechtstexte.
  - Hinweise als Text: "Keine Verbindung", "Bitte neu anmelden", "Gerät verloren?".
- Nicht geprüft in Seiten-Tests: `selbstsperreWiederholen()` vor der Anmeldung (nur über `Sitzung`-Tests); Biometrie und Bankweiterleitung laufen manuell.

## Nachtrag implementer (Seiten T43 bis T47)
- Umgesetzt: alle Seiten in `app/lib/src/konto/seiten/` (gemeinsame Bausteine in `gemeinsam.dart`), `DigiroApp` mit Seitenwahl nach `Sitzung.zustand` (bei Zustandswechsel werden alle aufgelegten Seiten entfernt), `Sitzung.binden/abmelden/biometrieAngeboten/mitBiometrieEntsperren/biometrieEinschalten/biometrieAusschalten`, `main.dart` (`DIGIRO_API_URL` per `--dart-define`, nur `https://`, sonst Abbruch beim Start).
- Eingabefelder bekommen eine eigene `Semantics`-Beschriftung (`beschriftet`), weil der Semantik-Knoten des `TextField` das `labelText` sonst nicht trägt.
- Offen: PBKDF2 mit 100 000 Iterationen läuft synchron auf dem UI-Thread (Messung auf dem Gerät, ggf. Isolate); Rechtstext-URLs sind nur Text (kein `url_launcher`, keine neue Abhängigkeit ohne ADR).
- `make check`: grün bis `make build`; der Android-Build scheitert mit "No Android SDK found" (Umgebung, nicht umgangen).

## Nachtrag test-engineer (Review-Befunde)
- Neue rote Tests: REQ-002 K10/K15 (`sitzung_test.dart`, `start_einstellungen_seite_test.dart`: `biometrieEinschalten` zählt Fehlversuche persistent, fünf falsche lösen die Selbstsperre aus), REQ-002 K14 (ApiFehler beim Laden: eigener Hinweis; Name des Enum-Werts im Test: `SitzungsHinweis.dienstNichtErreichbar`, Text "Dienst gerade nicht erreichbar"), REQ-003 Sperrseiten wörtlich (`SperrlinkAcceptanceTest`), REQ-001 K18 Reservierung bleibt nach spätem Versand (`VersandfehlerAcceptanceTest`), `DIGIRO_NUTZUNGSBEDINGUNGEN_URL`/`DIGIRO_DATENSCHUTZ_URL` ohne https (`KonfigurationTest`), Körper über 16 KB (genau 16384 Byte noch gelesen, 16385 ergibt 413; `FehlerbehandlungTest`). Umbenannt: "REQ-019 K2-K5, REQ-003 K4: …".
