package eu.digiro.backend.testhilfe

import eu.digiro.backend.versand.Nachricht
import io.ktor.client.HttpClient
import io.ktor.client.request.delete
import io.ktor.client.request.forms.submitForm
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.HttpResponse
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.Headers
import io.ktor.http.HttpHeaders
import io.ktor.http.contentType
import io.ktor.http.parameters
import kotlinx.coroutines.delay
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.util.UUID
import kotlin.time.Duration.Companion.seconds

class Antwort(
    val status: Int,
    val text: String,
    val kopfzeilen: Headers,
    val dauerNanos: Long = 0,
) {
    val json: JsonObject? by lazy { runCatching { Json.parseToJsonElement(text).jsonObject }.getOrNull() }

    fun text(schluessel: String): String? = json?.get(schluessel)?.jsonPrimitive?.content

    fun feld(name: String): String? = (json?.get("felder") as? JsonObject)?.get(name)?.jsonPrimitive?.content

    override fun toString(): String = "Antwort($status, $text)"
}

class Konto(
    val vorgangId: String,
    val token: String,
    val email: String,
    val mobilnummer: String,
)

fun objekt(vararg paare: Pair<String, Any?>): JsonObject =
    buildJsonObject {
        paare.forEach { (k, v) ->
            when (v) {
                null -> put(k, kotlinx.serialization.json.JsonNull)
                is Boolean -> put(k, JsonPrimitive(v))
                is Number -> put(k, JsonPrimitive(v))
                is JsonElement -> put(k, v)
                else -> put(k, JsonPrimitive(v.toString()))
            }
        }
    }

/** Die API als Domänenschritte; jeder Aufruf geht über HTTP in die echte Anwendung. */
class Szenario(
    val env: TestUmgebung,
    val client: HttpClient,
) {
    suspend fun senden(
        methode: String,
        pfad: String,
        body: JsonObject? = null,
        token: String? = null,
    ): Antwort {
        val start = System.nanoTime()
        val r: HttpResponse =
            when (methode) {
                "GET" -> {
                    client.get(pfad) { token?.let { header(HttpHeaders.Authorization, "Bearer $it") } }
                }

                "DELETE" -> {
                    client.delete(pfad) { token?.let { header(HttpHeaders.Authorization, "Bearer $it") } }
                }

                else -> {
                    client.post(pfad) {
                        token?.let { header(HttpHeaders.Authorization, "Bearer $it") }
                        if (body != null) {
                            contentType(ContentType.Application.Json)
                            setBody(body.toString())
                        }
                    }
                }
            }
        val text = r.bodyAsText()
        return Antwort(r.status.value, text, r.headers, System.nanoTime() - start)
    }

    suspend fun rohePost(
        pfad: String,
        text: String,
    ): Antwort {
        val r =
            client.post(pfad) {
                contentType(ContentType.Application.Json)
                setBody(text)
            }
        return Antwort(r.status.value, r.bodyAsText(), r.headers)
    }

    suspend fun formular(
        pfad: String,
        feld: String,
        wert: String,
    ): Antwort {
        val r = client.submitForm(pfad, parameters { append(feld, wert) })
        return Antwort(r.status.value, r.bodyAsText(), r.headers)
    }

    suspend fun seite(pfad: String): Antwort = senden("GET", pfad)

    fun registrierungBody(
        vorname: String = "Anna-Lena",
        nachname: String = "O'Brien",
        email: String = "anna@example.org",
        mobilnummer: String = "+4915112345678",
        ueberschreibe: Map<String, Any?> = emptyMap(),
    ): JsonObject {
        val basis =
            linkedMapOf<String, Any?>(
                "vorname" to vorname,
                "nachname" to nachname,
                "email" to email,
                "mobilnummer" to mobilnummer,
                "volljaehrig" to true,
                "zustimmungNutzungsbedingungen" to true,
                "zustimmungDatenschutz" to true,
                "nutzungsbedingungenVersion" to env.rechtstexte.nutzungsbedingungen.version,
                "datenschutzVersion" to env.rechtstexte.datenschutz.version,
            )
        basis.putAll(ueberschreibe)
        return objekt(*basis.map { it.key to it.value }.toTypedArray())
    }

    suspend fun registriere(body: JsonObject = registrierungBody()): Antwort = senden("POST", "/v1/registrierungen", body)

    suspend fun melde(email: String): Antwort = senden("POST", "/v1/anmeldungen", objekt("email" to email))

    suspend fun neuerCode(
        vorgangId: String,
        kanal: String,
    ): Antwort = senden("POST", "/v1/vorgaenge/$vorgangId/codes", objekt("kanal" to kanal))

    suspend fun bestaetige(
        vorgangId: String,
        kanal: String,
        code: String,
    ): Antwort = senden("POST", "/v1/vorgaenge/$vorgangId/bestaetigungen", objekt("kanal" to kanal, "code" to code))

    suspend fun schliesseAb(
        vorgangId: String,
        nutzungsbedingungen: String? = env.rechtstexte.nutzungsbedingungen.version,
        datenschutz: String? = env.rechtstexte.datenschutz.version,
    ): Antwort =
        senden(
            "POST",
            "/v1/vorgaenge/$vorgangId/abschluss",
            if (nutzungsbedingungen == null) {
                objekt()
            } else {
                objekt("nutzungsbedingungenVersion" to nutzungsbedingungen, "datenschutzVersion" to datenschutz)
            },
        )

    suspend fun konto(token: String?): Antwort = senden("GET", "/v1/konto", token = token)

    suspend fun abmelden(token: String?): Antwort = senden("DELETE", "/v1/geraet", token = token)

    suspend fun sperre(token: String?): Antwort = senden("POST", "/v1/geraet/sperre", token = token)

    suspend fun sperrLinkAnfordern(email: String): Antwort = senden("POST", "/v1/sperrlinks", objekt("email" to email))

    fun vorgangId(a: Antwort): String = a.text("vorgangId") ?: error("keine vorgangId in $a")

    /** Bestätigt beide Codes aus der Attrappe. */
    suspend fun bestaetigeBeide(
        vorgangId: String,
        email: String,
        mobilnummer: String,
    ) {
        val e = bestaetige(vorgangId, "email", env.versand.emailCodeAn(email) ?: error("kein E-Mail-Code"))
        check(e.status == 200) { "E-Mail-Code abgelehnt: $e" }
        val s = bestaetige(vorgangId, "sms", env.versand.smsCodeAn(mobilnummer) ?: error("kein SMS-Code"))
        check(s.status == 200) { "SMS-Code abgelehnt: $s" }
    }

    /** Volle Registrierung über die API; stellt die Uhr vorher um 61 Sekunden vor (60-Sekunden-Regel). */
    suspend fun legeKontoAn(
        email: String = "anna@example.org",
        mobilnummer: String = "+4915112345678",
        vorname: String = "Anna-Lena",
        nachname: String = "O'Brien",
    ): Konto {
        env.uhr.vor(61.seconds)
        val r = registriere(registrierungBody(vorname, nachname, email, mobilnummer))
        check(r.status == 202) { "Registrierung abgelehnt: $r" }
        val id = vorgangId(r)
        bestaetigeBeide(id, email, mobilnummer)
        val a = schliesseAb(id)
        check(a.status == 201) { "Abschluss abgelehnt: $a" }
        return Konto(id, a.text("geraeteToken")!!, email, mobilnummer)
    }

    /** Volle Anmeldung (Gerät neu binden); Uhr vorher um 61 Sekunden vor. */
    suspend fun bindeNeu(konto: Konto): String {
        env.uhr.vor(61.seconds)
        val r = melde(konto.email)
        check(r.status == 202) { "Anmeldung abgelehnt: $r" }
        val id = vorgangId(r)
        bestaetigeBeide(id, konto.email, konto.mobilnummer)
        val a = schliesseAb(id, null)
        check(a.status == 201) { "Abschluss abgelehnt: $a" }
        return a.text("geraeteToken")!!
    }

    /** Legt einen fertig bestätigten Vorgang direkt in der Datenbank an (für Nebenläufigkeit ohne Versandgrenzen). */
    fun vorgangDirekt(
        art: String,
        kontoId: String? = null,
        email: String? = null,
        mobilnummer: String? = null,
        vorname: String? = "Anna",
        nachname: String? = "Beispiel",
        emailBestaetigt: Boolean = true,
        smsBestaetigt: Boolean = true,
    ): String {
        val id = UUID.randomUUID()
        env.ausfuehren(
            "INSERT INTO vorgang (id, art, konto_id, vorname, nachname, email, mobilnummer, " +
                "email_bestaetigt, sms_bestaetigt, erstellt_am) " +
                "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            id,
            art,
            kontoId?.let { UUID.fromString(it) },
            if (art == "anmeldung") null else vorname,
            if (art == "anmeldung") null else nachname,
            if (art == "anmeldung") null else email,
            if (art == "anmeldung") null else mobilnummer,
            emailBestaetigt,
            smsBestaetigt,
            java.sql.Timestamp.from(env.uhr.instant()),
        )
        return id.toString()
    }

    fun kontoId(email: String): String =
        env.abfrage("SELECT id FROM konto WHERE email = ?", email) {
            it.next()
            it.getString(1)
        }

    /** Wartet auf eine im Hintergrund versendete Nachricht eines Typs und liefert sie. */
    suspend inline fun <reified T : Nachricht> warteAuf(anzahl: Int = 1): List<T> {
        env.versand.warteBis { env.versand.alle<T>().size >= anzahl }
        return env.versand.alle<T>()
    }

    suspend fun kurzWarten() = delay(300)

    companion object {
        private val TOKEN = Regex("[?&]t=([A-Za-z0-9_-]+)")

        fun tokenAusLink(link: String): String = TOKEN.find(link)?.groupValues?.get(1) ?: error("kein Token im Link")
    }
}

/** Ein Code, der garantiert nicht [code] ist. */
fun anderer(code: String): String = if (code == "000000") "000001" else "000000"
