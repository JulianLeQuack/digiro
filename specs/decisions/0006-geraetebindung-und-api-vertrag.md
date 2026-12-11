# 0006: Geräte-Token statt Sitzungen, gemeinsame Vertragsbeispiele für App und Backend

- Status: vorgeschlagen
- Datum: 2026-12-11
- Betrifft: REQ-001, REQ-002, REQ-003, REQ-019 (und jede spätere Anfrage der App)

## Kontext
Ein Konto ist an genau ein Gerät gebunden (REQ-019 K3). Ein gesperrtes Gerät darf ab der Sperre keine Anfrage mehr durchbringen, auch wenn sie während einer laufenden Aktion kommt (REQ-003 K6, K13). Die App muss offline entsperrbar sein, also gibt es keine Anmeldung am Backend bei jedem Öffnen. Die App kann in ihren Tests das Backend nicht erreichen, und das Backend kennt die Erwartungen der App nicht; trotzdem muss beides zusammenpassen (Artikel 6).

Betrachtet für die Authentisierung: signierte Tokens (JWT) mit kurzer Laufzeit und Erneuerung; Sitzungen mit Cookie; ein zufälliges, langlebiges Geräte-Token, dessen Hash am Konto steht. JWT bräuchte eine Bibliothek, Schlüsselverwaltung und eine Sperrliste, um K13 zu erfüllen; Sitzungen passen nicht zu einer App ohne Anmeldung beim Öffnen.

## Entscheidung
- Beim Binden erzeugt das Backend 32 Zufallsbytes als Geräte-Token, gibt sie einmal aus und speichert nur den SHA-256-Hash am Konto (eine Spalte, also höchstens ein Gerät). Sperren und Abmelden löschen den Hash; neues Binden ersetzt ihn. Jede Anfrage schlägt den Hash in der Datenbank nach, ohne Cache.
- Prüfung mit dem Ktor-Plugin `Authentication` (`bearer`) aus `io.ktor:ktor-server-auth` 3.6.2, derselben Version wie die übrigen Ktor-Module. Framework-Funktion statt eigenem Interceptor (Artikel 7).
- API-Vertrag: Beispiele für jede Anfrage und Antwort stehen in `vertraege/konto.json` im Wurzelverzeichnis. Das Backend prüft in seinen Tests, dass seine echten Antworten dieselbe Struktur (Schlüssel, JSON-Typen, Status) haben; die App prüft, dass `HttpKontoApi` jedes Beispiel gegen einen lokalen `HttpServer` richtig liest und richtig sendet. Ändert sich ein Beispiel, schlagen beide Seiten fehl, bis beide angepasst sind. Ein neues Verzeichnis `vertraege/` statt einer OpenAPI-Datei samt Generator, weil es keine weitere Abhängigkeit braucht.
- Version am 2026-12-11 gegen Maven Central geprüft.

## Konsequenzen
- Sperren wirkt sofort für die nächste Anfrage; dafür kostet jede Anfrage einen Datenbankzugriff.
- Ein ausgelesenes Token gilt bis zur nächsten Sperre oder Neubindung; es gibt keinen Ablauf. Gegenmaßnahmen stehen in `features/konto/design.md` (Sicherheit).
- `vertraege/` gilt für `check_change_scope.py` als Code; Änderungen daran brauchen wie Code eine Spec-Änderung, wenn sie Verhalten ändern.
- Spätere Features (Bankkonto, Überweisung) legen ihre Beispiele in eigene Dateien unter `vertraege/`.
