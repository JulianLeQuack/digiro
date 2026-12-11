# Feature: Zahlungsverlauf

## Ziel
Nutzer sehen jederzeit, welche Zahlungen sie über Digiro gesendet und empfangen haben, und in welchem Zustand sie sind.

## Nutzergeschichten
- Als Nutzer möchte ich meine letzten Zahlungen sehen, damit ich den Überblick behalte.

## Requirements

### REQ-012: Liste der Zahlungen
Status: draft

Akzeptanzkriterien:
1. WENN ein Nutzer den Verlauf öffnet, DANN SOLL das System die über Digiro ausgelösten Zahlungen neueste zuerst mit Gegenüber, Betrag, Datum und Status zeigen.
2. FALLS noch keine Zahlung existiert, DANN SOLL das System einen leeren Zustand mit Hinweis auf „Geld senden" zeigen.
3. FALLS der Verlauf nicht geladen werden kann, DANN SOLL das System die zuletzt geladenen Einträge als veraltet zeigen.

### REQ-013: Zahlungsdetails
Status: draft

Akzeptanzkriterien:
1. WENN ein Nutzer eine Zahlung öffnet, DANN SOLL das System IBAN des Gegenübers, Verwendungszweck, Zeitpunkte und Status zeigen.
2. FALLS eine Zahlung abgelehnt wurde, DANN SOLL das System den Grund in verständlicher Sprache zeigen.

## Nicht Teil dieses Features
Umsätze des Bankkontos außerhalb von Digiro, Export als CSV oder PDF, Kategorien.

## Prüfliste vor der Freigabe
- [ ] Keine `[KLÄREN: …]` mehr offen
- [ ] Jedes Kriterium ist ein einzelner, testbarer SOLL-Satz
- [ ] Fehlerfälle und Grenzwerte sind abgedeckt
- [ ] Keine Technik in dieser Datei (gehört in design.md)
- [ ] Keine spekulativen Funktionen
- [ ] Erfolg ist messbar

## Änderungshistorie
| Datum | Änderung | REQ / BUG | PR |
|-------|----------|-----------|----|
| 2026-12-11 | Entwurf beim Einrichten | alle | – |
