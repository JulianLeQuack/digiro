# 0004: E-Mail per SMTP, SMS über einen Anbieter in der EU, hinter einer eigenen Schnittstelle

- Status: akzeptiert
- Datum: 2026-12-11
- Betrifft: REQ-001, REQ-003, REQ-019

## Kontext
Registrierung und Anmeldung senden Codes per E-Mail und SMS, dazu Anmelde-Hinweise, Sperr-Links und Sicherheits-Benachrichtigungen. Ein eigener Mail- oder SMS-Versand ist nicht sinnvoll (Zustellbarkeit, Netzbetreiber-Verträge). Artikel 13 verlangt Verarbeitung in der EU, Artikel 8 keine Secrets im Repo, Artikel 6 einen Vertragstest, wenn ein Dienst in Tests nicht verfügbar ist. In der Entwicklungs- und CI-Umgebung gibt es keinen Zugang zu einem Anbieter, und jede echte Nachricht kostet.

## Entscheidung
- Das Backend spricht den Versand nur über die Schnittstelle `Nachrichtenversand` (`eu.digiro.backend.versand`) an. Bewusste Ausnahme von Artikel 7 aus denselben Gründen wie ADR 0002: die Dienste sind in Tests nicht verfügbar und brauchen eine Attrappe mit Vertragstest.
- **E-Mail per SMTP** (Entscheidung des Nutzers, E2, 2026-12-11): Das Backend versendet über SMTP mit STARTTLS auf Port 587 an ein Relay. Zuerst ist das ein EU-Anbieter mit SMTP-Relay (Kandidaten: Brevo oder Scaleway Transactional Email, beide Frankreich), wegen der Zustellbarkeit neuer Absender-IPs. Später lässt sich ohne Codeänderung auf einen eigenen Mailserver (z. B. Postfix im Container) umstellen, nur durch Konfiguration.
- Neue Abhängigkeit: `org.eclipse.angus:angus-mail` 2.0.5 (Implementierung von Jakarta Mail, Eclipse Foundation, EPL 2.0/GPL+CE). Begründung: SMTP mit STARTTLS und Authentifizierung selbst zu schreiben wäre fehleranfällig und sicherheitskritisch. Verworfen: HTTP-API eines Anbieters (bindet an diesen Anbieter, ein eigener Mailserver wäre nicht ohne neuen Code möglich).
- **SMS über die HTTP-API eines Anbieters in der EU** mit `java.net.http.HttpClient` aus dem JDK und `kotlinx.serialization`, ohne SDK. Kandidat: seven.io (Deutschland) oder derselbe Anbieter wie für E-Mail, falls er SMS in alle SEPA-Länder zustellt. Die Wahl trifft der Nutzer vor dem ersten Deployment.
- Vertragstests: Die SMTP-Implementierung läuft gegen einen minimalen SMTP-Testserver im Testcode (Socket, nur die nötigen Befehle, ohne TLS), die SMS-Implementierung gegen einen lokalen Ktor-Stub-Server, der die dokumentierten Anfragen und Antworten des Anbieters nachbildet. Dieselbe Testreihe prüft die aufzeichnende Attrappe, die alle anderen Tests benutzen.
- Zugangsdaten nur als Umgebungsvariablen (`DIGIRO_SMTP_HOST`, `DIGIRO_SMTP_PORT`, `DIGIRO_SMTP_BENUTZER`, `DIGIRO_SMTP_PASSWORT`, `DIGIRO_MAIL_ABSENDER`, `DIGIRO_SMS_API_URL`, `DIGIRO_SMS_API_SCHLUESSEL`). Ohne Konfiguration startet das Backend nicht.
- Nachrichten sind reiner Text ohne Namen der Person und ohne Tracking-Links oder Öffnungsverfolgung; beim Anbieter wird Klick- und Öffnungsverfolgung abgeschaltet (Artikel 13, REQ-015).
- Vor der Wahl der Anbieter zu prüfen: Verarbeitung in der EU, Auftragsverarbeitungsvertrag, Unterauftragnehmer, Abschaltbarkeit von Tracking, SMS-Zustellung in alle SEPA-Länder.

## Konsequenzen
- Bis der Nutzer einen Anbieter gewählt und ein Konto angelegt hat, läuft alles mit der Attrappe; echte Zustellung wird manuell auf einer Staging-Umgebung geprüft.
- Ein Wechsel des Mail-Relays oder zum eigenen Mailserver ist reine Konfiguration; ein Wechsel des SMS-Anbieters betrifft nur das Paket `versand`.
- Ein eigener Mailserver bei Hetzner braucht die Freischaltung von Port 25 durch den Hoster sowie PTR, SPF, DKIM und DMARC (Betrieb, nicht Teil dieses Features).
- Laufende Kosten pro SMS; die Versandgrenzen (REQ-001 K17, K18) begrenzen auch die Kosten.
- Für den Absender der E-Mails braucht es eine eigene Domain mit SPF, DKIM und DMARC (Betrieb).
