# Feature: Qualitätsanforderungen

## Ziel
Digiro ist vertrauenswürdig: Es schützt Daten, sichert jede Zahlung ab, ist für alle bedienbar und nachvollziehbar quelloffen.

## Requirements

### REQ-014: Datensparsamkeit und Löschung (DSGVO)
Status: draft

Akzeptanzkriterien:
1. Das System SOLL nur die Daten speichern, die für Konto, Zahlungen und gesetzliche Aufbewahrungspflichten nötig sind.
2. WENN ein Nutzer sein Konto löscht, DANN SOLL das System alle personenbezogenen Daten löschen, außer denen mit gesetzlicher Aufbewahrungspflicht, und diese bis Fristende sperren.
3. WENN ein Nutzer eine Auskunft anfordert, DANN SOLL das System alle gespeicherten Daten zu ihm maschinenlesbar bereitstellen.
4. Das System SOLL personenbezogene Daten nur in der EU verarbeiten.

### REQ-015: Kein Tracking
Status: draft

Akzeptanzkriterien:
1. Das System SOLL keine Analyse-, Werbe- oder Tracking-Dienste Dritter einbinden.
2. FALLS eine Abhängigkeit Daten an Dritte sendet, die nicht für eine Zahlung nötig sind, DANN SOLL sie nicht aufgenommen werden.

### REQ-016: Sichere Speicherung auf dem Gerät
Status: draft

Akzeptanzkriterien:
1. Das System SOLL Zugangsdaten und Tokens nur im geschützten Speicher des Betriebssystems ablegen.
2. Das System SOLL keine IBANs, Beträge oder Tokens in Logs schreiben.
3. FALLS das Gerät gerootet oder gejailbreakt erkannt wird, DANN SOLL das System warnen.

### REQ-017: Barrierefreiheit
Status: draft
Verifikation: manual

Akzeptanzkriterien:
1. Das System SOLL alle Bedienelemente mit Screenreader (TalkBack, VoiceOver) bedienbar machen.
2. Das System SOLL bei 200 % Schriftgröße ohne abgeschnittene Inhalte nutzbar bleiben.
3. Das System SOLL für Text einen Kontrast von mindestens 4,5:1 einhalten.

### REQ-018: Sprache
Status: draft

Akzeptanzkriterien:
1. Das System SOLL Deutsch und Englisch anbieten und der Gerätesprache folgen.
2. FALLS die Gerätesprache nicht unterstützt wird, DANN SOLL das System Englisch verwenden.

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
