# 0004: E-Mail und SMS über einen Anbieter in der EU hinter einer eigenen Schnittstelle

- Status: vorgeschlagen
- Datum: 2026-12-11
- Betrifft: REQ-001, REQ-003, REQ-019

## Kontext
Registrierung und Anmeldung senden Codes per E-Mail und SMS, dazu Anmelde-Hinweise, Sperr-Links und Sicherheits-Benachrichtigungen. Ein eigener Mail- oder SMS-Versand ist nicht sinnvoll (Zustellbarkeit, Netzbetreiber-Verträge). Artikel 13 verlangt Verarbeitung in der EU, Artikel 8 keine Secrets im Repo, Artikel 6 einen Vertragstest, wenn ein Dienst in Tests nicht verfügbar ist. In der Entwicklungs- und CI-Umgebung gibt es keinen Zugang zu einem Anbieter, und jede echte Nachricht kostet.

## Entscheidung
- Das Backend spricht den Versand nur über die Schnittstelle `Nachrichtenversand` (`eu.digiro.backend.versand`) an. Bewusste Ausnahme von Artikel 7 aus denselben Gründen wie ADR 0002: der Dienst ist in Tests nicht verfügbar und braucht eine Attrappe mit Vertragstest.
- Die echte Implementierung ruft die HTTP-API des Anbieters mit `java.net.http.HttpClient` aus dem JDK und `kotlinx.serialization` auf. Kein SDK des Anbieters, keine neue Bibliothek.
- Vertragstest: Die echte Implementierung läuft gegen einen lokalen Stub-Server (Ktor/Netty, schon vorhanden), der die dokumentierten Anfragen des Anbieters prüft und dessen dokumentierte Erfolgs- und Fehlerantworten liefert. Dieselbe Testreihe prüft die aufzeichnende Attrappe, die alle anderen Tests benutzen.
- Zugangsdaten nur als Umgebungsvariablen (`DIGIRO_VERSAND_API_URL`, `DIGIRO_VERSAND_API_SCHLUESSEL`, `DIGIRO_VERSAND_ABSENDER`). Ohne Konfiguration startet das Backend nicht.
- Nachrichten sind reiner Text ohne Namen der Person und ohne Tracking-Links oder Öffnungsverfolgung; beim Anbieter wird Klick- und Öffnungsverfolgung abgeschaltet (Artikel 13, REQ-015).

Anbieter (Entscheidung des Nutzers, offene Entscheidung E2 in `features/konto/design.md`):
- Vorschlag: ein Anbieter für E-Mail und SMS, Kandidat Brevo (Sitz Frankreich). Ein Vertrag, ein Schlüssel, eine Implementierung.
- Alternative: getrennt, E-Mail über Scaleway Transactional Email (Frankreich), SMS über seven.io (Deutschland). Dann zwei Implementierungen derselben Schnittstelle, je Kanal eine.
- Vor der Wahl zu prüfen: Serverstandort der Verarbeitung in der EU, Auftragsverarbeitungsvertrag, Unterauftragnehmer, Abschaltbarkeit von Tracking, Zustellung von SMS in alle SEPA-Länder.

## Konsequenzen
- Bis der Nutzer einen Anbieter gewählt und ein Konto angelegt hat, läuft alles mit der Attrappe; echte Zustellung wird manuell auf einer Staging-Umgebung geprüft.
- Ein Anbieterwechsel betrifft nur das Paket `versand`.
- Laufende Kosten pro SMS; die Versandgrenzen (REQ-001 K17, K18) begrenzen auch die Kosten.
- Für den Absender der E-Mails braucht es eine eigene Domain mit SPF, DKIM und DMARC (Betrieb).
