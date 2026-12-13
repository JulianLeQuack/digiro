package eu.digiro.backend

import eu.digiro.backend.datenbank.Datenbank
import eu.digiro.backend.konto.AnfrageFehler
import eu.digiro.backend.konto.AnfrageZuGross
import eu.digiro.backend.konto.Aufraeumen
import eu.digiro.backend.konto.GERAET_AUTH
import eu.digiro.backend.konto.KontoDienst
import eu.digiro.backend.konto.Sperrseite
import eu.digiro.backend.konto.antwort
import eu.digiro.backend.konto.fehler
import eu.digiro.backend.konto.kontoRoutes
import io.ktor.http.ContentType
import io.ktor.http.HttpStatusCode
import io.ktor.http.content.TextContent
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.Application
import io.ktor.server.application.ApplicationCallPipeline
import io.ktor.server.application.ApplicationStopped
import io.ktor.server.application.call
import io.ktor.server.application.install
import io.ktor.server.auth.Authentication
import io.ktor.server.auth.UnauthorizedResponse
import io.ktor.server.auth.bearer
import io.ktor.server.auth.parseAuthorizationHeader
import io.ktor.server.plugins.BadRequestException
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.request.path
import io.ktor.server.response.ApplicationSendPipeline
import io.ktor.server.response.respond
import io.ktor.server.routing.get
import io.ktor.server.routing.routing
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import org.slf4j.LoggerFactory
import java.sql.SQLException
import kotlin.time.Duration.Companion.minutes

@Serializable
data class Health(
    val status: String,
)

private const val STACK_FRAMES = 5
private const val KONTO_PFAD = "/v1/konto"
private val AUFRAEUM_ABSTAND = 10.minutes

fun Application.module(abh: Abhaengigkeiten) {
    val log = LoggerFactory.getLogger("eu.digiro.backend.Application")
    Datenbank.migriere(abh.datenquelle)
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    monitor.subscribe(ApplicationStopped) { scope.cancel() }
    val dienst = KontoDienst(abh, scope)
    val sperrseite = Sperrseite(abh, scope)

    install(ContentNegotiation) { json() }
    install(Authentication) {
        bearer(GERAET_AUTH) {
            // Eine unlesbare Kopfzeile ist ein nicht gebundenes Gerät (401), kein Fehler der Anfrage.
            authHeader { call ->
                try {
                    call.request.parseAuthorizationHeader()
                } catch (_: BadRequestException) {
                    null
                }
            }
            authenticate { anmeldedaten -> dienst.geraetNachToken(anmeldedaten.token) }
        }
    }

    // Fehler nie mit Eingabe oder Meldung ausgeben oder loggen (Artikel 13): nur Art und Klasse.
    intercept(ApplicationCallPipeline.Monitoring) {
        try {
            proceed()
        } catch (e: CancellationException) {
            throw e
        } catch (_: AnfrageZuGross) {
            call.antwort(fehler(HttpStatusCode.PayloadTooLarge, "anfrage_zu_gross"))
        } catch (_: AnfrageFehler) {
            call.antwort(fehler(HttpStatusCode.BadRequest, "anfrage_ungueltig"))
        } catch (e: SQLException) {
            log.error("Datenbank nicht erreichbar oder Anfrage fehlgeschlagen: SQLState={}", e.sqlState)
            call.antwort(fehler(HttpStatusCode.ServiceUnavailable, "nicht_verfuegbar"))
        } catch (e: Exception) {
            // Nie die Meldung loggen (kann Eingaben enthalten): Klasse und oberste Stack-Frames genügen.
            log.error(
                "Unbehandelter Fehler: {} bei {}",
                e::class.qualifiedName,
                e.stackTrace.take(STACK_FRAMES).joinToString(" <- "),
            )
            call.antwort(fehler(HttpStatusCode.InternalServerError, "intern"))
        }
    }

    // Die Antwort für ein nicht gebundenes Gerät auf GET /v1/konto trägt den Fehlercode (design.md, API-Tabelle).
    sendPipeline.intercept(ApplicationSendPipeline.Before) { nachricht ->
        if (nachricht is UnauthorizedResponse && call.request.path() == KONTO_PFAD) {
            proceedWith(
                TextContent(
                    """{"fehler":"geraet_nicht_gebunden"}""",
                    ContentType.Application.Json,
                    HttpStatusCode.Unauthorized,
                ),
            )
        }
    }

    routing {
        get("/health") { call.respond(HttpStatusCode.OK, Health(status = "ok")) }
        kontoRoutes(dienst, sperrseite)
    }

    scope.launch {
        while (true) {
            delay(AUFRAEUM_ABSTAND)
            try {
                Aufraeumen.einmal(abh.datenquelle, abh.clock)
            } catch (e: SQLException) {
                log.error("Aufräumen fehlgeschlagen: SQLState={}", e.sqlState)
            }
        }
    }
}
