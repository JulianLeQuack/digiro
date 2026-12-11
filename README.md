# Digiro

Open-Source-App für digitale Zahlungen in Europa (Android und iOS), als Alternative zu PayPal. Geld geht per SEPA-Echtzeitüberweisung direkt vom eigenen Girokonto an den Empfänger; Digiro verwahrt kein Kundengeld.

> Status: frühe Entwicklung. Noch keine Zahlungsfunktionen.

## Aufbau
- `app/`: Flutter-App für Android und iOS
- `backend/`: Kotlin/Ktor-Backend, spricht mit dem lizenzierten Zahlungsanbieter
- `specs/`: Produktbild, Anforderungen und Architekturentscheidungen

## Entwickeln
Voraussetzungen: Flutter 3.50, JDK 21, für Android-Builds das Android-SDK, für iOS-Builds macOS mit Xcode.

```
make setup   # Abhängigkeiten aus den Lockfiles
make check   # Specs, Lint, Format, Tests, Akzeptanztests, Build
```

Wie Änderungen ablaufen, steht in `CLAUDE.md` und `specs/README.md`.
