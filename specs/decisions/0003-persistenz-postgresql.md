# 0003: PostgreSQL ab dem ersten Feature, Tests gegen eingebettetes PostgreSQL

- Status: akzeptiert
- Datum: 2026-12-11
- Betrifft: REQ-001, REQ-002, REQ-003, REQ-019 (später alle Features mit Daten)

## Kontext
Mit Konto und Anmeldung braucht das Backend erstmals dauerhafte Daten: Konten, Gerätebindungen, laufende Registrierungen, Codes, Versandgrenzen, Sperr-Links. Die Spec verlangt Eindeutigkeit von E-Mail-Adresse und Mobilnummer auch bei gleichzeitigen Registrierungen (REQ-001 K4, K25), höchstens ein gebundenes Gerät auch bei gleichzeitiger Anmeldung (REQ-019 K3, K9) und das Löschen nicht abgeschlossener Registrierungen nach 24 Stunden (REQ-001 K27). `product.md` sieht PostgreSQL "später" vor. Artikel 6 verlangt Tests gegen eine echte Datenbank, wo das möglich ist. In der Entwicklungsumgebung läuft kein Docker-Daemon; in der CI (GitHub, Ubuntu) schon.

Betrachtete Möglichkeiten:
1. Daten nur im Speicher des Backends: keine Abhängigkeit, aber jeder Neustart löscht alle Konten; Eindeutigkeit und Sperren gegen Nebenläufigkeit müssten selbst gebaut und beim Umstieg neu gebaut werden.
2. PostgreSQL jetzt, Tests mit Testcontainers: echte Datenbank, braucht aber Docker, läuft also nicht in jeder Entwicklungsumgebung; `make check` wäre dort nicht grün.
3. PostgreSQL jetzt, Tests mit eingebettetem PostgreSQL (zonky): echte PostgreSQL-Binärdateien als Maven-Artefakt, startet ohne Docker unter Linux und macOS.

## Entscheidung
Möglichkeit 3.
- Laufzeit: `org.postgresql:postgresql` 42.7.15 (JDBC-Treiber), `org.flywaydb:flyway-core` und `org.flywaydb:flyway-database-postgresql` 13.14.0 (Migrationen als SQL-Dateien in `backend/src/main/resources/db/migration/`).
- Zugriff mit einfachem JDBC über `javax.sql.DataSource` (`PGSimpleDataSource`), kein ORM, kein Verbindungspool. Ein Pool kommt per eigenem ADR, wenn Last es zeigt.
- Tests: `io.zonky.test:embedded-postgres` 2.2.3 mit PostgreSQL-Binärdateien 18.7.0 (`embedded-postgres-binaries-bom`), eine Instanz pro Test-JVM, jede Testklasse mit eigener Datenbank oder geleerten Tabellen.
- Zielversion im Betrieb: PostgreSQL 18, verwaltet bei einem Hoster in der EU (Artikel 13). Zugangsdaten nur als Umgebungsvariablen (`DIGIRO_DATENBANK_URL`, `DIGIRO_DATENBANK_BENUTZER`, `DIGIRO_DATENBANK_PASSWORT`).
- Versionen am 2026-12-11 gegen Maven Central geprüft.

## Konsequenzen
- Eindeutigkeit und Nebenläufigkeit über Constraints, `SELECT … FOR UPDATE` und `pg_advisory_xact_lock`, ohne eigenen Sperrcode.
- Backend-Tests werden langsamer (Start der Datenbank einige Sekunden pro Test-JVM) und laden beim ersten Lauf die Binärdateien (rund 10 MB pro Plattform) aus Maven Central; sie stehen im Lockfile und werden vom CVE-Scan erfasst.
- Wer das Backend lokal startet, braucht ein PostgreSQL; Anleitung kommt in die Entwickler-Doku.
- `backend/gradle.lockfile` wird mit `./gradlew dependencies --write-locks` aktualisiert.
- Folge-Features (Bankkonto, Verlauf) nutzen dieselbe Datenbank und dieselbe Art der Migration.
