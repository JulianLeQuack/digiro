# BUG-1: Spec-Check warnt bei erwähntem `[KLÄREN` in Inline-Code

Status: fixed
Betrifft: keine REQ-ID (Werkzeug `make spec-check`, Regeln aus specs/README.md)
Gemeldet: 2026-12-11, Projekt-Chat (Arbeit an REQ-001)

## Reproduktion
1. Eine Spec nach `specs/_templates/spec.md` anlegen, ein Requirement auf `Status: approved` setzen.
2. Die Prüfliste aus der Vorlage unverändert lassen (`- [ ] Keine `[KLÄREN: …]` mehr offen`).
3. `make spec-check` ausführen.
Umgebung: Python 3, Stand main 43e43b5.

## Ist-Verhalten (Fehler)
WENN eine Spec mit freigegebenen Requirements `[KLÄREN` nur in Inline-Code erwähnt (Prüfliste, Abschnitt "Offene Fragen" der Vorlage), DANN meldet der Check "offene [KLÄREN] außerhalb der Requirements". Jede freigegebene Spec nach Vorlage löst die Warnung aus.

## Soll-Verhalten
WENN `[KLÄREN` nur innerhalb von Inline-Code (zwischen Backticks) steht, DANN SOLL der Spec-Check das als Erwähnung des Markers werten und weder warnen noch einen Fehler melden.

## Unverändertes Verhalten
WENN eine Spec mit freigegebenen Requirements außerhalb der Requirements ein offenes `[KLÄREN: …]` als normalen Text enthält, DANN SOLL der Check WEITERHIN warnen.
WENN ein Requirement mit Status `approved` oder `active` ein offenes `[KLÄREN: …]` als normalen Text enthält, DANN SOLL der Check WEITERHIN einen Fehler melden, auch wenn in derselben Zeile zusätzlich Inline-Code steht.

## Ursache
`scripts/check_specs.py` sucht mit `CLARIFY in line` nach der reinen Zeichenkette `[KLÄREN` in jeder Zeile. Es unterscheidet nicht zwischen einem offenen Marker und seiner Erwähnung als Inline-Code, die die Vorlage selbst in Prüfliste und "Offene Fragen" verwendet.

## Spec-Lücke
Ja: specs/README.md legte nicht fest, dass `[KLÄREN` in Inline-Code nur eine Erwähnung ist. Ergänzt im Abschnitt zu `make spec-check`.
