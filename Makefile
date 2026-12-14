# Befehlsvertrag des Projekts: Claude, CI und Menschen rufen nur diese Targets auf.
# Zwei Teile: app/ (Flutter, Android und iOS) und backend/ (Kotlin, Ktor).
.RECIPEPREFIX = >
.PHONY: setup lint format-check test acceptance build build-demo build-ios spec-check check

FLUTTER ?= flutter
GRADLE = cd backend && ./gradlew --no-daemon --console=plain
COVERAGE_MIN = 80

setup:          ## Abhängigkeiten installieren (reproduzierbar, aus den Lockfiles)
> cd app && $(FLUTTER) pub get --enforce-lockfile
> $(GRADLE) dependencies -q > /dev/null

lint:           ## statische Analyse inkl. Typprüfung, Warnungen sind Fehler
> cd app && $(FLUTTER) analyze --fatal-infos --fatal-warnings
> $(GRADLE) ktlintCheck compileKotlin compileTestKotlin

format-check:   ## Formatierung prüfen, ohne zu ändern
> cd app && dart format --output=none --set-exit-if-changed lib test
> $(GRADLE) ktlintCheck

test:           ## Unit-, Eigenschafts- und Integrationstests, mit Coverage-Grenze
> cd app && $(FLUTTER) test --coverage test/unit
> python3 scripts/check_coverage.py app/coverage/lcov.info $(COVERAGE_MIN)
> $(GRADLE) test koverVerify

acceptance:     ## Akzeptanztests: Nutzerszenarien aus den Specs (Widget-Tests der App, API-Tests des Backends)
> cd app && $(FLUTTER) test test/acceptance
> $(GRADLE) acceptanceTest

build:          ## auslieferbare Artefakte bauen (Android-APK braucht das Android-SDK)
> $(GRADLE) buildFatJar
> cd app && $(FLUTTER) build apk --release

build-demo:     ## Demo-APK ohne Backend und ohne Secrets (REQ-020), braucht das Android-SDK; nicht Teil von check
> cd app && $(FLUTTER) build apk --release --dart-define=DIGIRO_DEMO=true

build-ios:      ## iOS-Build ohne Signierung, nur auf macOS (läuft in der CI)
> cd app && $(FLUTTER) build ios --release --no-codesign

spec-check:     ## Specs gültig, jedes aktive Requirement und jeder behobene Bug hat einen Test
> @python3 scripts/check_specs.py
> @python3 -m unittest discover -s scripts/tests -q

check: spec-check lint format-check test acceptance build  ## alles, was vor einem PR grün sein muss
