package eu.digiro.backend.versand

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds
import kotlin.time.toJavaDuration

/**
 * SMS über die HTTP-API des Anbieters (ADR 0004). Das genaue Anbieterformat steht erst nach der Anbieterwahl
 * fest; bis dahin: JSON mit `to` und `text`, Schlüssel als Bearer-Token.
 */
class SmsApiVersand(
    private val apiUrl: URI,
    private val schluessel: String,
    private val zeitgrenze: Duration = 3.seconds,
) {
    private val client: HttpClient =
        HttpClient
            .newBuilder()
            .connectTimeout(zeitgrenze.toJavaDuration())
            .followRedirects(HttpClient.Redirect.NEVER)
            .build()

    suspend fun sende(
        an: String,
        text: String,
    ) {
        try {
            val anfrage =
                HttpRequest
                    .newBuilder(apiUrl)
                    .timeout(zeitgrenze.toJavaDuration())
                    .header("Content-Type", "application/json")
                    .header("Authorization", "Bearer $schluessel")
                    .POST(
                        HttpRequest.BodyPublishers.ofString(
                            buildJsonObject {
                                put("to", an)
                                put("text", text)
                            }.toString(),
                        ),
                    ).build()
            val antwort =
                withContext(Dispatchers.IO) { client.send(anfrage, HttpResponse.BodyHandlers.discarding()) }
            if (antwort.statusCode() !in HTTP_OK_BEREICH) {
                error("SMS-Anbieter antwortete mit Status ${antwort.statusCode()}")
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            throw VersandFehler("sms", e)
        }
    }

    private companion object {
        val HTTP_OK_BEREICH = 200..299
    }
}
