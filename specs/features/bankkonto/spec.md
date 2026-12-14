# Feature: Bankkonto verknüpfen

## Ziel
Nutzer verbinden ihr bestehendes Girokonto mit Digiro, damit Zahlungen direkt von diesem Konto laufen und sie vor dem Zahlen ihren Kontostand sehen. Digiro verwahrt kein Geld der Nutzer. Der Abgleich des Kontoinhabers mit dem Namen im Digiro-Konto ist zugleich der Identitätsnachweis aus REQ-001 (Festlegung F1 in `features/konto/spec.md`).

Woran man den Erfolg merkt:
- Eine Person verknüpft ihr Girokonto ohne Hilfe des Supports.
- Kein Konto wird verknüpft, dessen Inhaber nicht zum Namen im Digiro-Konto passt.
- Nach dem Öffnen des verknüpften Kontos erscheint innerhalb der Wartezeit aus REQ-005 entweder ein aktueller Kontostand oder ein als veraltet markierter mit Zeitpunkt, nie ein erfundener Betrag.
- Nach dem Lösen liegen bei Digiro keine Daten des Kontos mehr vor, und die Zustimmung bei der Bank ist widerrufen.

Begriffe:
- **Zustimmung**: die Erlaubnis zum Kontozugriff, die der Nutzer bei seiner Bank für Digiro erteilt. Sie läuft nach einer von der Bank bestimmten Zeit ab und kann bei der Bank oder in Digiro widerrufen werden.
- **Unterstützte Bank**: eine Bank, bei der Digiro über den Anbieter sowohl den Kontostand abfragen als auch Zahlungen auslösen kann.
- **Geeignetes Girokonto**: ein Girokonto einer Privatperson in Euro, von dem Zahlungen ausgelöst werden können. Spar-, Tagesgeld-, Kredit-, Kreditkarten- und Depotkonten sind nicht geeignet.
- **Verknüpfungsversuch**: der Vorgang von der Wahl der Bank bis zur Verknüpfung oder zu ihrem Scheitern.
- **Verknüpftes Konto**: das eine geeignete Girokonto, das einem Digiro-Konto zugeordnet ist.
- **Namensabgleich**: der Vergleich des Kontoinhabers laut Bank mit Vor- und Nachnamen des Digiro-Kontos nach den Regeln in REQ-004.

## Nutzergeschichten
- Als Nutzer möchte ich mein Girokonto verknüpfen, damit ich aus der App bezahlen kann.
- Als Nutzer möchte ich meinen Kontostand sehen, bevor ich zahle.
- Als Nutzer möchte ich die Verknüpfung jederzeit wieder lösen, damit Digiro danach keinen Zugriff mehr auf mein Konto hat.

## Requirements

### REQ-004: Konto über die eigene Bank verknüpfen
Status: draft
Verifikation: manual

Der Nutzer sucht seine Bank, wird zur Bank weitergeleitet, erteilt dort die Zustimmung zum Kontozugriff und wählt ein geeignetes Girokonto. Digiro verknüpft das Konto nur, wenn der Kontoinhaber zum Namen im Digiro-Konto passt. Pro Digiro-Konto gibt es höchstens ein verknüpftes Konto.

Annahme: Ein verknüpftes Konto pro Nutzer in der ersten Version (`product.md`); wer das Konto wechseln will, löst zuerst die Verknüpfung (REQ-006).

Annahme: Die Verknüpfung gehört zum Digiro-Konto, nicht zum Gerät, und bleibt deshalb bei Abmelden, Gerätesperre und Anmeldung auf einem neuen Gerät bestehen.

Annahme: Die Suche nach der Bank geht über den Namen der Bank oder ihre Bankleitzahl.

Akzeptanzkriterien:

Bank wählen
1. WENN ein Nutzer ohne verknüpftes Konto nach dem Namen oder der Bankleitzahl seiner Bank sucht, DANN SOLL das System die passenden unterstützten Banken anzeigen.
2. Das System SOLL nur Banken in Deutschland zur Auswahl anbieten. [KLÄREN: B6 Nur Banken in Deutschland in der ersten Version?]
3. FALLS die Suche keine unterstützte Bank findet, DANN SOLL das System mitteilen, dass die gesuchte Bank nicht unterstützt wird, und keine Weiterleitung anbieten.
4. FALLS dem System vor dem Weiterleiten bekannt ist, dass die gewählte Bank gerade nicht erreichbar ist, DANN SOLL das System das mitteilen und nicht weiterleiten.
5. FALLS keine Verbindung besteht oder der Digiro-Dienst nicht antwortet, DANN SOLL das System das verständlich melden, nicht weiterleiten und einen erneuten Versuch anbieten.
6. SOLANGE ein Konto verknüpft ist, SOLL das System keinen neuen Verknüpfungsversuch beginnen lassen und auf das Lösen der Verknüpfung (REQ-006) verweisen.

Zustimmung bei der Bank
7. WENN der Nutzer eine unterstützte Bank wählt, DANN SOLL das System ihn zur Zustimmung zum Kontozugriff an diese Bank weiterleiten.
8. WENN der Nutzer nach der Weiterleitung in die App zurückkehrt, DANN SOLL das System nach dem Entsperren (REQ-002) das Ergebnis des Verknüpfungsversuchs anzeigen.
9. WENN die Zustimmung mehrere geeignete Girokonten umfasst, DANN SOLL das System den Nutzer genau eines davon auswählen lassen.
10. WENN der Nutzer ein geeignetes Girokonto gewählt hat oder die Zustimmung genau eines umfasst und der Namensabgleich passt, DANN SOLL das System das Konto verknüpfen und IBAN, Kontoinhaber und Namen der Bank anzeigen.
11. FALLS die Zustimmung kein geeignetes Girokonto umfasst, DANN SOLL das System nichts verknüpfen, die Zustimmung widerrufen und mitteilen, dass kein passendes Girokonto gefunden wurde.
12. FALLS der Nutzer die Zustimmung bei der Bank abbricht oder die Bank sie ablehnt, DANN SOLL das System nichts verknüpfen, den Grund verständlich anzeigen und einen neuen Versuch anbieten.
13. FALLS die Bank während der Zustimmung nicht erreichbar ist oder einen Fehler meldet, DANN SOLL das System nichts verknüpfen, mitteilen, dass die Bank gerade nicht erreichbar ist, und einen neuen Versuch anbieten.
14. FALLS der Nutzer in die App zurückkehrt, ohne dass die Zustimmung abgeschlossen ist, DANN SOLL das System anzeigen, dass das Konto nicht verknüpft wurde, und einen neuen Versuch anbieten.
15. FALLS ein Verknüpfungsversuch nicht innerhalb von 15 Minuten nach dem Weiterleiten abgeschlossen ist, DANN SOLL das System ihn verwerfen, nichts verknüpfen und eine bis dahin erteilte Zustimmung widerrufen. [KLÄREN: B7 Ist 15 Minuten die richtige Frist?]
16. FALLS nach erteilter Zustimmung die Kontodaten bei der Bank nicht abgerufen werden können, DANN SOLL das System nichts verknüpfen, die Zustimmung widerrufen, den Fehler verständlich melden und einen neuen Versuch anbieten.
17. FALLS das Gerät, auf dem der Verknüpfungsversuch begonnen wurde, vor dessen Abschluss gesperrt oder abgemeldet wird, DANN SOLL das System den Versuch verwerfen, nichts verknüpfen und die Zustimmung widerrufen.
18. Das System SOLL von Konten, die nicht verknüpft wurden, weder IBAN noch Kontoinhaber noch Kontostand aufbewahren.

Namensabgleich [KLÄREN: B1 Gelten die Regeln in den Kriterien 19 bis 22 so?]
19. WENN alle Namensteile aus Vor- und Nachnamen des Digiro-Kontos im Kontoinhaber vorkommen, DANN SOLL das System den Namen als passend werten, auch wenn der Kontoinhaber weitere Vornamen, akademische Grade oder die Reihenfolge „Nachname, Vorname“ enthält.
20. Das System SOLL beim Namensabgleich Groß- und Kleinschreibung, Akzente sowie die Schreibweisen ä/ae, ö/oe, ü/ue und ß/ss als gleich werten.
21. Das System SOLL beim Namensabgleich Bindestriche, Apostrophe und mehrere Leerzeichen als Trennung zwischen Namensteilen werten.
22. FALLS ein Namensteil des Digiro-Kontos im Kontoinhaber fehlt oder nur ähnlich ist (Tippfehler, Kurzform, anderer Nachname), DANN SOLL das System den Namen als nicht passend werten.
23. WO das Konto mehrere Inhaber hat, SOLL das System den Namen als passend werten, wenn er nach den Kriterien 19 bis 22 zu einem der Inhaber passt. [KLÄREN: B2 Gemeinschaftskonten zulassen?]
24. FALLS der Namensabgleich nicht passt, DANN SOLL das System nichts verknüpfen, die Zustimmung widerrufen und mitteilen, dass der Kontoinhaber nicht zum Namen im Digiro-Konto passt. [KLÄREN: B3 Was wird angezeigt, und wie kommt der Nutzer weiter?]
25. FALLS die Bank keinen Kontoinhaber nennt, DANN SOLL das System das wie einen nicht passenden Namen behandeln.
26. FALLS ein Digiro-Konto innerhalb von 24 Stunden dreimal am Namensabgleich gescheitert ist, DANN SOLL das System für 24 Stunden keinen neuen Verknüpfungsversuch zulassen und anzeigen, ab wann es wieder möglich ist. [KLÄREN: B4 Braucht es diese Grenze?]

Gleichzeitigkeit und Eindeutigkeit
27. WENN ein Nutzer einen neuen Verknüpfungsversuch beginnt, DANN SOLL das System einen noch offenen früheren Versuch desselben Digiro-Kontos verwerfen.
28. FALLS zwei Verknüpfungsversuche desselben Digiro-Kontos gleichzeitig abgeschlossen werden, DANN SOLL das System höchstens ein Konto verknüpfen und für den anderen Versuch nichts verknüpfen und die Zustimmung widerrufen.
29. FALLS die IBAN schon mit einem anderen Digiro-Konto verknüpft ist, DANN SOLL das System nichts verknüpfen, die Zustimmung widerrufen und mitteilen, dass dieses Konto nicht verknüpft werden kann, ohne etwas über das andere Digiro-Konto preiszugeben. [KLÄREN: B5 Eine IBAN höchstens bei einem Digiro-Konto?]
30. FALLS zwei Digiro-Konten dieselbe IBAN gleichzeitig verknüpfen, DANN SOLL das System sie höchstens mit einem davon verknüpfen. [KLÄREN: B5]

Dauer der Verknüpfung
31. Das System SOLL ein verknüpftes Konto beim Abmelden, bei einer Gerätesperre (REQ-003) und bei der Anmeldung auf einem neuen Gerät (REQ-019) verknüpft lassen.

Hinweis: Die Weiterleitung zur Bank und die Rückkehr in die App (Kriterien 7, 8, 12 und 14) werden manuell auf einem Gerät geprüft; das setzt einen Testzugang beim Anbieter voraus. Alle übrigen Kriterien werden automatisch geprüft.

### REQ-005: Kontostand anzeigen
Status: draft

Der Nutzer sieht den Kontostand seines verknüpften Kontos mit dem Zeitpunkt der Abfrage. Ist die Bank nicht erreichbar, sieht er den letzten bekannten Kontostand deutlich als veraltet markiert. Läuft die Zustimmung ab, erneuert er sie bei seiner Bank.

Annahme: Digiro fragt den Kontostand nur ab, wenn der Nutzer das Konto öffnet oder die Anzeige aktualisiert, nie im Hintergrund.

Akzeptanzkriterien:

Anzeige
1. WENN ein Nutzer sein verknüpftes Konto öffnet, DANN SOLL das System den Kontostand bei der Bank abfragen und mit Datum und Uhrzeit der Abfrage anzeigen. [KLÄREN: B8 Welcher Betrag wird angezeigt?]
2. WENN der Nutzer die Anzeige aktualisiert, DANN SOLL das System den Kontostand erneut bei der Bank abfragen.
3. FALLS die letzte erfolgreiche Abfrage weniger als 60 Sekunden zurückliegt, DANN SOLL das System deren Kontostand ohne neue Abfrage anzeigen. [KLÄREN: B10 Mindestabstand zwischen Abfragen?]
4. Das System SOLL den Kontostand auf den Cent genau mit Währung so anzeigen, wie die Bank ihn meldet.
5. FALLS der Kontostand negativ ist, DANN SOLL das System ihn mit Minuszeichen anzeigen und für Screenreader als negativen Betrag vorlesen.
6. FALLS zwei Abfragen gleichzeitig laufen, DANN SOLL das System den Kontostand mit dem jüngsten Abfragezeitpunkt anzeigen und nie einen älteren über einen neueren legen.

Bank oder Dienst nicht erreichbar
7. FALLS die Bank nicht erreichbar ist, einen Fehler meldet oder nicht innerhalb von 10 Sekunden antwortet, DANN SOLL das System den letzten bekannten Kontostand mit seinem Abfragezeitpunkt als veraltet markiert anzeigen. [KLÄREN: B9 Ist 10 Sekunden die richtige Wartezeit?]
8. FALLS keine Verbindung besteht oder der Digiro-Dienst nicht antwortet, DANN SOLL das System den zuletzt geladenen Kontostand als veraltet markiert mit dem Hinweis aus REQ-002 (Kriterien 12 und 14) anzeigen.
9. FALLS noch kein Kontostand bekannt ist und keiner abgefragt werden kann, DANN SOLL das System statt eines Betrags mitteilen, dass der Kontostand gerade nicht verfügbar ist, und einen erneuten Versuch anbieten.
10. FALLS die Bank meldet, dass das verknüpfte Konto nicht mehr besteht, DANN SOLL das System das mitteilen und das Lösen der Verknüpfung (REQ-006) anbieten.

Zustimmung abgelaufen oder widerrufen
11. FALLS die Zustimmung abgelaufen ist oder bei der Bank widerrufen wurde, DANN SOLL das System zur erneuten Zustimmung bei der Bank auffordern und bis dahin den letzten bekannten Kontostand als veraltet markiert anzeigen.
12. WENN der Nutzer die Zustimmung erneut erteilt hat und sie das verknüpfte Konto umfasst, DANN SOLL das System die Verknüpfung mit demselben Konto fortführen und den Kontostand neu abfragen.
13. FALLS die erneute Zustimmung das verknüpfte Konto nicht umfasst, DANN SOLL das System die bisherige Verknüpfung unverändert lassen, die neue Zustimmung widerrufen und mitteilen, dass ein anderes Konto erst nach dem Lösen der Verknüpfung (REQ-006) verknüpft werden kann.
14. FALLS die erneute Zustimmung abgebrochen wird, fehlschlägt oder nicht innerhalb der Frist aus REQ-004 (Kriterium 15) abgeschlossen ist, DANN SOLL das System so reagieren wie in REQ-004 (Kriterien 12 bis 15) und die bisherige Verknüpfung unverändert lassen.

### REQ-006: Verknüpfung lösen
Status: draft

Der Nutzer löst die Verknüpfung jederzeit in der App. Digiro widerruft dann die Zustimmung bei der Bank und löscht die Daten des Kontos. Danach kann der Nutzer ein Konto neu verknüpfen.

Akzeptanzkriterien:
1. WENN ein Nutzer wählt, die Verknüpfung zu lösen, DANN SOLL das System vorher eine Bestätigung verlangen und dabei sagen, dass danach weder Zahlungen noch die Anzeige des Kontostands möglich sind.
2. WENN der Nutzer das Lösen bestätigt, DANN SOLL das System die Zustimmung beim Anbieter widerrufen und anzeigen, dass kein Konto mehr verknüpft ist.
3. WENN die Verknüpfung gelöst ist, DANN SOLL das System IBAN, Kontoinhaber, Namen der Bank und Kontostand des Kontos auf dem Gerät und im Digiro-Dienst löschen. [KLÄREN: B13 Muss etwas aufbewahrt werden?]
4. WENN die Verknüpfung gelöst ist, DANN SOLL das System eine neue Verknüpfung nach REQ-004 anbieten.
5. FALLS der Widerruf beim Anbieter fehlschlägt, DANN SOLL das System die Verknüpfung trotzdem lösen, die Daten nach Kriterium 3 löschen und den Widerruf wiederholen, bis er gelingt oder 7 Tage vergangen sind. [KLÄREN: B14 Wie lange wiederholen, und erfährt der Nutzer davon?]
6. FALLS der Widerruf nach 7 Tagen nicht gelungen ist, DANN SOLL das System den Fehler für den Betrieb festhalten. [KLÄREN: B14]
7. FALLS keine Verbindung besteht oder der Digiro-Dienst nicht antwortet, DANN SOLL das System das melden, die Verknüpfung bestehen lassen und das Lösen nicht als erledigt anzeigen.
8. FALLS das Lösen wiederholt ausgelöst wird (zum Beispiel durch doppeltes Tippen oder einen erneuten Versuch nach einem Verbindungsabbruch), DANN SOLL das System die Verknüpfung genau einmal lösen und jedes Mal dasselbe Ergebnis anzeigen.
9. FALLS während des Lösens eine Abfrage des Kontostands oder eine erneute Zustimmung läuft, DANN SOLL das System deren Ergebnis verwerfen und nichts davon speichern oder anzeigen.
10. FALLS beim Lösen eine Zahlung begonnen, aber von der Bank noch nicht angenommen ist, DANN SOLL das System sie abbrechen und nicht mehr auslösen. [KLÄREN: B12 Umgang mit offenen Zahlungen und Zahlungsanforderungen beim Lösen?]

## Nicht Teil dieses Features
- Mehrere verknüpfte Konten gleichzeitig; Kontowechsel ohne vorheriges Lösen.
- Kreditkarten, Spar-, Tagesgeld-, Kredit- und Depotkonten, Konten in anderen Währungen als Euro, Firmenkonten.
- Banken, die der Anbieter nicht unterstützt.
- Anzeige von Kontoumsätzen der Bank; der Zahlungsverlauf von Digiro ist Feature 5 (`features/verlauf/spec.md`).
- Abfrage des Kontostands im Hintergrund und Benachrichtigungen zum Kontostand.
- Erinnerung vor Ablauf der Zustimmung; Digiro fordert erst beim Öffnen des Kontos zur Erneuerung auf (REQ-005, Kriterium 11).
- Änderung von Vor- oder Nachnamen im Digiro-Konto (siehe B3).
- Konto löschen: REQ-014 (`features/quality/spec.md`) muss das Lösen nach REQ-006 einschließen; das wird dort festgelegt.

## Offene Fragen
- B1 [KLÄREN: Gelten die Regeln des Namensabgleichs in REQ-004, Kriterien 19 bis 22?]
- B2 [KLÄREN: Dürfen Gemeinschaftskonten verknüpft werden, wenn der Name zu einem der Inhaber passt (REQ-004, Kriterium 23)?]
- B3 [KLÄREN: Was zeigt das System bei nicht passendem Namen, und wie kommt der Nutzer weiter, obwohl er seinen Namen in Digiro nicht selbst ändern kann (REQ-004, Kriterium 24)?]
- B4 [KLÄREN: Braucht es eine Grenze für gescheiterte Namensabgleiche (REQ-004, Kriterium 26)?]
- B5 [KLÄREN: Darf eine IBAN höchstens mit einem Digiro-Konto verknüpft sein (REQ-004, Kriterien 29 und 30)?]
- B6 [KLÄREN: Nur Banken in Deutschland in der ersten Version (REQ-004, Kriterium 2)?]
- B7 [KLÄREN: Frist für den Verknüpfungsversuch nach dem Weiterleiten: 15 Minuten (REQ-004, Kriterium 15)?]
- B8 [KLÄREN: Welcher Betrag wird als Kontostand angezeigt: der gebuchte Kontostand oder der verfügbare Betrag einschließlich Dispositionskredit (REQ-005, Kriterium 1)?]
- B9 [KLÄREN: Wartezeit auf die Bank beim Kontostand: 10 Sekunden (REQ-005, Kriterium 7)?]
- B10 [KLÄREN: Mindestabstand zwischen zwei Abfragen des Kontostands: 60 Sekunden (REQ-005, Kriterium 3)?]
- B11 [KLÄREN: Soll der Demo-Modus (REQ-020) das Verknüpfen, den Kontostand und das Lösen mit Beispieldaten nachspielen, und wenn ja, als eigenes Requirement in dieser Spec?]
- B12 [KLÄREN: Was passiert beim Lösen mit begonnenen, noch nicht ausgeführten Zahlungen und mit offenen Zahlungsanforderungen (REQ-006, Kriterium 10)?]
- B13 [KLÄREN: Muss nach dem Lösen etwas über das Konto aufbewahrt werden, etwa für gesetzliche Pflichten oder als Nachweis des Namensabgleichs (REQ-006, Kriterium 3)?]
- B14 [KLÄREN: Wie lange wird ein fehlgeschlagener Widerruf wiederholt, und erfährt der Nutzer davon (REQ-006, Kriterien 5 und 6)?]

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
| 2026-12-14 | Geschärft: Begriffe, Erfolgskriterien, Fehlerfälle (Bank nicht erreichbar, Abbruch, Frist, bestehende Verknüpfung, Gleichzeitigkeit, Namensabgleich, Aktualität des Kontostands, erneute Zustimmung, Löschen nach dem Lösen); offene Fragen B1 bis B14 | REQ-004, REQ-005, REQ-006 | – |
