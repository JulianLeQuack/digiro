package eu.digiro.backend.konto

import java.time.Instant

// Stummel nach specs/features/konto/design.md (T0e); die Umsetzung folgt in T29.

enum class Grund { FRIST, LIMIT }

sealed interface Versandpruefung {
    data object Erlaubt : Versandpruefung

    data class Warten(
        val grund: Grund,
        val bis: Instant,
    ) : Versandpruefung
}

/** Reine Funktion, REQ-001 K17, K18: 60 Sekunden Abstand, höchstens 5 Nachrichten in 60 Minuten. */
@Suppress("UNUSED_PARAMETER")
fun pruefeVersand(
    bisher: List<Instant>,
    jetzt: Instant,
): Versandpruefung = TODO("T29")
