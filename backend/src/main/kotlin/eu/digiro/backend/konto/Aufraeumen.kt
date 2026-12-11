package eu.digiro.backend.konto

import java.time.Clock
import java.time.Duration
import javax.sql.DataSource

/** Löscht Abgelaufenes (REQ-001 K27, design.md "Aufräumjob"): Vorgänge > 24 h, Versand-Einträge > 60 min, Sperr-Links > 30 min. */
object Aufraeumen {
    private val VORGANG: Duration = Duration.ofHours(24)
    private val VERSAND: Duration = Duration.ofMinutes(60)
    private val SPERRLINK: Duration = Duration.ofMinutes(30)

    /** Ein Durchlauf; liefert die Zahl der gelöschten Zeilen. Codes gehen mit ihrem Vorgang (Cascade). */
    fun einmal(
        datenquelle: DataSource,
        clock: Clock,
    ): Int {
        val jetzt = clock.instant()
        return datenquelle.connection.use { c ->
            c.autoCommit = false
            try {
                val n =
                    c.aktualisiere("DELETE FROM vorgang WHERE erstellt_am < ?", jetzt.minus(VORGANG)) +
                        c.aktualisiere("DELETE FROM versand WHERE gesendet_am < ?", jetzt.minus(VERSAND)) +
                        c.aktualisiere("DELETE FROM sperrlink WHERE erstellt_am < ?", jetzt.minus(SPERRLINK))
                c.commit()
                n
            } catch (e: java.sql.SQLException) {
                runCatching { c.rollback() }
                throw e
            }
        }
    }
}
