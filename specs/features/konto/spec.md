# Feature: Konto und Anmeldung

## Ziel
Nutzer legen ein Digiro-Konto an und kommen danach schnell und sicher wieder hinein, ohne bei jedem Öffnen ein Passwort zu tippen. Ein verlorenes Gerät darf niemandem Zugriff auf das Konto geben.

Woran man den Erfolg merkt:
- Eine Person schließt die Registrierung ohne Hilfe des Supports ab.
- Entsperren ist ein einziger Schritt (Biometrie oder App-PIN), sodass das Ziel aus `product.md` (Überweisung in unter 30 Sekunden ab Öffnen der App) erreichbar bleibt.
- Nach einer Sperre führt das gesperrte Gerät keine einzige Aktion mehr aus und zeigt keine Kontodaten mehr.

Begriffe:
- **Gebundenes Gerät**: das eine Gerät, an das ein Konto gebunden ist, nachdem sich eine Person dort mit bestätigter E-Mail-Adresse und Mobilnummer registriert oder angemeldet hat.
- **Kontodaten**: alle Daten des Digiro-Kontos und des verknüpften Bankkontos, die die App anzeigt.
- **Empfänger**: eine E-Mail-Adresse oder eine Mobilnummer, an die das System eine Nachricht sendet.
- **Sperr-Link**: ein Link in einer E-Mail, mit dem das gebundene Gerät eines Kontos gesperrt wird.

## Nutzergeschichten
- Als neue Nutzerin möchte ich mich mit E-Mail und Telefonnummer registrieren, damit ich Digiro nutzen kann.
- Als Nutzer möchte ich die App per Fingerabdruck oder Gesichtserkennung entsperren, damit ich schnell zahlen kann.
- Als Nutzer möchte ich mich auf einem neuen Gerät anmelden, damit ich Digiro nach einem Gerätewechsel weiter nutzen kann.
- Als Nutzer möchte ich ein verlorenes Gerät sperren, auch ohne ein zweites Gerät, damit niemand damit zahlt.

## Requirements

### REQ-001: Registrierung
Status: active

Eine Person ab 18 Jahren legt mit Vor- und Nachnamen, E-Mail-Adresse und Mobilnummer ein Konto an, bestätigt E-Mail-Adresse und Mobilnummer mit je einem Code und legt eine sechsstellige App-PIN fest. Danach ist das Gerät an das Konto gebunden. Eine Identitätsprüfung mit Ausweis gibt es nicht; als Identitätsnachweis dient der Abgleich des Namens mit dem Kontoinhaber beim Verknüpfen des Bankkontos (REQ-004).

Annahme: Der Abgleich mit dem Kontoinhaber genügt rechtlich als Identitätsnachweis. Das wird mit der rechtlichen Prüfung vor dem Livegang bestätigt (siehe `product.md`).

Akzeptanzkriterien:
1. WENN eine Person Vor- und Nachnamen, eine gültige E-Mail-Adresse und eine gültige Mobilnummer eingibt, bestätigt, dass sie mindestens 18 Jahre alt ist, und den Nutzungsbedingungen und dem Datenschutzhinweis zustimmt, DANN SOLL das System je einen Bestätigungscode an die E-Mail-Adresse und an die Mobilnummer senden.
2. Das System SOLL Vor- und Nachnamen so erfragen, wie sie beim Girokonto der Person hinterlegt sind.
3. Das System SOLL in Vor- und Nachnamen Umlaute, Akzente, Bindestriche, Apostrophe und Leerzeichen annehmen.
4. Das System SOLL jede E-Mail-Adresse und jede Mobilnummer höchstens einem Konto zuordnen.
5. WENN beide Codes korrekt eingegeben wurden, DANN SOLL das System die Person eine App-PIN festlegen lassen.
6. WENN die Person eine App-PIN festgelegt hat, DANN SOLL das System sie diese ein zweites Mal eingeben lassen.
7. WENN beide Eingaben der App-PIN übereinstimmen, DANN SOLL das System das Konto anlegen und das Gerät an das Konto binden.
8. FALLS die E-Mail-Adresse oder Mobilnummer ungültig ist, DANN SOLL das System das betroffene Feld markieren, den Grund nennen und keinen Code senden.
9. FALLS die Mobilnummer keine deutsche Mobilfunknummer ist, DANN SOLL das System das Feld markieren, den Grund nennen und keinen Code senden.
10. FALLS Vor- oder Nachname leer ist oder nur aus Leerzeichen besteht, DANN SOLL das System das Feld markieren und die Registrierung nicht fortsetzen.
11. FALLS die Person nicht bestätigt, dass sie mindestens 18 Jahre alt ist, DANN SOLL das System die Registrierung nicht fortsetzen.
12. FALLS die Person den Nutzungsbedingungen oder dem Datenschutzhinweis nicht zustimmt, DANN SOLL das System die Registrierung nicht fortsetzen.
13. FALLS ein Code falsch eingegeben wird, DANN SOLL das System ihn ablehnen und die Zahl der verbleibenden Versuche anzeigen.
14. FALLS ein Code fünfmal falsch eingegeben wurde, DANN SOLL das System ihn ungültig machen und anbieten, einen neuen anzufordern.
15. FALLS ein Code älter als 10 Minuten ist, DANN SOLL das System ihn ablehnen und anbieten, einen neuen anzufordern.
16. WENN die Person einen neuen Code anfordert, DANN SOLL das System den bisherigen Code für denselben Empfänger ungültig machen.
17. FALLS ein neuer Code früher als 60 Sekunden nach dem letzten Code an denselben Empfänger angefordert wird, DANN SOLL das System keinen Code senden und die verbleibende Wartezeit anzeigen.
18. FALLS an einen Empfänger in den letzten 60 Minuten schon 5 Nachrichten mit Code oder Anmelde-Hinweis gesendet wurden, DANN SOLL das System keine weitere senden und anzeigen, ab wann es wieder möglich ist.
19. FALLS die App-PIN nicht aus genau 6 Ziffern besteht, DANN SOLL das System sie ablehnen und die Regel nennen.
20. FALLS die App-PIN aus sechs gleichen Ziffern besteht (z. B. 111111), DANN SOLL das System sie ablehnen und die Regel nennen.
21. FALLS die App-PIN eine lückenlos auf- oder absteigende Ziffernfolge ist (z. B. 123456, 654321), DANN SOLL das System sie ablehnen und die Regel nennen.
22. FALLS die zweite Eingabe der App-PIN von der ersten abweicht, DANN SOLL das System beide verwerfen und die App-PIN neu festlegen lassen.
23. FALLS die E-Mail-Adresse schon zu einem Konto gehört, DANN SOLL das System sich gegenüber der Person genauso verhalten wie bei einer neuen Adresse und statt eines Codes einen Anmelde-Hinweis auf REQ-019 an diese Adresse senden.
24. FALLS die Mobilnummer schon zu einem anderen Konto gehört, DANN SOLL das System das erst nach korrekter Eingabe des SMS-Codes mitteilen, kein Konto anlegen und auf die Anmeldung (REQ-019) verweisen.
25. FALLS dieselbe E-Mail-Adresse oder Mobilnummer gleichzeitig in zwei Registrierungen bestätigt wird, DANN SOLL das System höchstens ein Konto anlegen.
26. FALLS keine Verbindung besteht oder ein Code nicht versendet werden kann, DANN SOLL das System das verständlich melden, die Eingaben erhalten und einen erneuten Versuch anbieten.
27. FALLS eine Registrierung nicht innerhalb von 24 Stunden abgeschlossen wird, DANN SOLL das System die bis dahin erhobenen Angaben löschen.
28. FALLS Vor- oder Nachname länger als 100 Zeichen ist oder andere Zeichen als Buchstaben, Akzente, Bindestriche, Apostrophe und Leerzeichen enthält, DANN SOLL das System das Feld markieren, den Grund nennen und keinen Code senden.
29. WENN das System ein Konto anlegt, DANN SOLL es Zeitpunkt und Version der Nutzungsbedingungen und des Datenschutzhinweises speichern, denen die Person zugestimmt hat.
30. FALLS die Fassung der Nutzungsbedingungen oder des Datenschutzhinweises, der die Person zugestimmt hat, vor dem Anlegen des Kontos nicht mehr die aktuelle ist, DANN SOLL das System die aktuelle Fassung anzeigen, die Zustimmung dazu erneut verlangen und das Konto erst danach anlegen.
31. FALLS bei einer Registrierung an die E-Mail-Adresse oder an die Mobilnummer nach Kriterium 17 oder 18 gerade keine Nachricht gesendet werden darf, DANN SOLL das System an keinen der beiden Empfänger senden und anzeigen, ab wann es für beide wieder möglich ist.

### REQ-002: Entsperren auf dem gebundenen Gerät
Status: active
Verifikation: manual

Auf dem gebundenen Gerät wird die App mit Biometrie oder der App-PIN entsperrt, bevor Kontodaten sichtbar sind. Ohne Netzverbindung lässt sich die App entsperren, zeigt dann aber nur die zuletzt geladenen Daten.

Akzeptanzkriterien:
1. WENN die App auf dem gebundenen Gerät geöffnet wird, DANN SOLL das System Biometrie oder App-PIN verlangen, bevor Kontodaten sichtbar sind.
2. WENN die App nach mehr als 5 Minuten im Hintergrund wieder geöffnet wird, DANN SOLL das System erneut Biometrie oder App-PIN verlangen.
3. WENN die App nach höchstens 5 Minuten im Hintergrund wieder geöffnet wird, DANN SOLL das System ohne erneutes Entsperren dort weitermachen, wo die Person war.
4. SOLANGE die App gesperrt ist, SOLL das System keine Kontodaten zeigen, auch nicht in der Vorschau der zuletzt genutzten Apps des Betriebssystems.
5. WENN der Nutzer Biometrie für Digiro einschalten will, DANN SOLL das System vorher die App-PIN verlangen.
6. WO das Gerät Biometrie anbietet und der Nutzer sie für Digiro eingeschaltet hat, SOLL das System zum Entsperren zuerst Biometrie anbieten.
7. FALLS das Gerät keine Biometrie anbietet, der Nutzer sie nicht eingeschaltet hat oder sie fehlschlägt oder abgebrochen wird, DANN SOLL das System die App-PIN anbieten.
8. FALLS sich die auf dem Gerät hinterlegten biometrischen Merkmale seit dem Einschalten geändert haben, DANN SOLL das System Biometrie ausschalten und die App-PIN verlangen.
9. FALLS die App-PIN falsch eingegeben wird, DANN SOLL das System die Zahl der verbleibenden Versuche anzeigen.
10. FALLS die App-PIN fünfmal in Folge falsch eingegeben wurde, DANN SOLL das System das Gerät sperren (REQ-003) und eine neue Anmeldung nach REQ-019 verlangen.
11. Das System SOLL die Zahl der Fehlversuche bei der App-PIN auch über einen Neustart der App hinweg zählen und erst nach einer richtigen Eingabe zurücksetzen.
12. FALLS beim Entsperren keine Verbindung besteht, DANN SOLL das System das Entsperren trotzdem zulassen und nur die zuletzt geladenen Kontodaten mit dem Hinweis zeigen, dass keine Verbindung besteht.
13. SOLANGE keine Verbindung besteht, SOLL das System Aktionen ablehnen, die eine Verbindung brauchen, und den Grund nennen.
14. FALLS beim Entsperren eine Verbindung besteht, der Digiro-Dienst aber nicht antwortet oder einen Fehler meldet, DANN SOLL das System das Entsperren trotzdem zulassen und nur die zuletzt geladenen Kontodaten mit dem Hinweis zeigen, dass der Dienst gerade nicht erreichbar ist.
15. Das System SOLL jede Eingabe der App-PIN, auch zum Einschalten der Biometrie, für die Fehlversuche nach Kriterium 10 und 11 mitzählen.

### REQ-003: Gerät sperren und abmelden
Status: active

Ein Konto ist an genau ein Gerät gebunden (REQ-019), deshalb gibt es keine Geräteliste. Nutzer melden das Gerät in der App ab oder sperren es, auch ohne es in der Hand zu haben: über einen Sperr-Link per E-Mail oder durch Anmeldung auf einem neuen Gerät. Ein gesperrtes Gerät kann danach nichts mehr tun und zeigt keine Kontodaten mehr.

Akzeptanzkriterien:
1. WENN ein Nutzer sich auf seinem Gerät abmeldet, DANN SOLL das System die Bindung dieses Geräts lösen und alle Kontodaten von diesem Gerät entfernen.
2. WENN eine Person auf der Anmeldeseite der App "Gerät verloren?" wählt und eine E-Mail-Adresse eingibt, DANN SOLL das System einen Sperr-Link an diese Adresse senden.
3. WENN eine Person einen gültigen Sperr-Link öffnet und die Sperre bestätigt, DANN SOLL das System das Gerät sperren, das beim Versand des Links an das Konto gebunden war, und die Sperre bestätigen.
4. Das System SOLL in jede Benachrichtigung über eine neue Gerätebindung (REQ-019) einen Sperr-Link aufnehmen.
5. Das System SOLL jeden Sperr-Link nur einmal und nur 30 Minuten lang gelten lassen.
6. WENN ein Gerät gesperrt wird, DANN SOLL das System alle Zugriffe dieses Geräts sofort ungültig machen.
7. WENN ein Gerät gesperrt wurde, DANN SOLL das System eine Benachrichtigung an die E-Mail-Adresse des Kontos senden.
8. FALLS zur eingegebenen E-Mail-Adresse kein Konto gehört, DANN SOLL das System sich gegenüber der Person genauso verhalten wie bei einem bestehenden Konto und keine E-Mail senden.
9. FALLS ein Sperr-Link älter als 30 Minuten ist, DANN SOLL das System nichts sperren und anbieten, einen neuen anzufordern.
10. FALLS ein Sperr-Link schon benutzt wurde, DANN SOLL das System nichts sperren und mitteilen, dass der Link bereits verwendet wurde.
11. FALLS für eine E-Mail-Adresse zu viele Sperr-Links angefordert wurden, DANN SOLL das System so reagieren wie bei Codes (REQ-001, Kriterien 17 und 18).
12. FALLS ein gesperrtes Gerät eine Aktion versucht, DANN SOLL das System sie ablehnen, die Kontodaten von diesem Gerät entfernen und zur Anmeldung (REQ-019) führen.
13. FALLS ein Gerät während einer laufenden Aktion gesperrt wird, DANN SOLL das System jede danach eintreffende Anfrage dieses Geräts ablehnen.
14. FALLS das Abmelden oder die Anforderung eines Sperr-Links wegen fehlender Verbindung nicht bestätigt werden kann, DANN SOLL das System das melden und den Vorgang nicht als erledigt anzeigen.
15. FALLS ein angeforderter Sperr-Link nicht versendet werden kann, DANN SOLL das System sich gegenüber der Person genauso verhalten wie bei erfolgreichem Versand.
16. FALLS eine Benachrichtigung über eine neue Gerätebindung oder über eine Sperre nicht versendet werden kann, DANN SOLL das System die Bindung bzw. die Sperre bestehen lassen, den Fehler für den Betrieb festhalten und den Versand nicht wiederholen.
17. FALLS beim Bestätigen eines gültigen Sperr-Links das Gerät, das beim Versand des Links gebunden war, nicht mehr gebunden ist oder damals kein Gerät gebunden war, DANN SOLL das System nichts sperren, den Link als benutzt werten und mitteilen, dass kein zu sperrendes Gerät mehr gebunden ist.

### REQ-019: Anmeldung auf einem neuen oder gesperrten Gerät
Status: active

Eine Person mit bestehendem Konto bindet ein neues, abgemeldetes oder gesperrtes Gerät, indem sie E-Mail-Adresse und Mobilnummer des Kontos erneut mit je einem Code bestätigt und eine App-PIN festlegt. Weil ein Konto nur an ein Gerät gebunden sein darf, sperrt das System dabei das bisherige Gerät. Dieser Weg ersetzt auch eine vergessene App-PIN.

Akzeptanzkriterien:
1. WENN eine Person auf einem nicht gebundenen Gerät die E-Mail-Adresse ihres Kontos eingibt, DANN SOLL das System je einen Code an die E-Mail-Adresse und die Mobilnummer des Kontos senden.
2. WENN beide Codes korrekt eingegeben wurden, DANN SOLL das System die Person eine neue App-PIN nach den Regeln aus REQ-001 (Kriterien 6 und 19 bis 22) festlegen lassen und danach das Gerät an das Konto binden.
3. Das System SOLL jedes Konto an höchstens ein Gerät gleichzeitig binden.
4. WENN ein Gerät neu an ein Konto gebunden wird, DANN SOLL das System das bisher gebundene Gerät des Kontos sperren (REQ-003).
5. WENN ein Gerät neu an ein Konto gebunden wurde, DANN SOLL das System eine Benachrichtigung mit Sperr-Link (REQ-003, Kriterium 4) an die E-Mail-Adresse des Kontos senden.
6. FALLS zur eingegebenen E-Mail-Adresse kein Konto gehört, DANN SOLL das System sich gegenüber der Person genauso verhalten wie bei einem bestehenden Konto und keinen Code senden.
7. FALLS ein Code falsch eingegeben wird, fünfmal falsch eingegeben wurde oder älter als 10 Minuten ist, DANN SOLL das System so reagieren wie bei der Registrierung (REQ-001, Kriterien 13 bis 15).
8. FALLS Codes zu früh oder zu oft angefordert werden, DANN SOLL das System so reagieren wie bei der Registrierung (REQ-001, Kriterien 17, 18 und 31).
9. FALLS zwei Geräte die Anmeldung für dasselbe Konto gleichzeitig abschließen, DANN SOLL das System höchstens eines davon gebunden lassen und das andere wie ein gesperrtes Gerät behandeln.
10. FALLS keine Verbindung besteht oder ein Code nicht versendet werden kann, DANN SOLL das System das verständlich melden und einen erneuten Versuch anbieten.

## Nicht Teil dieses Features
- Identitätsprüfung (KYC) mit Ausweis; der Abgleich mit dem Kontoinhaber nach REQ-004 genügt (Festlegung F1).
- Mehrere Geräte pro Konto und eine Geräteliste (Festlegung F3).
- Konten für Firmen, Anmeldung mit Google oder Apple.
- Änderung von E-Mail-Adresse oder Mobilnummer sowie Wiederherstellung eines Kontos ohne Zugriff auf beide; in der ersten Version hilft dabei nur der Support.
- App-PIN ändern bei bekannter PIN; eine vergessene PIN wird über REQ-019 ersetzt.
- Konto löschen und Datenauskunft: geregelt in REQ-014 (`features/quality/spec.md`).

## Offene Fragen
Keine. Festlegungen vom 2026-12-11 (Vorschläge vom Nutzer bestätigt):
- F1 Identität: keine Identitätsprüfung mit Ausweis; Vor- und Nachname wie beim Girokonto, abgeglichen beim Verknüpfen (REQ-004).
- F2 Mindestalter: 18 Jahre, Selbstauskunft bei der Registrierung.
- F3 Geräte: genau ein gebundenes Gerät pro Konto; die Anmeldung auf einem neuen Gerät sperrt das alte; keine Geräteliste.
- F4 Sperren ohne Gerät: Sperr-Link per E-Mail über "Gerät verloren?" auf der Anmeldeseite, einmal nutzbar, 30 Minuten gültig, auch in jeder Benachrichtigung über eine neue Gerätebindung.
- F5 App-PIN: genau 6 Ziffern, ohne sechs gleiche Ziffern und ohne lückenlos auf- oder absteigende Folgen.
- F6 Versandgrenzen: neuer Code frühestens nach 60 Sekunden, höchstens 5 Nachrichten pro Empfänger und Stunde.
- Bestätigt als Festlegung: eindeutige E-Mail-Adresse und Mobilnummer je Konto, Mobilnummern in der ersten Version nur aus Deutschland (Entscheidung 2026-12-11, ersetzt "nur aus dem SEPA-Raum"), Codes 10 Minuten und 5 Fehlversuche, Löschung nicht abgeschlossener Registrierungen nach 24 Stunden, Entsperren ohne Netz mit zuletzt geladenen Daten, Wiederherstellung nur über den Support.

## Prüfliste vor der Freigabe
- [x] Keine offenen KLÄREN-Marker mehr
- [x] Jedes Kriterium ist ein einzelner, testbarer SOLL-Satz
- [x] Fehlerfälle und Grenzwerte sind abgedeckt
- [x] Keine Technik in dieser Datei (gehört in design.md)
- [x] Keine spekulativen Funktionen
- [x] Erfolg ist messbar

## Änderungshistorie
| Datum | Änderung | REQ / BUG | PR |
|-------|----------|-----------|----|
| 2026-12-11 | Entwurf beim Einrichten | alle | – |
| 2026-12-11 | Überarbeitet (EARS, Fehlerfälle, Grenzwerte); REQ-019 Anmeldung auf neuem Gerät ergänzt; offene Fragen F1 bis F6 | REQ-001, REQ-002, REQ-003, REQ-019 | – |
| 2026-12-11 | Geklärt: F1 bis F6 und Annahmen nach Vorschlag übernommen; ein Gerät pro Konto, Geräteliste entfällt, Sperr-Link per E-Mail; Status approved | REQ-001, REQ-002, REQ-003, REQ-019 | – |
| 2026-12-11 | Design-Entscheidungen E5, E6, E10: Sperre erst nach Bestätigung, Grenzen für Namen, Nachweis der Zustimmung | REQ-001, REQ-003 | – |
| 2026-12-11 | Nach Analyse: REQ-001 K28 ohne Codeversand, K30 (veraltete Fassung der Rechtstexte), K31 (Versandgrenze bei nur einem Empfänger); REQ-003 K3 an das beim Versand gebundene Gerät gekoppelt, K15 bis K17 (Versandfehler Sperr-Link, Versandfehler Benachrichtigung, kein Gerät mehr gebunden), überholte Annahme zu Versandgrenzen gestrichen (steht in K11); REQ-019 K8 verweist auf REQ-001 K31 | REQ-001, REQ-003, REQ-019 | – |
| 2026-12-11 | Mobilnummern in der ersten Version nur aus Deutschland (K9) | REQ-001 | – |
| 2026-12-13 | Umgesetzt und getestet; REQ-002 K4 und K6 bis K8 zusätzlich manuell auf Geräten zu prüfen (Biometrie, App-Vorschau) | REQ-001, REQ-002, REQ-003, REQ-019 | – |
| 2026-12-13 | Review: K14 (Dienst nicht erreichbar beim Entsperren), K15 (jede PIN-Eingabe zählt) | REQ-002 | – |
