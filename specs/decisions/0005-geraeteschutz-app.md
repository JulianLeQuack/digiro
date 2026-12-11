# 0005: Geschützter Speicher und Biometrie in der App, App-PIN nur auf dem Gerät

- Status: vorgeschlagen
- Datum: 2026-12-11
- Betrifft: REQ-001, REQ-002, REQ-003, REQ-019 (und REQ-016, noch `draft`)

## Kontext
Die App muss ein Geräte-Token, den Prüfwert der App-PIN, den Zähler der Fehlversuche und die zuletzt geladenen Kontodaten sicher ablegen. Sie soll ohne Netz entsperrbar sein (REQ-002 K12), also muss die PIN auf dem Gerät geprüft werden. Biometrie soll zuerst angeboten werden (REQ-002 K6) und nach einer Änderung der biometrischen Merkmale abgeschaltet werden (REQ-002 K8). Flutter selbst bietet weder Zugriff auf Android Keystore und iOS-Schlüsselbund noch auf Biometrie.

Betrachtet:
1. `local_auth` allein: liefert nur "erfolgreich ja/nein", erkennt geänderte Merkmale nicht (K8 nicht erfüllbar), und das Ergebnis ist nicht an einen Schlüssel gebunden.
2. Eigene Plattform-Kanäle in Kotlin und Swift für Keystore, Schlüsselbund und Biometrie: keine Abhängigkeit, aber viel sicherheitskritischer Eigenbau, der unter Linux nicht testbar ist.
3. `flutter_secure_storage` mit einem biometrisch geschützten Eintrag, dessen Schlüssel das Betriebssystem bei geänderten Merkmalen ungültig macht (iOS `biometryCurrentSet`, Android Keystore-Schlüssel mit Pflicht zur starken Biometrie), plus `local_auth` nur für die Frage, ob das Gerät Biometrie anbietet.

## Entscheidung
Möglichkeit 3.
- `flutter_secure_storage` 11.2.0 (Herausgeber steenbakker.dev): Hauptbereich für Token, PIN-Prüfwert, Zähler, Kontodaten; zweiter Bereich `digiro_bio` mit biometrisch geschütztem Zufallswert. iOS mit `unlocked_this_device` (kein iCloud, kein Backup).
- `local_auth` 3.0.3 (flutter.dev): nur `getAvailableBiometrics()`, um zu entscheiden, ob Biometrie angeboten wird. Der Dialog selbst kommt vom Lesen des geschützten Eintrags.
- `crypto` 3.0.8 (dart.dev), bisher schon transitiv im Lockfile, wird direkte Abhängigkeit: PBKDF2-HMAC-SHA256 für den PIN-Prüfwert, geprüft gegen veröffentlichte Testvektoren.
- Android: `MainActivity` erbt von `FlutterFragmentActivity`; `FLAG_SECURE` gegen Kontodaten in der App-Vorschau. iOS: `NSFaceIDUsageDescription`, deckende Ansicht beim Wechsel in den Hintergrund. Beides ohne weitere Abhängigkeit.
- Die PIN verlässt das Gerät nie; das Backend kennt sie nicht.
- Versionen am 2026-12-11 gegen pub.dev geprüft.

## Konsequenzen
- Android: Biometrie ab API 28 (Vorgabe des Pakets für den biometrischen Bereich); darunter gilt das Gerät als "bietet keine Biometrie an" und nutzt die PIN (REQ-002 K7).
- Ob Android den Schlüssel bei neu angelegten Fingerabdrücken tatsächlich ungültig macht und welche Fehler beide Plattformen dann liefern, muss früh auf echten Geräten geprüft werden (erste Aufgabe in `features/konto/tasks.md`). Fällt die Prüfung negativ aus, braucht es ein neues ADR (eigener Plattform-Kanal für diesen einen Punkt).
- Restrisiko: Auf einem gerooteten Gerät lassen sich Token und PIN-Prüfwert auslesen und die PIN offline erraten. Zahlungen sind zusätzlich durch die starke Authentifizierung der Bank geschützt (REQ-009).
- `FLAG_SECURE` verhindert Bildschirmfotos in der ganzen App.
- Im iOS-Schlüsselbund bleiben Einträge nach einer Deinstallation erhalten; nach Neuinstallation auf demselben Gerät bleibt es gebunden.
- Unter Linux testbar sind nur die Abläufe mit Attrappen (`FlutterSecureStorage.setMockInitialValues`, `Biometrie`-Attrappe); das Plattformverhalten wird manuell geprüft.
