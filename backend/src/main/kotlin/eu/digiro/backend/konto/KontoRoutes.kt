package eu.digiro.backend.konto

import io.ktor.http.ContentType
import io.ktor.http.HttpStatusCode
import io.ktor.server.application.ApplicationCall
import io.ktor.server.auth.authenticate
import io.ktor.server.auth.principal
import io.ktor.server.request.receiveParameters
import io.ktor.server.response.header
import io.ktor.server.response.respondText
import io.ktor.server.routing.Route
import io.ktor.server.routing.delete
import io.ktor.server.routing.get
import io.ktor.server.routing.post

internal const val GERAET_AUTH = "geraet"

/** Die Routen aus design.md, Abschnitt "HTTP-API"; die Logik steckt in [KontoDienst] und [Sperrseite]. */
fun Route.kontoRoutes(
    dienst: KontoDienst,
    sperrseite: Sperrseite,
) {
    get("/v1/rechtstexte") { call.antwort(dienst.rechtstexte()) }
    post("/v1/registrierungen") { call.antwort(dienst.registriere(call.jsonBody())) }
    post("/v1/anmeldungen") { call.antwort(dienst.anmelden(call.jsonBody())) }
    post("/v1/vorgaenge/{id}/codes") { call.antwort(dienst.neuerCode(call.parameters["id"].orEmpty(), call.jsonBody())) }
    post("/v1/vorgaenge/{id}/bestaetigungen") { call.antwort(dienst.bestaetige(call.parameters["id"].orEmpty(), call.jsonBody())) }
    post("/v1/vorgaenge/{id}/abschluss") { call.antwort(dienst.schliesseAb(call.parameters["id"].orEmpty(), call.jsonBodyOderLeer())) }
    post("/v1/sperrlinks") { call.antwort(dienst.sperrlinkAnfordern(call.jsonBody())) }

    authenticate(GERAET_AUTH) {
        get("/v1/konto") { call.antwort(dienst.konto(call.principal<GeraetPrincipal>() ?: error("kein Gerät"))) }
        delete("/v1/geraet") { call.antwort(dienst.loeseBindung(call.principal<GeraetPrincipal>() ?: error("kein Gerät"), false)) }
        post("/v1/geraet/sperre") { call.antwort(dienst.loeseBindung(call.principal<GeraetPrincipal>() ?: error("kein Gerät"), true)) }
    }

    get("/sperren") { call.sperrseite(sperrseite.zeige(call.request.queryParameters["t"]), call.request.queryParameters["t"]) }
    post("/sperren") {
        val token =
            try {
                call.receiveParameters()["t"]
            } catch (_: io.ktor.server.plugins.BadRequestException) {
                null
            } catch (_: io.ktor.server.plugins.UnsupportedMediaTypeException) {
                null
            }
        call.sperrseite(sperrseite.sperre(token), token)
    }
}

private suspend fun ApplicationCall.sperrseite(
    art: Seite,
    token: String?,
) {
    response.header("Content-Security-Policy", "default-src 'none'; form-action 'self'; frame-ancestors 'none'")
    response.header("Referrer-Policy", "no-referrer")
    response.header("Cache-Control", "no-store")
    response.header("X-Content-Type-Options", "nosniff")
    respondText(Sperrseite.html(art, token), ContentType.Text.Html, HttpStatusCode.OK)
}
