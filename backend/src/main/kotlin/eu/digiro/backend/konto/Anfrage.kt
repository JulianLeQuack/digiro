package eu.digiro.backend.konto

import io.ktor.http.ContentType
import io.ktor.http.HttpStatusCode
import io.ktor.server.application.ApplicationCall
import io.ktor.server.request.contentLength
import io.ktor.server.request.receiveChannel
import io.ktor.server.response.respond
import io.ktor.server.response.respondText
import io.ktor.utils.io.readBuffer
import kotlinx.io.readByteArray
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** Ungültiges JSON, fehlendes Feld oder falscher Typ. Trägt bewusst keine Eingabe, damit nichts im Log landet. */
class AnfrageFehler : Exception("Anfrage ungültig")

/** Anfragekörper größer als [MAX_KOERPER] Byte (413). Trägt bewusst keine Eingabe. */
class AnfrageZuGross : Exception("Anfrage zu groß")

/** Höchste Größe eines Anfragekörpers; alle Körper der API sind kleine JSON-Objekte. */
const val MAX_KOERPER = 16 * 1024

/** Antwort einer Route: Status und optional ein JSON-Objekt. */
class Resp(
    val status: HttpStatusCode,
    val body: JsonObject? = null,
)

internal fun fehler(
    status: HttpStatusCode,
    code: String,
    zusatz: kotlinx.serialization.json.JsonObjectBuilder.() -> Unit = {},
): Resp =
    Resp(
        status,
        buildJsonObject {
            put("fehler", code)
            zusatz()
        },
    )

internal suspend fun ApplicationCall.antwort(r: Resp) {
    val body = r.body
    if (body == null) {
        respond(r.status)
    } else {
        respondText(body.toString(), ContentType.Application.Json, r.status)
    }
}

private fun parseObjekt(text: String): JsonObject =
    try {
        Json.parseToJsonElement(text) as? JsonObject ?: throw AnfrageFehler()
    } catch (_: SerializationException) {
        throw AnfrageFehler()
    } catch (_: IllegalArgumentException) {
        throw AnfrageFehler()
    }

/** Liest den Körper als UTF-8, höchstens [MAX_KOERPER] Byte; mehr ergibt [AnfrageZuGross], ohne alles zu lesen. */
private suspend fun ApplicationCall.koerperText(): String {
    val angekuendigt = request.contentLength()
    if (angekuendigt != null && angekuendigt > MAX_KOERPER) throw AnfrageZuGross()
    val bytes = receiveChannel().readBuffer(MAX_KOERPER + 1L).readByteArray()
    if (bytes.size > MAX_KOERPER) throw AnfrageZuGross()
    return bytes.decodeToString()
}

internal suspend fun ApplicationCall.jsonBody(): JsonObject = parseObjekt(koerperText())

/** Wie [jsonBody], aber ein leerer Körper gilt als `{}`. */
internal suspend fun ApplicationCall.jsonBodyOderLeer(): JsonObject {
    val text = koerperText()
    return if (text.isBlank()) JsonObject(emptyMap()) else parseObjekt(text)
}

internal fun JsonObject.text(schluessel: String): String = textOderNull(schluessel) ?: throw AnfrageFehler()

internal fun JsonObject.textOderNull(schluessel: String): String? {
    val wert = this[schluessel] ?: return null
    if (wert !is JsonPrimitive || !wert.isString) throw AnfrageFehler()
    return wert.content
}

internal fun JsonObject.bool(schluessel: String): Boolean {
    val wert = this[schluessel] as? JsonPrimitive ?: throw AnfrageFehler()
    if (wert.isString) throw AnfrageFehler()
    return wert.content.toBooleanStrictOrNull() ?: throw AnfrageFehler()
}
