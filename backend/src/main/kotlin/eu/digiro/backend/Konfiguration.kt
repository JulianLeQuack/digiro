package eu.digiro.backend

import eu.digiro.backend.versand.Nachrichtenversand
import java.time.Clock
import javax.sql.DataSource
import kotlin.time.Duration

// Stummel nach specs/features/konto/design.md (T0e); die Umsetzung folgt in T26.

data class RechtstextFassung(
    val version: String,
    val url: String,
)

data class Rechtstexte(
    val nutzungsbedingungen: RechtstextFassung,
    val datenschutz: RechtstextFassung,
)

/** Alles, was `Application.module` von außen bekommt. */
class Abhaengigkeiten(
    val datenquelle: DataSource,
    val clock: Clock,
    val versand: Nachrichtenversand,
    val hmacSchluessel: ByteArray,
    val oeffentlicheUrl: String,
    val rechtstexte: Rechtstexte,
    val versandbudget: Duration,
    val mindestantwortzeit: Duration,
)

object Konfiguration {
    /** Liest Umgebungsvariablen; fehlt eine Pflichtvariable, bricht der Start mit deren Namen ab. */
    fun ausUmgebung(): Abhaengigkeiten = TODO("T26")
}
