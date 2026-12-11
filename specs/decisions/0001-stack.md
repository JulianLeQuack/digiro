# 0001: Flutter für die App, Kotlin mit Ktor für das Backend

- Status: akzeptiert
- Datum: 2026-12-11
- Betrifft: alle

## Kontext
Digiro braucht Apps für Android und iOS und ein Backend, das die Zugangsdaten zum Zahlungsanbieter hält. Das Team ist klein, der Code soll quelloffen und gut prüfbar sein. Entwicklung läuft überwiegend in Linux-Umgebungen ohne macOS.

## Entscheidung
- App: Flutter (Dart), eine Codebasis für Android und iOS. Lint mit `very_good_analysis` und strengen Analyzer-Optionen, Tests mit `flutter_test`, Eigenschaftstests mit `kiri_check`.
- Backend: Kotlin auf der JVM mit Ktor. Lint mit ktlint und Compiler-Warnungen als Fehler, Tests mit Kotest inklusive `kotest-property`, Coverage mit Kover.
- Abhängigkeiten sind über `app/pubspec.lock` und `backend/gradle.lockfile` festgeschrieben.

## Konsequenzen
- Widget- und Logiktests laufen unter Linux; iOS-Builds nur in der CI auf macOS.
- Flutter hat ein kleineres Ökosystem als React Native; native Bank- oder Biometrie-SDKs brauchen eventuell eigene Plugins.
- Zwei Sprachen (Dart, Kotlin) im Repo. Dafür bleibt die JVM-Welt für Finanz-Bibliotheken nutzbar.
- CodeQL scannt nur das Kotlin-Backend, weil CodeQL Dart nicht unterstützt.
