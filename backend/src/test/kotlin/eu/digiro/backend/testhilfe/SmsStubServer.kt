package eu.digiro.backend.testhilfe

import io.ktor.http.HttpStatusCode
import io.ktor.server.application.install
import io.ktor.server.engine.EmbeddedServer
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.request.header
import io.ktor.server.request.httpMethod
import io.ktor.server.request.receiveText
import io.ktor.server.request.uri
import io.ktor.server.response.respondText
import io.ktor.server.routing.route
import io.ktor.server.routing.routing
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.time.Duration
import kotlin.time.Duration.Companion.ZERO

/** Eine beim SMS-Anbieter (Stub) angekommene Anfrage, roh. */
data class SmsAnfrage(
    val methode: String,
    val uri: String,
    val kopfzeilen: Map<String, String>,
    val body: String,
) {
    /** Alles, was die Anfrage transportiert (Adresse, Kopfzeilen, Inhalt), für Prüfungen ohne Anbieterformat. */
    val alles: String get() = "$uri\n${kopfzeilen.values.joinToString("\n")}\n$body"
}

/**
 * Ktor-Stub des SMS-Anbieters. Das genaue Anbieterformat steht erst nach der Anbieterwahl fest (ADR 0004);
 * der Stub prüft deshalb nur, ob die Anfrage Nummer, Text und Schlüssel überhaupt übermittelt.
 */
class SmsStubServer : AutoCloseable {
    @Volatile var antwort: HttpStatusCode = HttpStatusCode.OK

    @Volatile var verzoegerung: Duration = ZERO
    val anfragen = CopyOnWriteArrayList<SmsAnfrage>()

    private val server: EmbeddedServer<*, *> =
        embeddedServer(Netty, port = 0) {
            routing {
                route("{...}") {
                    handle {
                        val rohKopf =
                            call.request.headers
                                .entries()
                                .associate { it.key to it.value.joinToString(",") }
                        anfragen += SmsAnfrage(call.request.httpMethod.value, call.request.uri, rohKopf, call.receiveText())
                        if (verzoegerung > ZERO) delay(verzoegerung)
                        call.respondText("{}", status = antwort)
                    }
                }
            }
        }.also { it.start() }

    val url: String get() = "http://localhost:${runBlocking {
        server.engine
            .resolvedConnectors()
            .first()
            .port
    }}/sms"

    override fun close() {
        server.stop(0, 0)
    }
}
