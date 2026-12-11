package eu.digiro.backend.testhilfe

import eu.digiro.backend.Abhaengigkeiten
import eu.digiro.backend.RechtstextFassung
import eu.digiro.backend.Rechtstexte
import eu.digiro.backend.module
import io.ktor.client.HttpClient
import io.ktor.server.testing.testApplication
import java.security.SecureRandom
import java.sql.ResultSet
import javax.sql.DataSource
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds

val TEST_RECHTSTEXTE =
    Rechtstexte(
        nutzungsbedingungen = RechtstextFassung("NB-1", "https://digiro.example/nutzungsbedingungen"),
        datenschutz = RechtstextFassung("DS-1", "https://digiro.example/datenschutz"),
    )

/** Alles, was eine Anwendung im Test braucht: echte Datenbank, feste Uhr, aufzeichnender Versand. */
class TestUmgebung(
    val datenquelle: DataSource = TestDatenbank.neu(),
    val uhr: TestUhr = TestUhr(),
    val versand: AufzeichnenderVersand = AufzeichnenderVersand(),
    val rechtstexte: Rechtstexte = TEST_RECHTSTEXTE,
    val versandbudget: Duration = 100.milliseconds,
    val mindestantwortzeit: Duration = 150.milliseconds,
) {
    val hmacSchluessel: ByteArray = ByteArray(32).also { SecureRandom().nextBytes(it) }

    val abh: Abhaengigkeiten =
        Abhaengigkeiten(
            datenquelle = datenquelle,
            clock = uhr,
            versand = versand,
            hmacSchluessel = hmacSchluessel,
            oeffentlicheUrl = "digiro.example",
            rechtstexte = rechtstexte,
            versandbudget = versandbudget,
            mindestantwortzeit = mindestantwortzeit,
        )

    /** Dieselbe Datenbank und Uhr, andere Konfiguration (z. B. neue Fassung der Rechtstexte). */
    fun mit(rechtstexte: Rechtstexte): TestUmgebung =
        TestUmgebung(datenquelle, uhr, versand, rechtstexte, versandbudget, mindestantwortzeit)

    fun <T> abfrage(
        sql: String,
        vararg parameter: Any?,
        lesen: (ResultSet) -> T,
    ): T =
        datenquelle.connection.use { c ->
            c.prepareStatement(sql).use { s ->
                parameter.forEachIndexed { i, p -> s.setObject(i + 1, p) }
                s.executeQuery().use(lesen)
            }
        }

    fun zahl(
        sql: String,
        vararg parameter: Any?,
    ): Long =
        abfrage(sql, *parameter) {
            it.next()
            it.getLong(1)
        }

    fun ausfuehren(
        sql: String,
        vararg parameter: Any?,
    ): Int =
        datenquelle.connection.use { c ->
            c.prepareStatement(sql).use { s ->
                parameter.forEachIndexed { i, p -> s.setObject(i + 1, p) }
                s.executeUpdate()
            }
        }
}

/** Startet die echte Anwendung (Ktor-Testhost) gegen [umgebung] und führt [block] aus. */
fun <T> mitApi(
    umgebung: TestUmgebung = TestUmgebung(),
    block: suspend Szenario.() -> T,
): T {
    var ergebnis: Result<T>? = null
    testApplication {
        application { module(umgebung.abh) }
        startApplication()
        val client: HttpClient = createClient { followRedirects = false }
        ergebnis = runCatching { Szenario(umgebung, client).block() }
    }
    return ergebnis!!.getOrThrow()
}
