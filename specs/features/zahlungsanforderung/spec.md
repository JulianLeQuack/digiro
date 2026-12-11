# Feature: Zahlungsanforderung per QR-Code oder Link

## Ziel
Wer Geld bekommen soll, erstellt eine Anforderung, die der Zahlende ohne Abtippen von IBAN und Betrag bezahlt.

## Nutzergeschichten
- Als Nutzer möchte ich einen QR-Code mit Betrag zeigen, damit mein Gegenüber direkt zahlt.
- Als Nutzer möchte ich einen Link verschicken, damit Freunde mir ihren Anteil zahlen.

## Requirements

### REQ-010: Anforderung erstellen
Status: draft

Akzeptanzkriterien:
1. WENN ein Nutzer Betrag und Zweck eingibt, DANN SOLL das System einen QR-Code und einen teilbaren Link mit Empfänger, Betrag und Zweck erzeugen.
2. WO kein Betrag angegeben ist, SOLL das System den Zahlenden den Betrag eingeben lassen.
3. FALLS der Betrag ungültig ist, DANN SOLL das System keine Anforderung erzeugen.
4. Das System SOLL eine Anforderung nach 14 Tagen oder nach der Bezahlung ungültig machen.

### REQ-011: Anforderung bezahlen
Status: draft

Akzeptanzkriterien:
1. WENN ein Nutzer einen Digiro-QR-Code scannt oder einen Link öffnet, DANN SOLL das System die Überweisung mit vorausgefüllten Daten zur Prüfung anzeigen.
2. FALLS die Anforderung abgelaufen oder schon bezahlt ist, DANN SOLL das System das anzeigen und keine Zahlung anbieten.
3. FALLS der Code kein Digiro-Code ist, aber ein gültiger EPC-QR-Code (GiroCode), DANN SOLL das System ihn ebenfalls übernehmen.
4. FALLS der Code weder noch ist, DANN SOLL das System ihn ablehnen.

## Nicht Teil dieses Features
Rechnungen, Händler-Checkout, Teilen einer Rechnung auf mehrere Personen.

## Offene Fragen
- [KLÄREN: Sollen Personen ohne Digiro über den Link im Browser zahlen können? Vorschlag: später.]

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
