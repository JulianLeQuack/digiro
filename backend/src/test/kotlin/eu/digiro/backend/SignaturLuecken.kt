package eu.digiro.backend

import io.ktor.server.application.Application

// Testseitiger Platzhalter für eine Signatur, die der Stummel-Commit (T0e) nicht enthält.
// IMPLEMENTER (T26): Diese Datei LÖSCHEN, sobald `Application.module(abh: Abhaengigkeiten)` im
// Produktivcode steht (sonst "conflicting overloads"). Bis dahin scheitern alle Integrationstests
// hier mit NotImplementedError, also aus dem richtigen Grund.
@Suppress("UNUSED_PARAMETER")
fun Application.module(abh: Abhaengigkeiten): Unit = throw NotImplementedError("T26: Application.module(abh) fehlt")
