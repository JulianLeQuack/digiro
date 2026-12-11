package eu.digiro.backend.testhilfe

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.File

/** Ein Beispiel aus `vertraege/konto.json`. */
class VertragsBeispiel(
    val name: String,
    val req: String,
    val methode: String,
    val pfad: String,
    val anfrageBody: JsonObject?,
    val mitToken: Boolean,
    val status: Int,
    val antwortBody: JsonObject?,
)

object Vertraege {
    private fun datei(): File {
        var d: File? = File("").absoluteFile
        while (d != null) {
            val f = File(d, "vertraege/konto.json")
            if (f.exists()) return f
            d = d.parentFile
        }
        error("vertraege/konto.json nicht gefunden")
    }

    fun beispiele(): List<VertragsBeispiel> =
        Json
            .parseToJsonElement(datei().readText())
            .jsonObject["beispiele"]!!
            .jsonArray
            .map {
                val o = it.jsonObject
                val a = o["anfrage"]!!.jsonObject
                val r = o["antwort"]!!.jsonObject
                VertragsBeispiel(
                    name = o["name"]!!.jsonPrimitive.content,
                    req =
                        o["req"]!!
                            .jsonArray
                            .first()
                            .jsonPrimitive.content,
                    methode = a["methode"]!!.jsonPrimitive.content,
                    pfad = a["pfad"]!!.jsonPrimitive.content,
                    anfrageBody = a["body"] as? JsonObject,
                    mitToken = a["token"]?.jsonPrimitive?.content == "true",
                    status = r["status"]!!.jsonPrimitive.content.toInt(),
                    antwortBody = r["body"] as? JsonObject,
                )
            }

    private val FESTE_WERTE = setOf("fehler", "kanal", "grund")

    private fun typ(e: JsonElement): String =
        when (e) {
            is JsonObject -> {
                "objekt"
            }

            is JsonArray -> {
                "liste"
            }

            JsonNull -> {
                "null"
            }

            is JsonPrimitive -> {
                if (e.isString) {
                    "text"
                } else if (e.content == "true" || e.content == "false") {
                    "bool"
                } else {
                    "zahl"
                }
            }
        }

    /** Struktur (Schlüssel, JSON-Typen) muss gleich sein; feste Werte nur bei fehler, kanal, grund und felder. */
    fun vergleiche(
        erwartet: JsonElement,
        tatsaechlich: JsonElement?,
        pfad: String = "",
        festerWert: Boolean = false,
        fehler: MutableList<String> = mutableListOf(),
    ): List<String> {
        if (tatsaechlich == null) {
            fehler += "$pfad fehlt"
            return fehler
        }
        if (typ(erwartet) != typ(tatsaechlich)) {
            fehler += "$pfad: Typ ${typ(tatsaechlich)} statt ${typ(erwartet)}"
            return fehler
        }
        when (erwartet) {
            is JsonObject -> {
                val ist = tatsaechlich as JsonObject
                erwartet.forEach { (k, v) ->
                    vergleiche(v, ist[k], "$pfad/$k", festerWert || k in FESTE_WERTE || k == "felder", fehler)
                }
                // vorgangId ist bei 503 optional (design.md, Fehlerform)
                (ist.keys - erwartet.keys - "vorgangId").forEach { fehler += "$pfad/$it: unerwarteter Schlüssel" }
            }

            is JsonPrimitive -> {
                val ist = tatsaechlich as JsonPrimitive
                if (festerWert && erwartet.content != ist.content) fehler += "$pfad: ${ist.content} statt ${erwartet.content}"
            }

            else -> {}
        }
        return fehler
    }
}
