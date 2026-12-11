package eu.digiro.backend.konto

import java.time.Duration
import java.time.Instant

enum class Grund { FRIST, LIMIT }

sealed interface Versandpruefung {
    data object Erlaubt : Versandpruefung

    data class Warten(
        val grund: Grund,
        val bis: Instant,
    ) : Versandpruefung
}

private val FRIST: Duration = Duration.ofSeconds(60)
private val FENSTER: Duration = Duration.ofMinutes(60)
private const val MAX_IM_FENSTER = 5

/**
 * Reine Funktion, REQ-001 K17, K18: 60 Sekunden Abstand, höchstens 5 Nachrichten in 60 Minuten.
 * `Warten.bis` ist der früheste Zeitpunkt, zu dem der Versand wieder erlaubt wäre.
 */
fun pruefeVersand(
    bisher: List<Instant>,
    jetzt: Instant,
): Versandpruefung {
    val fristEnde = bisher.maxOrNull()?.plus(FRIST)?.takeIf { it.isAfter(jetzt) }
    val imFenster = bisher.filter { it.plus(FENSTER).isAfter(jetzt) }.sorted()
    val limitEnde = if (imFenster.size >= MAX_IM_FENSTER) imFenster[imFenster.size - MAX_IM_FENSTER].plus(FENSTER) else null
    return when {
        limitEnde != null && (fristEnde == null || !limitEnde.isBefore(fristEnde)) -> Versandpruefung.Warten(Grund.LIMIT, limitEnde)
        fristEnde != null -> Versandpruefung.Warten(Grund.FRIST, fristEnde)
        else -> Versandpruefung.Erlaubt
    }
}
