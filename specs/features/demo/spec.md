# Feature: Demo-Modus der App

## Ziel
Die App soll sich auf einem Android-Gerät ausprobieren lassen, ohne dass ein Backend läuft, ohne Netz und ohne geheime Zugangsdaten. Projektbeteiligte und Testende sollen die vorhandenen Abläufe (Registrierung, Anmeldung, Entsperren, Abmelden, Sperren) durchspielen können, ohne dass echte Nachrichten verschickt oder echte Konten angelegt werden. Heute startet eine App ohne Backend-Adresse gar nicht.

Gelöst ist das, wenn eine eigens dafür gebaute App ohne Backend startet, alle Abläufe aus `features/konto/spec.md` mit dem festen Bestätigungscode 123456 durchlaufen lassen kann, dabei auf jedem Bildschirm unübersehbar als Demo erkennbar ist und eine normal gebaute App sich genau so verhält wie bisher.

## Nutzergeschichten
- Als Projektinhaber möchte ich die App auf meinem Gerät ausprobieren, ohne ein Backend zu betreiben, damit ich Abläufe und Bildschirme früh beurteilen kann.
- Als testende Person möchte ich eine Demo-App installieren und alle Konto-Abläufe durchspielen, ohne echte Daten preiszugeben oder Nachrichten zu bekommen.
- Als Nutzerin möchte ich eine Demo jederzeit von der echten App unterscheiden können, damit ich nie glaube, ein echtes Konto zu haben.

## Requirements

### REQ-020: Demo-Modus ohne Backend
Status: draft

Die App lässt sich so bauen, dass sie ohne Backend und ohne Netz läuft und die Abläufe von REQ-001, REQ-002, REQ-003 und REQ-019 mit Beispieldaten nachspielt. Der Demo-Modus ist nur an, wenn er beim Bauen ausdrücklich eingeschaltet wurde. Er ist auf jedem Bildschirm sichtbar gekennzeichnet und kann nie zusammen mit einem echten Backend laufen.

Annahme: Demo-Builds gehen nur an Projektbeteiligte und Testende und werden nicht über App-Stores verteilt. Eine Veröffentlichung im Store gibt es noch nicht.

Annahme: Die Demo umfasst die Abläufe, die heute in der App vorhanden sind (Konto). Spätere Features legen in ihrer eigenen Spec fest, ob und wie sie in der Demo erscheinen.

Annahme: Die Hinweistexte sind wie alle Texte der App vorerst nur Deutsch; die Übersetzung kommt mit REQ-018.

Akzeptanzkriterien:

Einschalten und Start
1. Das System SOLL den Demo-Modus nur einschalten, wenn er beim Bauen der App ausdrücklich eingeschaltet wurde.
2. WENN der Demo-Modus eingeschaltet ist, DANN SOLL die App starten, auch wenn beim Bauen weder eine Backend-Adresse noch geheime Zugangsdaten angegeben wurden.
3. FALLS der Demo-Modus nicht eingeschaltet ist und keine gültige Backend-Adresse mit verschlüsselter Verbindung angegeben wurde, DANN SOLL die App wie bisher den Start verweigern.
4. FALLS der Demo-Modus eingeschaltet ist und zugleich eine Backend-Adresse angegeben wurde, DANN SOLL die App den Start verweigern und Entwicklern den Grund nennen. [KLÄREN: Soll die App bei eingeschaltetem Demo-Modus und gesetzter Backend-Adresse den Start verweigern (Vorschlag), oder soll der Demo-Modus gewinnen und die Adresse ignorieren?]
5. FALLS der Schalter für den Demo-Modus beim Bauen einen anderen Wert als „ein“ oder „aus“ hat, DANN SOLL die App den Start verweigern und Entwicklern den Grund nennen.

Kennzeichnung
6. SOLANGE der Demo-Modus aktiv ist, SOLL das System auf jedem Bildschirm und auch über geöffneten Dialogen dauerhaft den Hinweis „Demo: Es wird nichts gesendet. Bestätigungscode 123456“ zeigen.
7. SOLANGE der Demo-Modus aktiv ist, SOLL das System den Demo-Hinweis für Screenreader als eigenes, vorlesbares Element anbieten.
8. SOLANGE der Demo-Modus aktiv ist, SOLL der Demo-Hinweis bei 200 % Schriftgröße vollständig lesbar bleiben, ohne Inhalte oder Bedienelemente der Seite zu verdecken.
9. SOLANGE der Demo-Modus aktiv ist, SOLL das System in der Übersicht der geöffneten Apps den Namen „Digiro Demo“ zeigen.
10. SOLANGE der Demo-Modus nicht aktiv ist, SOLL das System weder den Demo-Hinweis noch den Namen „Digiro Demo“ zeigen.
Offen zur Kennzeichnung: [KLÄREN: Soll eine Demo-App auch auf dem Startbildschirm des Geräts einen eigenen Namen („Digiro Demo“) tragen und neben der echten App installierbar sein? Vorschlag: nein, erst mit einer Store-Veröffentlichung; bis dahin genügen die Kriterien 6 bis 9.]

Abläufe
11. SOLANGE der Demo-Modus aktiv ist, SOLL das System Registrierung (REQ-001), Entsperren (REQ-002), Abmelden und Sperren (REQ-003) und Anmeldung (REQ-019) mit denselben Bildschirmen und Meldungen wie ohne Demo durchspielen lassen.
12. SOLANGE der Demo-Modus aktiv ist, SOLL das System keine Verbindung ins Netz aufbauen und keine E-Mail und keine SMS versenden.
13. WENN in der Demo der Code 123456 eingegeben wird, DANN SOLL das System ihn für E-Mail und SMS als korrekt annehmen.
14. FALLS in der Demo ein anderer Code als 123456 eingegeben wird, DANN SOLL das System ihn mit derselben Meldung wie ohne Demo ablehnen und die verbleibenden Versuche anzeigen.
15. FALLS in der Demo ein Code fünfmal falsch eingegeben wurde, DANN SOLL das System ihn wie ohne Demo ungültig machen und anbieten, einen neuen anzufordern.
16. WENN in der Demo ein neuer Code angefordert wird, DANN SOLL das System ohne Wartezeit wieder 123456 als korrekten Code mit fünf neuen Versuchen annehmen.
17. FALLS in der Demo Namen, E-Mail-Adresse, Mobilnummer oder App-PIN ungültig sind, DANN SOLL das System sie wie ohne Demo markieren, den Grund nennen und nicht fortsetzen.
18. WENN eine Person in der Demo die Registrierung abschließt, DANN SOLL das System die eingegebenen Angaben als Kontodaten zeigen.
19. WENN eine Person in der Demo die Anmeldung (REQ-019) abschließt, DANN SOLL das System ein Beispielkonto mit der eingegebenen E-Mail-Adresse und dem Namen „Erika Mustermann“ zeigen.
20. WENN in der Demo die Rechtstexte angezeigt werden, DANN SOLL das System sie als Platzhalter erkennbar machen, die zu keiner echten Seite führen.
21. WENN in der Demo ein Sperr-Link angefordert wird, DANN SOLL das System dieselbe Bestätigung wie ohne Demo zeigen, ohne etwas zu senden.
22. WENN sich eine Person in der Demo abmeldet, DANN SOLL das System alle Demo-Daten auf dem Gerät löschen und die Willkommensseite zeigen.
23. FALLS in der Demo die App-PIN fünfmal in Folge falsch eingegeben wurde, DANN SOLL das System alle Demo-Daten auf dem Gerät löschen und die Willkommensseite zeigen.
Offen zu den Abläufen: [KLÄREN: Sollen sich in der Demo Fehlerfälle wie „keine Verbindung“, „Dienst nicht erreichbar“, Wartezeiten oder abgelaufene Codes gezielt auslösen lassen? Vorschlag: nein (Artikel 7); diese Fälle sind durch die automatischen Tests abgedeckt.]

Daten auf dem Gerät
24. WENN die Demo-App beendet und neu gestartet wird, DANN SOLL das System das Demo-Konto behalten und zum Entsperren die App-PIN oder Biometrie verlangen. [KLÄREN: Soll das Demo-Konto einen Neustart überdauern (Vorschlag: ja, bis Abmelden oder Sperre, damit Entsperren mit PIN und Biometrie ausprobiert werden kann), oder soll jede Demo nach dem Start wieder bei der Willkommensseite beginnen?]
25. Das System SOLL die Daten der Demo und die Daten einer Nutzung ohne Demo auf demselben Gerät getrennt halten, sodass keine Seite die Daten der anderen liest, verändert oder löscht.
26. FALLS die Demo auf dem Gerät Daten vorfindet, die nicht zu einem Demo-Konto gehören, DANN SOLL das System sie als „nicht mehr angemeldet“ behandeln, die Demo-Daten löschen und „Bitte neu anmelden“ zeigen.

Hinweis: Die Kriterien 9 und 25 sowie das Entsperren mit Biometrie (Kriterium 24) werden zusätzlich manuell auf einem Android-Gerät geprüft; automatisch geprüft werden sie, soweit es unter Linux möglich ist.

## Nicht Teil dieses Features
- Eine Verteilung von Demo-Builds (z. B. Vorab-Version pro Pull-Request); dafür wird ein eigener Ablauf gebaut, den dieses Requirement nur möglich macht (Kriterium 2).
- Demo-Inhalte für Features, die es noch nicht gibt (Bankkonto, Überweisung, Zahlungsanforderung, Verlauf).
- Nachspielen von Fällen, die mehrere Konten voraussetzen: bereits vergebene E-Mail-Adresse oder Mobilnummer (REQ-001 K23, K24), Sperre eines früher gebundenen Geräts (REQ-019 K4), veraltete Rechtstexte (REQ-001 K30).
- Ein Demo-Modus, der sich in einer fertig gebauten App zur Laufzeit ein- oder ausschalten lässt.
- iOS-Demo-Builds; das Requirement gilt für beide Plattformen, geprüft und verteilt wird zunächst nur Android.

## Offene Fragen
- [KLÄREN: Demo-Schalter und Backend-Adresse zugleich: Start verweigern oder Demo gewinnt?] Vorschlag: Start verweigern. Eine Backend-Adresse zeigt, dass ein echter Build gemeint war; die Kombination ist ein Bedienfehler, und nur so ist sicher, dass ein Build mit echtem Backend nie im Demo-Modus läuft.
- [KLÄREN: Eigener Name auf dem Startbildschirm und parallele Installation neben der echten App?] Vorschlag: vorerst nein. Das verlangt eine eigene App-Kennung mit zwei Build-Varianten (Strukturänderung mit ADR) und lohnt sich erst mit einer Store-Veröffentlichung. Bis dahin: Hinweis auf jedem Bildschirm, „Digiro Demo“ in der App-Übersicht, getrennte Daten (K25).
- [KLÄREN: Fehlerfälle in der Demo auslösbar?] Vorschlag: nein, einfach halten (Artikel 7).
- [KLÄREN: Demo-Konto über Neustart behalten?] Vorschlag: ja, bis Abmelden oder Selbstsperre; sonst ließe sich Entsperren nach einem Neustart nicht ausprobieren.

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
| 2026-12-14 | Angelegt: Demo-Modus der App ohne Backend; offene Fragen zu K4, K24, eigener App-Kennung und auslösbaren Fehlerfällen | REQ-020 | – |
