package eu.digiro.backend.datenbank

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.flywaydb.core.Flyway
import java.sql.Connection
import javax.sql.DataSource

object Datenbank {
    /** Legt das Schema an bzw. führt fehlende Migrationen aus (Flyway, `db/migration`). */
    fun migriere(datenquelle: DataSource) {
        Flyway
            .configure()
            .dataSource(datenquelle)
            .locations("classpath:db/migration")
            .load()
            .migrate()
    }
}

/** Führt [block] in einer Transaktion auf einem IO-Thread aus: Commit bei Erfolg, sonst Rollback und Weitergabe. */
suspend fun <T> DataSource.transaktion(block: (Connection) -> T): T =
    withContext(Dispatchers.IO) {
        connection.use { c ->
            c.autoCommit = false
            try {
                val ergebnis = block(c)
                c.commit()
                ergebnis
            } catch (e: Throwable) {
                runCatching { c.rollback() }
                throw e
            }
        }
    }
