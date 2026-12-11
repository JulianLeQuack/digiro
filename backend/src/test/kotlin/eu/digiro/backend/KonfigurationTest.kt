package eu.digiro.backend

import io.kotest.assertions.throwables.shouldThrowAny
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.matchers.string.shouldContain
import io.kotest.matchers.string.shouldMatch
import io.kotest.matchers.string.shouldNotContain
import java.io.File
import java.lang.reflect.InvocationTargetException

/**
 * `Konfiguration.ausUmgebung()` liest `System.getenv()`. Tests brauchen eine Variante mit Eingabe:
 * IMPLEMENTER: `fun ausUmgebung(env: Map<String, String> = System.getenv()): Abhaengigkeiten`.
 * Bis dahin scheitern die Tests mit dem Parameter an der fehlenden Signatur.
 */
private fun ausUmgebung(env: Map<String, String>): Abhaengigkeiten {
    val methode =
        Konfiguration::class.java.methods.firstOrNull {
            it.name == "ausUmgebung" &&
                it.parameterTypes.contentEquals(arrayOf(Map::class.java))
        }
            ?: throw AssertionError("Signatur Konfiguration.ausUmgebung(env: Map<String, String>) fehlt (siehe KonfigurationTest)")
    try {
        return methode.invoke(Konfiguration, env) as Abhaengigkeiten
    } catch (e: InvocationTargetException) {
        throw e.targetException
    }
}

class KonfigurationTest :
    FunSpec({
        test("REQ-001 K1: ohne Umgebungsvariablen bricht der Start ab und die Meldung nennt eine Variable") {
            val fehler = shouldThrowAny { Konfiguration.ausUmgebung() }
            (fehler.message ?: "") shouldMatch Regex("(?s).*DIGIRO_[A-Z_]+.*")
        }

        test("REQ-001 K1: die Meldung nennt den Namen der fehlenden Variable, nie einen Wert") {
            val geheimnisse =
                mapOf(
                    "DIGIRO_HMAC_SCHLUESSEL" to "geheimer-hmac-wert-0815",
                    "DIGIRO_SMTP_PASSWORT" to "geheimes-smtp-passwort-0815",
                    "DIGIRO_SMS_API_SCHLUESSEL" to "geheimer-sms-schluessel-0815",
                )
            val fehler = shouldThrowAny { ausUmgebung(geheimnisse) }
            val meldung = fehler.message ?: ""
            meldung shouldMatch Regex("(?s).*DIGIRO_[A-Z_]+.*")
            geheimnisse.values.forEach { meldung shouldNotContain it }
        }

        test("REQ-001 K1: mit leerer Umgebung nennt die Meldung nur Namen, die zur Konfiguration gehören") {
            val fehler = shouldThrowAny { ausUmgebung(emptyMap()) }
            (fehler.message ?: "") shouldContain "DIGIRO_"
        }

        test("REQ-001 K26: keine Umgebungsvariable schaltet die TLS-Pflicht des SMTP-Versands ab (Quelltext-Wächter)") {
            // Nur SmtpEinstellungen (Paket versand) und Testcode kennen tlsPflicht; die Konfiguration setzt sie nie.
            var wurzel: File? = File("").absoluteFile
            while (wurzel != null && !File(wurzel, "src/main/kotlin").exists()) wurzel = wurzel.parentFile
            val quellen = File(wurzel!!, "src/main/kotlin").walkTopDown().filter { it.extension == "kt" }.toList()
            val treffer = quellen.filter { it.readText().contains("tlsPflicht") }.map { it.name }
            treffer.all { it == "Nachrichtenversand.kt" || it.startsWith("Smtp") } shouldBe true
            quellen.filter { it.name == "Konfiguration.kt" }.forEach {
                it.readText().contains("TLS", ignoreCase = true) shouldBe false
            }
        }
    })
