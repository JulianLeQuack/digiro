# Feature: Geld senden (Echtzeitüberweisung)

## Ziel
Nutzer schicken Geld an eine Person oder einen Händler, und das Geld ist innerhalb von Sekunden beim Empfänger.

## Nutzergeschichten
- Als Nutzer möchte ich einer Freundin Geld an ihre IBAN schicken, damit wir eine Rechnung teilen.
- Als Nutzer möchte ich vor dem Senden sehen, ob der Name zur IBAN passt, damit ich nicht an Betrüger zahle.

## Requirements

### REQ-007: Echtzeitüberweisung an IBAN
Status: draft

Akzeptanzkriterien:
1. WENN ein Nutzer IBAN, Name, Betrag und Verwendungszweck eingibt und die Zahlung bestätigt, DANN SOLL das System eine Echtzeitüberweisung vom verknüpften Konto auslösen.
2. WENN die Bank die Ausführung meldet, DANN SOLL das System die Zahlung als ausgeführt anzeigen.
3. FALLS die IBAN ungültig ist (Prüfziffer, Länge, Land außerhalb des SEPA-Raums), DANN SOLL das System die Eingabe vor dem Absenden ablehnen.
4. FALLS der Betrag 0 ist, negativ ist oder mehr als zwei Nachkommastellen hat, DANN SOLL das System ihn ablehnen.
5. FALLS die Empfängerbank keine Echtzeitüberweisung annimmt, DANN SOLL das System das vor der Bestätigung sagen und eine normale SEPA-Überweisung anbieten.
6. FALLS dieselbe Zahlung doppelt abgeschickt wird (z. B. Doppeltipp, Netzabbruch), DANN SOLL das System sie genau einmal ausführen.

### REQ-008: Empfängerprüfung
Status: draft

Vor der Bestätigung prüft das System, ob Name und IBAN zusammenpassen.

Akzeptanzkriterien:
1. WENN Name und IBAN übereinstimmen, DANN SOLL das System das sichtbar bestätigen.
2. FALLS der Name nur ähnlich ist oder nicht passt, DANN SOLL das System den Namen laut Bank anzeigen und eine ausdrückliche Bestätigung verlangen.
3. FALLS die Prüfung nicht möglich ist, DANN SOLL das System darauf hinweisen, bevor der Nutzer bestätigt.

### REQ-009: Bestätigung mit starker Authentifizierung
Status: draft

Akzeptanzkriterien:
1. Das System SOLL jede Zahlung erst nach starker Kundenauthentifizierung bei der Bank des Nutzers ausführen.
2. FALLS die Authentifizierung abgebrochen wird oder fehlschlägt, DANN SOLL das System keine Zahlung auslösen und das klar anzeigen.
3. [KLÄREN: Eigenes Tageslimit in Digiro zusätzlich zum Limit der Bank? Vorschlag: 1.000 € pro Tag in der ersten Version.]

## Nicht Teil dieses Features
Senden an Telefonnummer oder Kontakt ohne IBAN, Daueraufträge, Auslandszahlungen außerhalb SEPA, Rückbuchung.

## Offene Fragen
- [KLÄREN: Senden an Telefonnummer/Kontakt braucht ein Verzeichnis IBAN ↔ Nummer. Gehört das in die erste Version?]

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
