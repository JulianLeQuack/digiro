# 0007: Make-Target `build-demo` für den Demo-Build

- Status: vorgeschlagen
- Datum: 2026-12-14
- Betrifft: REQ-020

## Kontext
REQ-020 verlangt eine App, die ohne Backend, Netz und Secrets läuft und nur beim Bauen ausdrücklich eingeschaltet wird (`--dart-define=DIGIRO_DEMO=true`). Nach CLAUDE.md rufen weder Claude noch CI Stack-Befehle direkt auf, sondern nur Make-Targets. Ein späterer Ablauf (Vorab-Version mit Demo-APK pro Pull Request) und die manuelle Prüfung auf einem Gerät brauchen deshalb ein eigenes Target.

Betrachtet:
1. Den Schalter in `make build` aufnehmen: dann wäre jede gebaute APK eine Demo; verletzt REQ-020 K1.
2. Variable am bestehenden Target (`make build DEMO=true`): ein Tippfehler oder eine vergessene Variable baut still die andere Art.
3. Eigenes Target `build-demo`.

## Entscheidung
Möglichkeit 3. `make build-demo` baut die Android-APK mit `--release --dart-define=DIGIRO_DEMO=true`, ohne `DIGIRO_API_URL` und ohne Secrets. Es ist nicht Teil von `make check`; `make build` bleibt unverändert. Kein iOS-Demo-Target, solange es keine signierten iOS-Builds gibt.

## Konsequenzen
- Keine Prüfung wird gelockert (Artikel 10): `check` ruft dieselben Targets wie bisher.
- Die APK des Targets ist mit dem Debug-Schlüssel signiert wie heute `build`; Demo- und echte APK können sich gegenseitig ersetzen. Die Daten bleiben durch getrennte Speicherbereiche geschützt (REQ-020 K25). Eine eigene App-Kennung ist erst mit einer Store-Veröffentlichung geplant.
- CLAUDE.md nennt das Target in der Befehlsliste.
