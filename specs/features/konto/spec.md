# Feature: Konto und Anmeldung

## Ziel
Nutzer legen ein Digiro-Konto an und kommen danach schnell und sicher wieder hinein, ohne bei jedem Öffnen ein Passwort zu tippen. Ein verlorenes Gerät darf niemandem Zugriff auf das Konto geben.

Woran man den Erfolg merkt:
- Eine Person schließt die Registrierung ohne Hilfe des Supports ab.
- Entsperren ist ein einziger Schritt (Biometrie oder App-PIN), sodass das Ziel aus `product.md` (Überweisung in unter 30 Sekunden ab Öffnen der App) erreichbar bleibt.
- Nach einer Sperre führt das gesperrte Gerät keine einzige Aktion mehr aus und zeigt keine Kontodaten mehr.

Begriffe:
- **Gebundenes Gerät**: ein Gerät, auf dem sich eine Person mit bestätigter E-Mail-Adresse und Mobilnummer registriert oder angemeldet hat.
- **Kontodaten**: alle Daten des Digiro-Kontos und des verknüpften Bankkontos, die die App anzeigt.

## Nutzergeschichten
- Als neue Nutzerin möchte ich mich mit E-Mail und Telefonnummer registrieren, damit ich Digiro nutzen kann.
- Als Nutzer möchte ich die App per Fingerabdruck oder Gesichtserkennung entsperren, damit ich schnell zahlen kann.
- Als Nutzer möchte ich mich auf einem neuen Gerät anmelden, damit ich Digiro nach einem Gerätewechsel weiter nutzen kann.
- Als Nutzer möchte ich ein verlorenes Gerät sperren, damit niemand damit zahlt.

## Requirements

### REQ-001: Registrierung
Status: draft

Eine Person legt mit E-Mail-Adresse und Mobilnummer ein Konto an, bestätigt beide mit je einem Code und legt eine App-PIN fest. Danach ist das Gerät an das Konto gebunden.

Annahme: Eine E-Mail-Adresse und eine Mobilnummer gehören jeweils zu höchstens einem Konto.
Annahme: Angenommen werden Mobilnummern aus Ländern des SEPA-Raums.
Annahme: Codes gelten 10 Minuten und erlauben 5 Fehlversuche (Werte aus dem ersten Entwurf).
Annahme: Nicht abgeschlossene Registrierungen werden nach 24 Stunden gelöscht (Datensparsamkeit, Artikel 13).

Akzeptanzkriterien:
1. WENN eine Person eine gültige E-Mail-Adresse und Mobilnummer eingibt und den Nutzungsbedingungen und dem Datenschutzhinweis zustimmt, DANN SOLL das System je einen Bestätigungscode an die E-Mail-Adresse und an die Mobilnummer senden.
2. WENN beide Codes korrekt eingegeben wurden, DANN SOLL das System die Person eine App-PIN festlegen lassen.
3. WENN die App-PIN festgelegt ist, DANN SOLL das System das Konto anlegen und das Gerät an das Konto binden.
4. Das System SOLL vor dem Anlegen des Kontos die Angaben erheben, die für den Abgleich mit dem Kontoinhaber beim Verknüpfen des Bankkontos (REQ-004) nötig sind. [KLÄREN: F1]
5. Das System SOLL nur Personen registrieren, die das Mindestalter erreicht haben. [KLÄREN: F2]
6. FALLS die E-Mail-Adresse oder Mobilnummer ungültig ist, DANN SOLL das System das betroffene Feld markieren, den Grund nennen und keinen Code senden.
7. FALLS die Person den Nutzungsbedingungen oder dem Datenschutzhinweis nicht zustimmt, DANN SOLL das System die Registrierung nicht fortsetzen.
8. FALLS ein Code falsch eingegeben wird, DANN SOLL das System ihn ablehnen und die Zahl der verbleibenden Versuche anzeigen.
9. FALLS ein Code fünfmal falsch eingegeben wurde, DANN SOLL das System ihn ungültig machen und anbieten, einen neuen anzufordern.
10. FALLS ein Code älter als 10 Minuten ist, DANN SOLL das System ihn ablehnen und anbieten, einen neuen anzufordern.
11. WENN die Person einen neuen Code anfordert, DANN SOLL das System den bisherigen Code für denselben Empfänger ungültig machen.
12. FALLS für eine E-Mail-Adresse oder Mobilnummer zu viele Codes angefordert wurden, DANN SOLL das System keinen weiteren Code senden und anzeigen, ab wann es wieder möglich ist. [KLÄREN: F6]
13. FALLS die App-PIN nicht den PIN-Regeln entspricht, DANN SOLL das System sie ablehnen und die verletzte Regel nennen. [KLÄREN: F5]
14. FALLS die E-Mail-Adresse schon zu einem Konto gehört, DANN SOLL das System sich gegenüber der Person genauso verhalten wie bei einer neuen Adresse und statt eines Codes eine Mail mit dem Hinweis auf die Anmeldung (REQ-019) an diese Adresse senden.
15. FALLS die Mobilnummer schon zu einem anderen Konto gehört, DANN SOLL das System das erst nach korrekter Eingabe des SMS-Codes mitteilen, kein Konto anlegen und auf die Anmeldung (REQ-019) verweisen.
16. FALLS dieselbe E-Mail-Adresse oder Mobilnummer gleichzeitig in zwei Registrierungen bestätigt wird, DANN SOLL das System höchstens ein Konto anlegen.
17. FALLS keine Verbindung besteht oder ein Code nicht versendet werden kann, DANN SOLL das System das verständlich melden, die Eingaben erhalten und einen erneuten Versuch anbieten.
18. FALLS eine Registrierung nicht innerhalb von 24 Stunden abgeschlossen wird, DANN SOLL das System die bis dahin erhobenen Angaben löschen.

### REQ-002: Entsperren auf dem gebundenen Gerät
Status: draft

Auf einem gebundenen Gerät wird die App mit Biometrie oder der App-PIN entsperrt, bevor Kontodaten sichtbar sind.

Annahme: Ohne Netzverbindung lässt sich die App entsperren; sie zeigt dann nur die zuletzt geladenen Daten und erlaubt keine Aktion, die eine Verbindung braucht.

Akzeptanzkriterien:
1. WENN die App auf einem gebundenen Gerät geöffnet wird, DANN SOLL das System Biometrie oder App-PIN verlangen, bevor Kontodaten sichtbar sind.
2. WENN die App nach mehr als 5 Minuten im Hintergrund wieder geöffnet wird, DANN SOLL das System erneut Biometrie oder App-PIN verlangen.
3. WENN die App nach höchstens 5 Minuten im Hintergrund wieder geöffnet wird, DANN SOLL das System ohne erneutes Entsperren dort weitermachen, wo die Person war.
4. SOLANGE die App gesperrt ist, SOLL das System keine Kontodaten zeigen, auch nicht in der Vorschau der zuletzt genutzten Apps des Betriebssystems.
5. WENN der Nutzer Biometrie für Digiro einschalten will, DANN SOLL das System vorher die App-PIN verlangen.
6. WO das Gerät Biometrie anbietet und der Nutzer sie für Digiro eingeschaltet hat, SOLL das System zum Entsperren zuerst Biometrie anbieten.
7. FALLS das Gerät keine Biometrie anbietet, der Nutzer sie nicht eingeschaltet hat oder sie fehlschlägt oder abgebrochen wird, DANN SOLL das System die App-PIN anbieten.
8. FALLS sich die auf dem Gerät hinterlegten biometrischen Merkmale seit dem Einschalten geändert haben, DANN SOLL das System Biometrie ausschalten und die App-PIN verlangen.
9. FALLS die App-PIN falsch eingegeben wird, DANN SOLL das System die Zahl der verbleibenden Versuche anzeigen.
10. FALLS die App-PIN fünfmal in Folge falsch eingegeben wurde, DANN SOLL das System das Gerät sperren (wie REQ-003) und eine neue Anmeldung nach REQ-019 verlangen.
11. Das System SOLL die Zahl der Fehlversuche bei der App-PIN auch über einen Neustart der App hinweg zählen und erst nach einer richtigen Eingabe zurücksetzen.
12. FALLS beim Entsperren keine Verbindung besteht, DANN SOLL das System nach dem Entsperren anzeigen, dass keine Verbindung besteht, und Aktionen ablehnen, die eine Verbindung brauchen.

### REQ-003: Gerät sperren und abmelden
Status: draft

Nutzer können ein Gerät abmelden oder sperren lassen, auch wenn sie es nicht mehr in der Hand haben. Ein gesperrtes Gerät kann danach nichts mehr tun und zeigt keine Kontodaten mehr.

Akzeptanzkriterien:
1. WENN ein Nutzer sich auf seinem Gerät abmeldet, DANN SOLL das System die Bindung dieses Geräts lösen und alle Kontodaten von diesem Gerät entfernen.
2. WENN ein Gerät gesperrt wird, DANN SOLL das System alle Zugriffe dieses Geräts sofort ungültig machen.
3. WENN ein Gerät gesperrt wurde, DANN SOLL das System eine Benachrichtigung an die E-Mail-Adresse des Kontos senden.
4. WO mehrere Geräte an ein Konto gebunden sind, SOLL das System von jedem gebundenen Gerät aus jedes andere Gerät des Kontos sperren lassen. [KLÄREN: F3]
5. Das System SOLL einem Nutzer ohne Zugriff auf ein gebundenes Gerät erlauben, seine Geräte zu sperren. [KLÄREN: F4]
6. FALLS ein gesperrtes Gerät eine Aktion versucht, DANN SOLL das System sie ablehnen, die Kontodaten von diesem Gerät entfernen und zur Anmeldung (REQ-019) führen.
7. FALLS ein Gerät während einer laufenden Aktion gesperrt wird, DANN SOLL das System jede danach eintreffende Anfrage dieses Geräts ablehnen.
8. FALLS das Sperren oder Abmelden wegen fehlender Verbindung nicht bestätigt werden kann, DANN SOLL das System das melden und das Gerät nicht als gesperrt oder abgemeldet anzeigen.

### REQ-019: Anmeldung auf einem neuen oder gesperrten Gerät
Status: draft

Eine Person mit bestehendem Konto bindet ein neues oder zuvor gesperrtes Gerät, indem sie E-Mail-Adresse und Mobilnummer des Kontos erneut mit je einem Code bestätigt und eine App-PIN festlegt. Dieser Weg ersetzt auch eine vergessene App-PIN.

Akzeptanzkriterien:
1. WENN eine Person auf einem nicht gebundenen Gerät die E-Mail-Adresse ihres Kontos eingibt, DANN SOLL das System je einen Code an die E-Mail-Adresse und die Mobilnummer des Kontos senden.
2. WENN beide Codes korrekt eingegeben wurden, DANN SOLL das System die Person eine neue App-PIN festlegen lassen und danach das Gerät an das Konto binden.
3. WENN ein Gerät neu an ein Konto gebunden wurde, DANN SOLL das System eine Benachrichtigung an die E-Mail-Adresse des Kontos senden.
4. WENN ein Gerät neu an ein Konto gebunden wird, DANN SOLL das System mit den bisher gebundenen Geräten des Kontos so verfahren, wie in F3 entschieden. [KLÄREN: F3]
5. FALLS zur eingegebenen E-Mail-Adresse kein Konto gehört, DANN SOLL das System sich gegenüber der Person genauso verhalten wie bei einem bestehenden Konto und keinen Code senden.
6. FALLS ein Code falsch, fünfmal falsch eingegeben oder älter als 10 Minuten ist, DANN SOLL das System so reagieren wie bei der Registrierung (REQ-001, Kriterien 8 bis 10).
7. FALLS zu viele Codes angefordert wurden, DANN SOLL das System so reagieren wie bei der Registrierung (REQ-001, Kriterium 12).
8. FALLS keine Verbindung besteht oder ein Code nicht versendet werden kann, DANN SOLL das System das verständlich melden und einen erneuten Versuch anbieten.

## Nicht Teil dieses Features
- Identitätsprüfung (KYC) mit Ausweis (siehe F1), Konten für Firmen, Anmeldung mit Google oder Apple.
- Änderung von E-Mail-Adresse oder Mobilnummer sowie Wiederherstellung eines Kontos ohne Zugriff auf beide. Annahme: bis zu einem eigenen Feature nur über den Support.
- App-PIN ändern bei bekannter PIN; eine vergessene PIN wird über REQ-019 ersetzt.
- Konto löschen und Datenauskunft: geregelt in REQ-014 (`features/quality/spec.md`).

## Offene Fragen
- [KLÄREN: F1 Identität und Name: Ist für die erste Version eine Identitätsprüfung (KYC) nötig, oder reicht der Kontoinhaber-Abgleich beim Verknüpfen des Bankkontos (REQ-004, Kriterium 4)? Falls Abgleich: Gibt die Person bei der Registrierung Vor- und Nachnamen ein, gegen die REQ-004 prüft?]
- [KLÄREN: F2 Mindestalter: Welches Mindestalter gilt, und reicht eine Selbstauskunft bei der Registrierung?]
- [KLÄREN: F3 Geräte pro Konto: Darf ein Konto gleichzeitig an mehrere Geräte gebunden sein? Wenn nein: Wird das bisherige Gerät bei der Anmeldung auf einem neuen Gerät (REQ-019) automatisch gesperrt?]
- [KLÄREN: F4 Sperren ohne Gerät: Wie sperrt jemand seine Geräte, der kein weiteres gebundenes Gerät hat?]
- [KLÄREN: F5 App-PIN-Regeln: Wie lang ist die App-PIN, und welche einfachen PINs (z. B. 111111, 123456) sind verboten?]
- [KLÄREN: F6 Grenzen für den Code-Versand: Wie oft und in welchem Abstand darf pro E-Mail-Adresse und pro Mobilnummer ein Code angefordert werden?]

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
| 2026-12-11 | Überarbeitet (EARS, Fehlerfälle, Grenzwerte); REQ-019 Anmeldung auf neuem Gerät ergänzt; offene Fragen F1 bis F6 | REQ-001, REQ-002, REQ-003, REQ-019 | – |
