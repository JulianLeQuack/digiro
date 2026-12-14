# Digiro

Quelloffene App für Android und iOS, mit der Menschen in Europa Geld per SEPA-Echtzeitüberweisung direkt vom eigenen Girokonto an Personen und Händler senden, als Alternative zu PayPal. Digiro verwahrt kein Kundengeld; Zahlungen laufen über einen lizenzierten Open-Banking-Anbieter (zuerst finAPI). Details in specs/product.md.

## Stack
- `app/`: Flutter 3.50 (Dart 3.14) für Android und iOS. Lint: `very_good_analysis` mit strengen Analyzer-Optionen, Infos und Warnungen sind Fehler. Tests: `flutter_test`, eigenschaftsbasiert mit `kiri_check`. Lockfile: `app/pubspec.lock`.
- `backend/`: Kotlin 2.4 auf JVM 21 (unter 2.4.30, weil CodeQL neuere Versionen nicht unterstützt) mit Ktor 3, Gradle-Wrapper. Lint: ktlint, Compiler-Warnungen sind Fehler. Tests: Kotest, eigenschaftsbasiert mit `kotest-property`, Coverage mit Kover. Lockfile: `backend/gradle.lockfile` (nach Änderung an Abhängigkeiten `./gradlew dependencies --write-locks`).
- Zahlungsanbieter nur im Backend, hinter einer eigenen Schnittstelle (ADR 0002). Die App spricht nur mit dem Backend.
- Flutter-SDK fehlt in frischen Cloud-Umgebungen; `make` nutzt `flutter` aus dem PATH (oder `FLUTTER=/pfad/zu/flutter`).

## Befehle
Alle Befehle laufen über das `Makefile`. Weder Claude noch CI rufen Stack-Befehle direkt auf.
- `make setup`: Abhängigkeiten aus dem Lockfile installieren (immer zuerst)
- `make spec-check`: Specs gültig, Tests für jedes aktive Requirement und jeden behobenen Bug
- `make lint`, `make format-check`: statische Analyse, Formatierung
- `make test`: Unit-, Eigenschafts- und Integrationstests mit Coverage-Grenze
- `make acceptance`: Akzeptanztests (Nutzerszenarien aus den Specs)
- `make build`: Artefakt bauen
- `make build-demo`: Demo-APK ohne Backend und ohne Secrets (REQ-020); nicht Teil von `check`; die CI hängt sie bei jedem PR, der `app/` ändert, an eine Vorab-Version `pr-<nummer>` (`.github/workflows/demo-apk.yml`, nur PRs aus diesem Repository, wird beim Schließen gelöscht); jeder Push auf `main`, der `app/` ändert, und ein manueller Start ersetzen die APK in der festen Vorab-Version `demo-latest` (`.github/workflows/demo-apk-latest.yml`, Link `releases/download/demo-latest/digiro-demo.apk`)
- `make check`: alles zusammen; muss vor jedem PR grün sein

Wie Akzeptanztests in diesem Projekt laufen: App-Szenarien als Flutter-Widget-Tests in `app/test/acceptance/`, Backend-Szenarien als API-Tests gegen die echte Ktor-Anwendung in `backend/src/test/kotlin/eu/digiro/backend/acceptance/`. Nicht automatisiert unter Linux: Tests auf echten Geräten oder Emulatoren, Biometrie und die Weiterleitung zur Bank. Diese laufen manuell oder auf dem Rechner des Nutzers. `make build` baut die Android-APK nur mit Android-SDK (in der CI vorhanden); der iOS-Build (`make build-ios`) läuft nur in der CI auf macOS.
Coverage-Grenze: 80 % Zeilen, getrennt für App und Backend (Senkung nur per ADR)

## Grundlage
Lies vor jeder Arbeit an Specs oder Code `specs/constitution.md`. Sie gilt ausnahmslos. Format und Regeln der Specs stehen in `specs/README.md`.

## Lebenszyklus jeder Änderung
Immer, egal wie klein: **Spec aktualisieren → Test zuerst (rot) → implementieren (grün) → `make check` → PR → CI** (Spec-Check, Change-Scope, Tests, CVE-, Secret- und Code-Scans). Merge nur durch den Menschen.

Wie viel Aufwand dazwischen steckt, richtet sich nach der **Änderungsgröße**. Sie wird am Anfang bestimmt und im PR genannt; der Nutzer kann sie überschreiben ("als S", "als L").

| Größe | Wann | Ablauf | Opus |
|---|---|---|---|
| **S** | Bugfix mit klarer Ursache, kleine Verhaltensänderung, neues Kriterium an bestehendem Requirement; ≤ 3 Produktivdateien, keine neue Abhängigkeit, keine neue Schnittstelle, keine Daten- oder Sicherheitsrelevanz | Der Thread arbeitet allein: Kriterium in `spec.md` bzw. Bug-Datei, Test, Fix, `make check`, Selbstprüfung mit der Liste unten, PR | nein |
| **M** | neues Feature oder Requirement im bestehenden Aufbau | `spec-architect` einmal (Spec + kurzes Design in einem Durchgang), der Thread schreibt Tests und Code selbst, `reviewer` einmal vor dem PR | 2 Aufrufe |
| **L** | neues Teilsystem, neue Abhängigkeit, neue externe Schnittstelle, Datenmodell- oder Migrationsänderung, Login, Berechtigungen, Umgang mit personenbezogenen Daten | voller Ablauf mit allen Agents, Analyse vor dem Code, `tasks.md` | 4 bis 5 Aufrufe |

Im Zweifel die größere Stufe. Stellt sich während der Arbeit heraus, dass eine S-Änderung doch eine L-Bedingung trifft, wechseln.

**Selbstprüfung (S und M, vor dem PR):** Spec-Kriterium vorhanden und Status aktuell · Test nennt die ID und schlug vorher fehl · Fehlerfall getestet · keine neue Abhängigkeit · Eingaben validiert, keine Secrets · keine Tests oder Checks abgeschwächt.

Abläufe als Skills: `/new-requirement` für neue oder geänderte Anforderungen, `/bugfix` für Fehler. Beide bestimmen die Größe selbst.

## Rollen (Subagents in `.claude/agents/`)
- `spec-architect` (Opus): Spec und Design (M: ein Durchgang; L: getrennt mit Klärung und Aufgaben)
- `reviewer` (Opus, nur lesend): Review vor dem PR (M, L), Analyse vor dem Code (nur L)
- `test-engineer`, `implementer` (Sonnet): nur bei L als eigene Agents; bei S und M macht der Thread das selbst, damit nicht jeder Agent den Kontext neu einlesen muss

## Sparsam arbeiten (Pro-Abo)
- Höchstens zwei Threads gleichzeitig; kleine Fragen ohne Thread beantworten.
- Nur die Dateien lesen, die die Änderung betrifft. Die Verfassung ist kurz; Specs anderer Features nur bei Abhängigkeiten öffnen.
- Erst gezielt die betroffenen Tests laufen lassen, `make check` einmal am Ende.
- CI-Fehler auf dem eigenen PR: höchstens zwei Korrekturversuche, dann den Nutzer fragen und den PR nicht weiter beobachten.

## Definition of Done
Spec `active` und aktuell, `make check` grün, Testnachweis im PR, Selbstprüfung (S) bzw. Review (M, L) ohne offene Punkte, CI grün.
