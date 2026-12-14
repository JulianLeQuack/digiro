# Produkt: Digiro

## Vision
Digiro ist eine quelloffene App für Android und iOS, mit der Menschen in Europa Geld an Personen und Händler schicken, als Alternative zu PayPal. Zahlungen laufen direkt vom eigenen Girokonto per SEPA-Echtzeitüberweisung; Digiro verwahrt kein Kundengeld. Der Code ist offen, damit jeder prüfen kann, was mit Daten und Geld passiert.

## Nutzer
Privatpersonen mit einem Girokonto bei einer Bank im SEPA-Raum, zuerst in Deutschland. Typische Situationen: Geld unter Freunden teilen, kleine Beträge an Bekannte oder Vereine zahlen, per QR-Code vor Ort bezahlen.

## Plattform und Stack
- App: Flutter (Dart) für Android und iOS aus einer Codebasis. Siehe `decisions/0001-stack.md`.
- Backend: Kotlin mit Ktor auf der JVM, Daten in PostgreSQL (siehe `decisions/0003-persistenz-postgresql.md`). Hält die Schlüssel zum Zahlungsanbieter, damit sie nie auf dem Gerät liegen.
- Zahlungen und Kontozugriff: über einen nach PSD2 lizenzierten Anbieter, zuerst finAPI, hinter einer austauschbaren Schnittstelle für den späteren Ausbau in andere EU-Länder. Siehe `decisions/0002-zahlungsanbieter.md`.

## Erfolgskriterien
- Eine Echtzeitüberweisung ist vom Öffnen der App bis zur Ausführungsbestätigung in unter 30 Sekunden erledigt.
- Keine Zahlung wird doppelt oder ohne starke Authentifizierung ausgeführt.
- Die App enthält keine Tracking-Dienste; jeder kann das im Quellcode nachprüfen.

## Erste Version (Bauplan)
1. Konto und Anmeldung: `features/konto/spec.md` (REQ-001 bis REQ-003, REQ-019)
2. Bankkonto verknüpfen: `features/bankkonto/spec.md` (REQ-004 bis REQ-006)
3. Geld senden per Echtzeitüberweisung: `features/ueberweisung/spec.md` (REQ-007 bis REQ-009)
4. Zahlungsanforderung per QR-Code oder Link: `features/zahlungsanforderung/spec.md` (REQ-010, REQ-011)
5. Zahlungsverlauf: `features/verlauf/spec.md` (REQ-012, REQ-013)

Querschnitt, gilt ab Feature 1: `features/quality/spec.md` (REQ-014 bis REQ-018).

Für Entwicklung und Tests: Demo-Modus der App ohne Backend, `features/demo/spec.md` (REQ-020).

## Bewusst nicht enthalten
Eigenes E-Geld-Wallet oder Guthaben, Karten, Händler-Checkout und Shop-Plugins, Krypto, Kredite, Zahlungen außerhalb des SEPA-Raums, Web-App. Ein eigenes Guthaben-Wallet würde eine E-Geld-Lizenz oder einen Partner mit Lizenz erfordern und kommt frühestens nach der ersten Version.

## Qualitätsanforderungen
- Datenschutz nach DSGVO, Verarbeitung nur in der EU, kein Tracking (REQ-014, REQ-015)
- Starke Kundenauthentifizierung bei jeder Zahlung (REQ-009)
- Sichere Speicherung auf dem Gerät (REQ-016)
- Barrierefreiheit nach WCAG 2.1 AA (REQ-017)
- Deutsch und Englisch (REQ-018)

## Annahmen und offene Fragen
- Annahme: Digiro ist selbst kein Zahlungsinstitut. Zahlungsauslösung und Kontoinformation erbringt ein lizenzierter Anbieter (finAPI). Ob für den Betrieb trotzdem eine eigene Erlaubnis oder Registrierung bei der BaFin nötig ist, muss vor dem Livegang rechtlich geprüft werden.
- Annahme: Entwicklung und Tests laufen gegen die Sandbox von finAPI. Zugangsdaten werden als Secrets hinterlegt, sobald ein Konto besteht.
- Annahme: Ein verknüpftes Girokonto pro Nutzer in der ersten Version.
- EU-weiter Ausbau: weitere Länder über zusätzliche Anbieter hinter derselben Schnittstelle (z. B. Tink, GoCardless oder Yapily), ohne Änderung der App.
- Offene Fragen je Feature stehen dort als `[KLÄREN: …]`.
