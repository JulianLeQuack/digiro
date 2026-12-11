# Aufgaben: Konto und Anmeldung

Reihenfolge ist verbindlich. Jede Aufgabe ist klein genug für einen Commit und nennt die REQ-IDs, die sie betrifft. Abhaken, sobald erledigt.

Testorte (CLAUDE.md): App-Unit-, Eigenschafts- und Widget-Tests in `app/test/unit/` (nur dort misst `make test` die Coverage, deshalb liegen die Widget-Tests der einzelnen Seiten hier), App-Szenarien in `app/test/acceptance/`, Backend-Unit- und Integrationstests in `backend/src/test/kotlin/eu/digiro/backend/`, Backend-Szenarien in `backend/src/test/kotlin/eu/digiro/backend/acceptance/`. Jeder Testname nennt die REQ-ID.

## 0. Vorbereitung (blockiert alles Weitere)
- [x] T0a: Nutzer hat E1 und E3 bis E10 entschieden (2026-12-11); ADR 0003, 0005, 0006 akzeptiert; REQ-003 K3 präzisiert, REQ-001 K28 und K29 ergänzt. E2: E-Mail per SMTP, SMS per HTTP-API; ADR 0004 akzeptiert.
- [ ] T0b: Machbarkeit auf echten Geräten (manuell durch den Nutzer, Android: Samsung Galaxy S25; iOS offen): biometrisch geschützter Eintrag mit `flutter_secure_storage` 11.2.0 anlegen, Fingerabdruck/Gesicht neu anlegen, Fehlercode beim Lesen notieren; Abbruch und Fehlschlag unterscheiden. Ergebnis in ADR 0005 festhalten; wird nicht ungültig → neues ADR vor T42 (REQ-002 K6-8)
- [x] T0c: Abhängigkeiten eintragen und Lockfiles aktualisieren: Backend `postgresql`, `flyway-core`, `flyway-database-postgresql`, `ktor-server-auth`, `angus-mail` 2.0.5, Test `embedded-postgres` mit `embedded-postgres-binaries-bom`; App `flutter_secure_storage`, `local_auth`, `crypto` (direkt). `make setup`, `make lint` grün (REQ-001, REQ-002, REQ-003, REQ-019)
- [ ] T0d: Liste der SEPA-Länder und ihrer Vorwahlen aus der aktuellen EPC-Liste (EPC409-09) ableiten, Quelle und Stand notieren; als Testdaten für T22 und Konstante für T28 (REQ-001 K9). Offen: europeanpaymentscouncil.eu war am 2026-12-11 aus der Entwicklungsumgebung nicht erreichbar (Proxy: HTTP 403, Host nicht freigegeben); Liste nicht geraten, Abruf nachholen
- [x] T0e: Signaturen aus `design.md` (Schnittstellen und Verträge) als Stummel mit `TODO()` bzw. `UnimplementedError` anlegen, damit Tests kompilieren und aus dem richtigen Grund fehlschlagen (alle)

## 1. Tests (rot)

### Vertrag
- [ ] T1: `vertraege/konto.json` mit einem Beispiel je Zeile der API-Tabelle (Anfrage, Status, Antwort) inkl. aller Fehlercodes, `GET /v1/rechtstexte` und `zustimmung_veraltet` (REQ-001, REQ-002, REQ-003, REQ-019)
- [ ] T2: Backend-Vertragstest: jede Route liefert für das Beispiel Status und Struktur aus `vertraege/konto.json` (gegen echte Ktor-Anwendung und eingebettetes PostgreSQL) (REQ-001, REQ-003, REQ-019)
- [ ] T3: App-Vertragstest: `HttpKontoApi` gegen lokalen `HttpServer` mit den Beispielen; sendet die Beispiel-Anfragen, liest jede Antwort in den richtigen `Ergebnis`-Fall; `SocketException` und Zeitüberschreitung → `KeineVerbindung`; 401 → `NichtGebunden` (REQ-001 K26, K30, REQ-002 K12, REQ-003 K12, REQ-019 K10)
- [ ] T4: Vertragstest `Nachrichtenversand`: `SmtpVersand` gegen minimalen SMTP-Testserver (mit `tlsPflicht = false`: Anfrage, Erfolg, Ablehnung, Zeitüberschreitung → `VersandFehler`; mit `tlsPflicht = true` gegen denselben Server ohne STARTTLS → `VersandFehler`, keine Nachricht im Klartext angekommen) und `SmsApiVersand` gegen Ktor-Stub-Server (Anfrage, Erfolg, Ablehnung, Zeitüberschreitung → `VersandFehler`); `Versand` verteilt `SmsCode` an SMS, alles andere an SMTP; dieselbe Reihe gegen die aufzeichnende Attrappe (REQ-001 K1, K26, REQ-003 K15, K16)
- [ ] T5: Migrationstest: Flyway läuft auf leerem PostgreSQL; Unique-Constraints auf `konto.email`, `konto.mobilnummer`, `konto.geraet_token_hash`; Check auf `code.fehlversuche`; `sperrlink.geraet_token_hash` vorhanden (REQ-001 K4, REQ-019 K3, REQ-003 K17)

### Integration und Akzeptanz (Backend, API gegen echte Anwendung)
- [ ] T6: Registrierung: gültige Angaben → je ein Code an E-Mail und SMS (Attrappe); beide Codes → Abschluss → Konto mit Token; ungültige E-Mail, Nummer, Nicht-SEPA, leere Namen, fehlende Bestätigungen, Namen mit 101 Codepoints oder Ziffern → 422 mit Feld und Grund, nichts versendet; Konto speichert Zeitpunkt und beim Abschluss gesendete Versionen; Versionswechsel: Start mit alter Version → 409 `zustimmung_veraltet`, nichts versendet; Fassung ändert sich zwischen Start und Abschluss → Abschluss mit alter Version 409, kein Konto, mit neuer Version 201 und neue Version gespeichert (REQ-001 K1, K3, K5, K7-12, K28-30)
- [ ] T7: Codes: falsch → verbleibende Versuche; fünfmal falsch → `zu_viele_versuche`, auch richtiger Code abgelehnt; 10 min 0 s angenommen, 10 min 1 s abgelehnt (feste `Clock`); neuer Code macht alten ungültig (REQ-001 K13-16, REQ-019 K7)
- [ ] T8: Versandgrenzen: zweiter Code nach 59 s → 429 `frist`, nach 60 s erlaubt; sechste Nachricht in 60 min → 429 `limit` mit `wartenBis`; Anmelde-Hinweis zählt mit; Sperr-Link-Anforderungen gleich, Reservierung bleibt auch nach Versandfehler; Benachrichtigungen zählen nicht; Registrierung, bei der nur die Mobilnummer (bzw. nur die E-Mail) an der Grenze ist → 429 mit dem späteren `wartenBis`, an keinen gesendet, nichts reserviert (REQ-001 K17, K18, K31, REQ-003 K11, K15, REQ-019 K8)
- [ ] T9: E-Mail schon vergeben → gleiche Antwort wie neu, Anmelde-Hinweis statt Code; Mobilnummer vergeben → erst nach richtigem SMS-Code 409, kein Konto (REQ-001 K23, K24)
- [ ] T10: Nebenläufigkeit: 20 parallele Abschlüsse mit derselben E-Mail bzw. Nummer → genau ein Konto; parallele falsche Code-Eingaben → Zähler nie über 5; parallele Versandanfragen → höchstens eine erlaubt (REQ-001 K14, K17, K25)
- [ ] T11: Versandfehler und Versand länger als das Budget → 503 mit Kanal nach der Mindestantwortzeit, Reservierung zurückgenommen, Vorgang bleibt, erneuter Versuch sendet nur fehlenden Kanal; Vorgang nach 24 h → 404 und Aufräumjob löscht ihn (REQ-001 K26, K27, REQ-019 K10)
- [ ] T12: Anmeldung: bekannte E-Mail → Codes an E-Mail und Nummer des Kontos; unbekannte → gleiche Antwort, nichts versendet, Code-Eingaben und neue Codes verhalten sich gleich; Abschluss → neues Token, altes Token 401, eine E-Mail mit Sperr-Link und Hinweis auf Sperre des alten Geräts; Versand dieser E-Mail scheitert → Bindung bleibt, Fehler geloggt, kein zweiter Versuch; zwei parallele Abschlüsse → genau ein Token gültig (REQ-019 K1-6, K9, REQ-003 K4, K7, K16)
- [ ] T13: Gerät: `GET /v1/konto` mit Token → Kontodaten, ohne/fremdes Token → 401; `DELETE /v1/geraet` → danach 401; `POST /v1/geraet/sperre` → danach 401 und Sperr-Benachrichtigung; deren Versand scheitert → Sperre bleibt, kein zweiter Versuch (REQ-003 K1, K6, K7, K12, K13, K16, REQ-002 K10)
- [ ] T14: Sperr-Link: Anforderung für bekannte E-Mail → Link versendet; unbekannte → gleiche Antwort, nichts versendet; Versand scheitert → gleiche Antwort (K15); GET zeigt Knopf und sperrt nicht; POST sperrt, Bestätigungsseite, Benachrichtigung; zweiter POST → "bereits verwendet"; nach 30 min 1 s → "abgelaufen" mit Verweis auf die App, ohne Formular; zwei parallele POST → genau eine Sperre; Link aus Bindungs-Benachrichtigung für Gerät A, danach Gerät B gebunden → POST sperrt B nicht, Seite "kein zu sperrendes Gerät mehr gebunden", Link benutzt; Link angefordert ohne gebundenes Gerät → gleich; Sicherheits-Kopfzeilen gesetzt (REQ-003 K2, K3, K5, K7-10, K15, K17)
- [ ] T15: Sperre während laufender Aktion: Anfrage nach der Sperre mit altem Token → 401, auch wenn eine Anfrage desselben Tokens gerade läuft (REQ-003 K13)

### Integration und Akzeptanz (App)
Je Aufgabe zwei Teile: (a) Szenario von Seite zu Seite in `app/test/acceptance/` mit `KontoApi`- und `Biometrie`-Attrappe und `FlutterSecureStorage.setMockInitialValues`; (b) Widget-Tests der einzelnen Seiten in `app/test/unit/konto/seiten/` (dort misst `make test` die Coverage).
- [ ] T16a: Szenario Registrierung: Rechtstexte laden, Formular ausfüllen, Codes bestätigen, PIN zweimal, Startseite; keine Verbindung → Meldung, Eingaben bleiben, erneut versuchen; Mobilnummer/Konto vergeben → Verweis auf Anmeldung; `zustimmung_veraltet` beim Abschluss → aktuelle Fassung, erneute Zustimmung, Konto angelegt (REQ-001 K1, K5-7, K24-26, K30)
- [ ] T16b: Seiten Registrierung, Codes, PIN festlegen, Zustimmung erneuern: Hinweis "wie bei deinem Girokonto", Feldfehler mit Grund ohne API-Aufruf (inkl. 101 Codepoints, Ziffern), Pflicht-Häkchen, verbleibende Versuche, neuer Code mit Restsekunden bzw. Uhrzeit (auch bei K31), PIN-Regeln mit Nennung der Regel, Abweichung → neu festlegen (REQ-001 K2, K3, K8-22, K28, K30, K31)
- [ ] T17a: Szenario Entsperren: Start mit Token → Entsperrseite ohne Kontodaten im Widget-Baum → PIN → Startseite; fünf falsche PINs → Selbstsperre, Anmeldeseite; Hintergrund 5 min 0 s → weiter, 5 min 1 s → Entsperren (REQ-002 K1-4, K10)
- [ ] T17b: Seiten Entsperren und Einstellungen: Biometrie an → zuerst Biometrie; Abbruch/Fehlschlag → PIN; `merkmaleGeaendert` → Biometrie aus, PIN mit Hinweis; falsche PIN → verbleibende Versuche; Biometrie einschalten verlangt PIN (REQ-002 K5-9)
- [ ] T18a: Szenario ohne Netz: Entsperren klappt, zuletzt geladene Kontodaten mit Hinweis; Selbstsperre ohne Netz → Token und Merker bleiben, beim nächsten Start nachgeholt, erst nach 204/401 gelöscht (REQ-002 K10, K12)
- [ ] T18b: Seiten Start und Einstellungen ohne Netz: Hinweis "Keine Verbindung"; Abmelden ohne Netz → Meldung, nicht erledigt, Daten bleiben (REQ-002 K12, K13, REQ-003 K14)
- [ ] T19a: Szenario Sperren und Anmelden: Abmelden → Daten gelöscht, Willkommensseite; 401 bei beliebiger Aktion → Daten gelöscht, Anmeldeseite mit Hinweis; Anmeldung auf neuem Gerät bis zur Startseite (REQ-003 K1, K12, REQ-019 K1, K2)
- [ ] T19b: Seiten Anmelden und Gerät verloren: E-Mail eingeben → gleiche Bestätigung unabhängig vom Ergebnis; keine Verbindung → Meldung, nicht als erledigt angezeigt, erneut versuchen (REQ-003 K2, K8, K14, REQ-019 K10)
- [ ] T20: Barrierefreiheit aller neuen Seiten (in `app/test/unit/`): `labeledTapTargetGuideline`, `androidTapTargetGuideline`, `textContrastGuideline`; mit `TextScaler.linear(2.0)` keine Überlauf-Ausnahme (Artikel 14; REQ-001, REQ-002, REQ-003, REQ-019)

### Eigenschaften (`design.md`, Test-Eigenschaften)
- [ ] T21: App (`kiri_check`): Eigenschaften 1 (inkl. vollständiger Zählung 999 980), 2, 3 (Länge mit `runes.length`), 9, 10 (REQ-001 K3, K10, K19-21, K28, REQ-002 K2, K3, K9-11)
- [ ] T22: Backend (`kotest-property`): Eigenschaften 2, 3 (Länge mit `codePointCount`), 4, 5, 6, 7, 8 (REQ-001 K3, K4, K8-10, K13-15, K17, K18, K28, K31, REQ-003 K5, K9)
- [ ] T23: Backend gegen eingebettetes PostgreSQL: Eigenschaften 11 bis 16, Antwortzeiten mit verkleinerten Werten (z. B. Budget 100 ms, Mindestantwortzeit 150 ms) (REQ-001 K23, K25, REQ-003 K3, K6, K8, K13, K15, K17, REQ-019 K3, K4, K6, K9, Artikel 13)

### Unit (Fehlerfälle und Grenzwerte)
- [ ] T24: App: PBKDF2-HMAC-SHA256 gegen veröffentlichte Testvektoren; PIN-Prüfwert mit falschem Format → Daten löschen; geschützter Speicher wirft → Willkommensseite mit Hinweis; Namen mit 100/101 Codepoints, zerlegtem Akzent und Zeichen außerhalb der BMP (REQ-001 K28, REQ-002 K9, REQ-003 K12)
- [ ] T25: Backend: Konfiguration ohne Pflichtvariable → Fehlermeldung nennt Variable, nicht Wert; SMS-URL ohne `https://` → Start bricht ab; keine Umgebungsvariable schaltet die TLS-Pflicht ab; ungültiges JSON → 400 ohne Echo; Datenbank weg → 503; Sperrlink-Token mit ungültigem Format → Seite "ungültig" ohne Echo; Namen mit 100/101 Codepoints, zerlegtem Akzent und Zeichen außerhalb der BMP (REQ-001 K8, K10, K28, REQ-003 K3)

## 2. Umsetzung (grün)
Backend:
- [ ] T26: `Abhaengigkeiten` (inkl. Versandbudget, Mindestantwortzeit, Rechtstexte), `Konfiguration.ausUmgebung()`, `Main.kt`, `HealthAcceptanceTest` auf eingebettetes PostgreSQL umstellen (alle)
- [ ] T27: Migration `V1__konto.sql`, Flyway beim Start (REQ-001 K4, REQ-019 K3, REQ-003 K17)
- [ ] T28: `Eingaben` (Namen mit Länge in Codepoints und erlaubten Zeichen, E-Mail, Mobilnummer mit SEPA-Liste) (REQ-001 K3, K8-10, K28)
- [ ] T29: `pruefeVersand` und Reservierung für einen oder zwei Empfänger unter Advisory-Lock (REQ-001 K17, K18, K31)
- [ ] T30: Codes: erzeugen, HMAC, ersetzen, prüfen mit atomarem Zähler und Alter (REQ-001 K13-16)
- [ ] T31: `Nachrichtenversand`, `Versand`, `Texte`, aufzeichnende Attrappe (Testcode), `SmtpVersand` mit STARTTLS-Pflicht und Zeitgrenzen, `SmsApiVersand` (REQ-001 K1, K23, K26, REQ-003 K2, K7, REQ-019 K5)
- [ ] T32: Versandbudget, Mindestantwortzeit, Hintergrundversand mit Fehler-Log (REQ-001 K23, K26, REQ-003 K15, K16, REQ-019 K6, K10)
- [ ] T33: Routen Rechtstexte, Registrierung, Codes, Bestätigung, Abschluss inkl. K23, K24, K25, K29, K30 (REQ-001 K1, K5, K7, K23-26, K29, K30)
- [ ] T34: Routen Anmeldung inkl. Platzhaltercodes, Binden unter `FOR UPDATE`, Sperrlink für das neue Gerät, Benachrichtigung (REQ-019 K1-10, REQ-003 K4, K7, K16)
- [ ] T35: `Authentication` (bearer) mit Nachschlagen pro Anfrage; `GET /v1/konto`, `DELETE /v1/geraet`, `POST /v1/geraet/sperre` (REQ-003 K1, K6, K7, K12, K13, REQ-002 K10)
- [ ] T36: Sperr-Links: Anforderung mit Geräte-Hash, Sperrseite GET/POST ohne Formular, mit Kopfzeilen, Abgleich des Geräts (REQ-003 K2, K3, K5, K8-11, K15, K17)
- [ ] T37: Aufräumjob (REQ-001 K27)

App:
- [ ] T38: `eingaben.dart`, `pin_hash.dart` (REQ-001 K3, K8-10, K19-21, K28)
- [ ] T39: `KontoApi`, `HttpKontoApi`, `Ergebnis` (REQ-001 K26, K30, REQ-019 K10)
- [ ] T40: `Geraetespeicher` (REQ-002 K10-12, REQ-003 K1)
- [ ] T41: `Sitzung`: Zustände, PIN-Prüfung, Zähler, Selbstsperre mit Bestätigung, 5-Minuten-Regel, 401-Behandlung (REQ-002 K1-3, K9-13, REQ-003 K12)
- [ ] T42: `Biometrie` und `PlattformBiometrie` nach Ergebnis von T0b (REQ-002 K5-8)
- [ ] T43: Seiten Willkommen, Registrierung, Codes, PIN festlegen, Zustimmung erneuern (REQ-001)
- [ ] T44: Seiten Entsperren, Start, Einstellungen (REQ-002, REQ-003 K1)
- [ ] T45: Seiten Anmelden, Gerät verloren (REQ-019, REQ-003 K2, K8, K14)
- [ ] T46: `app.dart` verdrahten; `DIGIRO_API_URL` per `--dart-define` (alle)
- [ ] T47: Nativ: `MainActivity` als `FlutterFragmentActivity` mit `FLAG_SECURE`; iOS `SceneDelegate` mit deckender Ansicht, `NSFaceIDUsageDescription` (REQ-002 K4, K6)

## 3. Abschluss
- [ ] T48: Manuelle Prüfung nach `design.md` (Tabelle "Nicht automatisierbar"): Android-Gerät oder Emulator und iOS-Gerät; Ergebnis im PR (REQ-002 K4, K6-8, REQ-003 K3, Artikel 14)
- [ ] Status von REQ-001, REQ-002, REQ-003, REQ-019 in `spec.md` auf `active`, Änderungshistorie ergänzt
- [ ] `make check` grün
