package eu.digiro.backend.testhilfe

import io.zonky.test.db.postgres.embedded.EmbeddedPostgres
import org.postgresql.ds.PGSimpleDataSource
import java.util.concurrent.atomic.AtomicInteger
import javax.sql.DataSource

/**
 * Echtes, eingebettetes PostgreSQL ohne Docker (ADR 0003). Ein Server je JVM, jede Anfrage
 * bekommt eine eigene, leere Datenbank, damit Tests einander nicht stören.
 */
object TestDatenbank {
    private val server: EmbeddedPostgres by lazy { EmbeddedPostgres.builder().start() }
    private val zaehler = AtomicInteger()

    /** Neue leere Datenbank; das Schema legt Flyway an (beim Start der Anwendung oder im Migrationstest). */
    fun neu(): DataSource {
        val name = "test_${zaehler.incrementAndGet()}_${System.nanoTime()}"
        server.postgresDatabase.connection.use { it.createStatement().use { s -> s.execute("CREATE DATABASE $name") } }
        return PGSimpleDataSource().apply {
            setUrl("jdbc:postgresql://localhost:${server.port}/$name")
            user = "postgres"
            password = "postgres"
        }
    }
}
