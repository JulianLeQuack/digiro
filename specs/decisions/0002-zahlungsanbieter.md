# 0002: Zahlungen über lizenzierten Anbieter, zuerst finAPI, hinter austauschbarer Schnittstelle

- Status: akzeptiert
- Datum: 2026-12-11
- Betrifft: REQ-004 bis REQ-009

## Kontext
Zahlungsauslösung und Kontoinformation sind nach PSD2 (in Deutschland ZAG) erlaubnispflichtige Zahlungsdienste. Eine eigene Lizenz ist für den Start zu aufwendig. Langfristig soll Digiro in der ganzen EU funktionieren, und die Banken-Abdeckung der Anbieter unterscheidet sich je Land.

## Entscheidung
- Digiro löst Zahlungen und Kontoabfragen über einen lizenzierten Open-Banking-Anbieter aus und verwahrt kein Kundengeld.
- Erster Anbieter ist finAPI (deutscher Anbieter mit BaFin-Lizenz, Schwerpunkt Deutschland und Österreich).
- Das Backend spricht den Anbieter nur über eine eigene Schnittstelle an (Kontoverknüpfung, Saldo, Zahlung auslösen, Status). Die App kennt den Anbieter nicht. Diese Schnittstelle ist eine bewusste Ausnahme von Artikel 7, weil der Anbieterwechsel bzw. weitere Anbieter für andere Länder absehbar und im Produktbild vorgesehen sind, und weil Tests einen Vertragstest gegen diese Schnittstelle brauchen (Artikel 6).
- Entwicklung gegen die finAPI-Sandbox; Zugangsdaten nur als Secrets im Backend.

## Konsequenzen
- Neue Länder kommen über weitere Implementierungen der Schnittstelle hinzu (z. B. Tink, GoCardless, Yapily), ohne App-Änderung.
- Abhängigkeit von Preisen und Verfügbarkeit des Anbieters.
- Vor dem Livegang ist rechtlich zu prüfen, ob Digiro selbst eine Erlaubnis oder Registrierung braucht.
