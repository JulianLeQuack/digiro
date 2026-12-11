# 0004: E-Mail per SMTP, SMS über einen Anbieter in der EU, hinter einer eigenen Schnittstelle

- Status: akzeptiert
- Datum: 2026-12-11
- Betrifft: REQ-001, REQ-003, REQ-019

## Kontext
Registrierung und Anmeldung senden Codes per E-Mail und SMS, dazu Anmelde-Hinweise, Sperr-Links und Sicherheits-Benachrichtigungen. SMS lassen sich nur über einen Anbieter mit Netzbetreiber-Verträgen versenden. Bei E-Mail ist ein eigener Mailserver möglich und vom Nutzer langfristig gewünscht, für den Start aber wegen der Zustellbarkeit neuer Absender-IPs (Reputation, Spamfilter) ein Relay eines Anbieters sinnvoller; der Wechsel soll ohne Codeänderung gehen. Artikel 13 verlangt Verarbeitung in der EU, Artikel 8 keine Secrets im Repo, Artikel 6 einen Vertragstest, wenn ein Dienst in Tests nicht verfügbar ist. In der Entwicklungs- und CI-Umgebung gibt es keinen Zugang zu einem Anbieter, und jede echte Nachricht kostet.

## Entscheidung
- Das Backend spricht den Versand nur über die Schnittstelle `Nachrichtenversand` (`eu.digiro.backend.versand`) an. Bewusste Ausnahme von Artikel 7 aus denselben Gründen wie ADR 0002: die Dienste sind in Tests nicht verfügbar und brauchen eine Attrappe mit Vertragstest.
- **E-Mail per SMTP** (Entscheidung des Nutzers, E2, 2026-12-11): Das Backend versendet über SMTP mit STARTTLS auf Port 587 an ein Relay. Zuerst ist das ein EU-Anbieter mit SMTP-Relay (Kandidaten: Brevo oder Scaleway Transactional Email, beide Frankreich), wegen der Zustellbarkeit neuer Absender-IPs. Später lässt sich ohne Codeänderung auf einen eigenen Mailserver (z. B. Postfix im Container) umstellen, nur durch Konfiguration.
- SMTP-Sicherheit: STARTTLS ist Pflicht (`mail.smtp.starttls.required=true`), Zertifikat und Hostname werden gegen den Truststore des JDK geprüft (`mail.smtp.ssl.checkserveridentity=true`, kein `mail.smtp.ssl.trust`), Zeitgrenzen für Verbindung, Lesen und Schreiben je 3 s. Die TLS-Pflicht lässt sich nur im Testcode über `SmtpEinstellungen(tlsPflicht = false)` abschalten, nie über eine Umgebungsvariable. Ein eigener Mailserver muss deshalb STARTTLS mit gültigem Zertifikat anbieten.
- Neue Abhängigkeit: `org.eclipse.angus:angus-mail` 2.0.5 (Implementierung von Jakarta Mail, Eclipse Foundation, EPL 2.0/GPL+CE; bringt `jakarta.mail-api` und `jakarta.activation-api` mit). Am 2026-12-11 gegen Maven Central geprüft: 2.0.5 ist die neueste stabile Version (2.1.0-M1 ist ein Meilenstein). Begründung: SMTP mit STARTTLS und Authentifizierung selbst zu schreiben wäre fehleranfällig und sicherheitskritisch. Verworfen: HTTP-API eines Anbieters (bindet an diesen Anbieter, ein eigener Mailserver wäre nicht ohne neuen Code möglich).
- **SMS über die HTTP-API eines Anbieters in der EU** mit `java.net.http.HttpClient` aus dem JDK und `kotlinx.serialization`, ohne SDK, nur über `https://` (beim Start geprüft), Zeitgrenzen je 3 s. Kandidat: seven.io (Deutschland) oder derselbe Anbieter wie für E-Mail, falls er SMS in alle SEPA-Länder zustellt. Die Wahl trifft der Nutzer vor dem ersten Deployment.
- Aufbau: `Versand` implementiert `Nachrichtenversand` und gibt SMS an `SmsApiVersand`, alle E-Mails an `SmtpVersand`. Die Attrappe gibt es nur im Testcode.
- Vertragstests: Die SMTP-Implementierung läuft gegen einen minimalen SMTP-Testserver im Testcode (Socket, nur die nötigen Befehle, ohne TLS, deshalb dort mit `tlsPflicht = false`; ein zusätzlicher Test mit `tlsPflicht = true` gegen denselben Server erwartet `VersandFehler`), die SMS-Implementierung gegen einen lokalen Ktor-Stub-Server, der die dokumentierten Anfragen und Antworten des Anbieters nachbildet. Dieselbe Testreihe prüft die aufzeichnende Attrappe, die alle anderen Tests benutzen.
- Zugangsdaten nur als Umgebungsvariablen (`DIGIRO_SMTP_HOST`, `DIGIRO_SMTP_PORT`, `DIGIRO_SMTP_BENUTZER`, `DIGIRO_SMTP_PASSWORT`, `DIGIRO_MAIL_ABSENDER`, `DIGIRO_SMS_API_URL`, `DIGIRO_SMS_API_SCHLUESSEL`). Ohne Konfiguration startet das Backend nicht.
- Nachrichten sind reiner Text ohne Namen der Person und ohne Tracking-Links oder Öffnungsverfolgung; beim Anbieter wird Klick- und Öffnungsverfolgung abgeschaltet (Artikel 13, REQ-015).
- Vor der Wahl der Anbieter zu prüfen: Verarbeitung in der EU, Auftragsverarbeitungsvertrag, Unterauftragnehmer, Abschaltbarkeit von Tracking, SMS-Zustellung in alle SEPA-Länder.

## Konsequenzen
- Die automatisierten Tests brauchen weder Relay noch SMS-Anbieter. Ein Start des Backends außerhalb der Tests braucht ein eingerichtetes Relay und einen SMS-Zugang; bis die Anbieter gewählt sind, gibt es also keine lauffähige Staging-Umgebung. Echte Zustellung wird dort manuell geprüft.
- Bekannte Grenze: Nimmt das Relay eine E-Mail an (SMTP 250) und kommt später ein Rückläufer (Postfach existiert nicht), gilt sie als versendet; REQ-001 K26 greift dann nicht, die Person kann nach 60 s einen neuen Code anfordern. Rückläufer werden nicht ausgewertet. Dasselbe gilt für SMS, die der Anbieter annimmt, aber nicht zustellt.
- Ein Wechsel des Mail-Relays oder zum eigenen Mailserver ist reine Konfiguration; ein Wechsel des SMS-Anbieters betrifft nur das Paket `versand`.
- Ein eigener Mailserver bei Hetzner braucht die Freischaltung von Port 25 durch den Hoster sowie PTR, SPF, DKIM und DMARC (Betrieb, nicht Teil dieses Features).
- Laufende Kosten pro SMS; die Versandgrenzen (REQ-001 K17, K18) begrenzen auch die Kosten.
- Für den Absender der E-Mails braucht es eine eigene Domain mit SPF, DKIM und DMARC (Betrieb).
