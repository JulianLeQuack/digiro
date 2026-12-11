# Feature: Bankkonto verknüpfen

## Ziel
Nutzer verbinden ihr bestehendes Girokonto mit Digiro, damit Zahlungen direkt von diesem Konto laufen. Digiro verwahrt kein Geld der Nutzer.

## Nutzergeschichten
- Als Nutzer möchte ich mein Girokonto verknüpfen, damit ich aus der App bezahlen kann.
- Als Nutzer möchte ich meinen Kontostand sehen, bevor ich zahle.
- Als Nutzer möchte ich die Verknüpfung jederzeit wieder lösen.

## Requirements

### REQ-004: Konto über die eigene Bank verknüpfen
Status: draft

Der Nutzer wählt seine Bank und erteilt dort die Zustimmung zum Kontozugriff.

Akzeptanzkriterien:
1. WENN ein Nutzer seine Bank wählt und bei der Bank zustimmt, DANN SOLL das System das Konto mit IBAN und Kontoinhaber in der App anzeigen.
2. FALLS der Nutzer die Zustimmung bei der Bank abbricht oder sie fehlschlägt, DANN SOLL das System nichts speichern und den Grund verständlich anzeigen.
3. FALLS die Bank nicht unterstützt wird, DANN SOLL das System das vor dem Weiterleiten sagen.
4. FALLS der Kontoinhaber nicht zum Namen im Digiro-Konto passt, DANN SOLL das System die Verknüpfung ablehnen.

### REQ-005: Kontostand anzeigen
Status: draft

Akzeptanzkriterien:
1. WENN ein verknüpftes Konto geöffnet wird, DANN SOLL das System den verfügbaren Saldo mit Zeitpunkt der Abfrage anzeigen.
2. FALLS die Bank nicht erreichbar ist, DANN SOLL das System den letzten bekannten Saldo als veraltet markiert anzeigen.
3. FALLS die Zustimmung bei der Bank abgelaufen ist, DANN SOLL das System zur erneuten Zustimmung auffordern.

### REQ-006: Verknüpfung lösen
Status: draft

Akzeptanzkriterien:
1. WENN ein Nutzer die Verknüpfung löst, DANN SOLL das System die Zustimmung beim Anbieter widerrufen und die gespeicherten Kontodaten löschen.
2. FALLS der Widerruf beim Anbieter fehlschlägt, DANN SOLL das System das Konto trotzdem in der App entfernen und den Widerruf erneut versuchen.

## Nicht Teil dieses Features
Mehrere Konten gleichzeitig, Kreditkarten, Konten außerhalb der von finAPI unterstützten Banken.

## Offene Fragen
- Annahme: In der ersten Version genau ein verknüpftes Konto pro Nutzer.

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
