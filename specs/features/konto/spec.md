# Feature: Konto und Anmeldung

## Ziel
Nutzer legen ein Digiro-Konto an und kommen danach schnell und sicher wieder hinein, ohne bei jedem Öffnen ein Passwort zu tippen. Ein verlorenes Gerät darf niemandem Zugriff auf das Konto geben.

## Nutzergeschichten
- Als neue Nutzerin möchte ich mich mit E-Mail und Telefonnummer registrieren, damit ich Digiro nutzen kann.
- Als Nutzer möchte ich die App per Fingerabdruck oder Gesichtserkennung entsperren, damit ich schnell zahlen kann.
- Als Nutzer möchte ich ein verlorenes Gerät sperren, damit niemand damit zahlt.

## Requirements

### REQ-001: Registrierung
Status: draft

Eine Person legt mit E-Mail-Adresse und Mobilnummer ein Konto an und bestätigt beide.

Akzeptanzkriterien:
1. WENN eine Person eine gültige E-Mail-Adresse und Mobilnummer eingibt und den Nutzungsbedingungen zustimmt, DANN SOLL das System einen Bestätigungscode an beide senden.
2. WENN beide Codes korrekt eingegeben wurden, DANN SOLL das System das Konto anlegen und das Gerät an das Konto binden.
3. FALLS die E-Mail-Adresse oder Mobilnummer ungültig ist, DANN SOLL das System das betroffene Feld markieren und die Registrierung nicht fortsetzen.
4. FALLS ein Code fünfmal falsch eingegeben wurde oder älter als 10 Minuten ist, DANN SOLL das System ihn verwerfen und einen neuen anbieten.
5. FALLS die E-Mail-Adresse schon zu einem Konto gehört, DANN SOLL das System nicht verraten, dass es das Konto gibt, und stattdessen eine Anmelde-Mail an diese Adresse senden.

### REQ-002: Entsperren auf dem gebundenen Gerät
Status: draft

Auf einem gebundenen Gerät wird die App mit Biometrie oder einer App-PIN entsperrt.

Akzeptanzkriterien:
1. WENN die App auf einem gebundenen Gerät geöffnet wird, DANN SOLL das System Biometrie oder App-PIN verlangen, bevor Kontodaten sichtbar sind.
2. SOLANGE die App länger als 5 Minuten im Hintergrund war, SOLL das System beim Zurückkehren erneut entsperren lassen.
3. FALLS die App-PIN fünfmal falsch eingegeben wurde, DANN SOLL das System das Gerät sperren und eine erneute Bestätigung per E-Mail und SMS verlangen.
4. FALLS das Gerät keine Biometrie anbietet oder sie abgelehnt wird, DANN SOLL das System die App-PIN anbieten.

### REQ-003: Gerät sperren und abmelden
Status: draft

Nutzer können ein Gerät abmelden, auch von einem anderen Gerät oder über den Support-Weg.

Akzeptanzkriterien:
1. WENN ein Nutzer ein Gerät in der Geräteliste sperrt, DANN SOLL das System alle Sitzungen dieses Geräts sofort ungültig machen.
2. FALLS ein gesperrtes Gerät eine Aktion versucht, DANN SOLL das System sie ablehnen und zur Anmeldeseite führen.
3. [KLÄREN: Wie sperrt jemand sein Konto, der kein zweites Gerät hat? Vorschlag: Sperr-Link per E-Mail.]

## Nicht Teil dieses Features
Identitätsprüfung (KYC) mit Ausweis, Konten für Firmen, Anmeldung mit Google oder Apple.

## Offene Fragen
- [KLÄREN: Ist für die erste Version eine Identitätsprüfung nötig, oder reicht sie über die verknüpfte Bank (Kontoinhaber-Abgleich)?]
- [KLÄREN: Mindestalter? Vorschlag: 18 Jahre.]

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
