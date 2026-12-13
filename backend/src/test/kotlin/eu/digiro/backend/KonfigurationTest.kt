package eu.digiro.backend

import io.kotest.assertions.throwables.shouldThrowAny
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.matchers.string.shouldContain
import io.kotest.matchers.string.shouldMatch
import io.kotest.matchers.string.shouldNotContain
import java.io.File
import java.util.Base64
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

private val GEHEIMNISSE =
    mapOf(
        "DIGIRO_DATENBANK_PASSWORT" to "geheimes-db-passwort-0815",
        "DIGIRO_HMAC_SCHLUESSEL" to Base64.getEncoder().encodeToString(ByteArray(32) { (it + 1).toByte() }),
        "DIGIRO_SMTP_PASSWORT" to "geheimes-smtp-passwort-0815",
        "DIGIRO_SMS_API_SCHLUESSEL" to "geheimer-sms-schluessel-0815",
    )

private val PFLICHT: Map<String, String> =
    mapOf(
        "DIGIRO_DATENBANK_URL" to "jdbc:postgresql://db.example:5432/digiro",
        "DIGIRO_DATENBANK_BENUTZER" to "digiro",
        "DIGIRO_OEFFENTLICHE_URL" to "digiro.example",
        "DIGIRO_SMTP_HOST" to "smtp.example",
        "DIGIRO_SMTP_BENUTZER" to "mailer",
        "DIGIRO_MAIL_ABSENDER" to "noreply@digiro.example",
        "DIGIRO_SMS_API_URL" to "https://sms.example/api/send",
        "DIGIRO_NUTZUNGSBEDINGUNGEN_VERSION" to "NB-7",
        "DIGIRO_NUTZUNGSBEDINGUNGEN_URL" to "https://digiro.example/nutzungsbedingungen",
        "DIGIRO_DATENSCHUTZ_VERSION" to "DS-3",
        "DIGIRO_DATENSCHUTZ_URL" to "https://digiro.example/datenschutz",
    ) + GEHEIMNISSE

private fun Throwable.meldung(): String = message ?: ""

private fun scheitert(env: Map<String, String>): String = shouldThrowAny { Konfiguration.ausUmgebung(env) }.meldung()

private fun String.ohneGeheimnisse() = GEHEIMNISSE.values.forEach { this shouldNotContain it }

class KonfigurationTest :
    FunSpec({
        test("REQ-001 K1: ohne Umgebungsvariablen bricht der Start ab und die Meldung nennt eine Variable") {
            shouldThrowAny { Konfiguration.ausUmgebung(emptyMap()) }.meldung() shouldMatch Regex("(?s).*DIGIRO_[A-Z_]+.*")
        }

        test("REQ-001 K1: mit allen Pflichtvariablen entstehen die Abhängigkeiten (Erfolgsfall)") {
            val abh = Konfiguration.ausUmgebung(PFLICHT)
            abh.oeffentlicheUrl shouldBe "digiro.example"
            abh.rechtstexte.nutzungsbedingungen.version shouldBe "NB-7"
            abh.rechtstexte.nutzungsbedingungen.url shouldBe "https://digiro.example/nutzungsbedingungen"
            abh.rechtstexte.datenschutz.version shouldBe "DS-3"
            abh.rechtstexte.datenschutz.url shouldBe "https://digiro.example/datenschutz"
            abh.hmacSchluessel.size shouldBe 32
            abh.versandbudget shouldBe 3.seconds
            abh.mindestantwortzeit shouldBe 3500.milliseconds
        }

        test("REQ-001 K1: DIGIRO_SMTP_PORT ist optional (Standard 587), ein Wert wird angenommen") {
            Konfiguration.ausUmgebung(PFLICHT + ("DIGIRO_SMTP_PORT" to "2525"))
            scheitert(PFLICHT + ("DIGIRO_SMTP_PORT" to "kein-port")) shouldContain "DIGIRO_SMTP_PORT"
            scheitert(PFLICHT + ("DIGIRO_SMTP_PORT" to "70000")) shouldContain "DIGIRO_SMTP_PORT"
        }

        PFLICHT.keys.forEach { name ->
            test("REQ-001 K1: fehlt $name, nennt die Meldung genau diese Variable und keinen Wert") {
                val meldung = scheitert(PFLICHT - name)
                meldung shouldContain name
                meldung.ohneGeheimnisse()
                PFLICHT.filterKeys { it != name }.keys.forEach { meldung shouldNotContain it }
            }

            test("REQ-001 K1: ist $name leer, gilt sie als fehlend") {
                val meldung = scheitert(PFLICHT + (name to ""))
                meldung shouldContain name
                meldung.ohneGeheimnisse()
            }
        }

        test("REQ-001 K1: mehrere fehlende Variablen werden gemeinsam genannt") {
            val meldung = scheitert(PFLICHT - "DIGIRO_SMTP_HOST" - "DIGIRO_MAIL_ABSENDER")
            meldung shouldContain "DIGIRO_SMTP_HOST"
            meldung shouldContain "DIGIRO_MAIL_ABSENDER"
        }

        test("REQ-001 K26: eine SMS-URL ohne https:// bricht den Start ab, die Meldung nennt den Namen, nicht den Wert") {
            listOf(
                "http://sms.example/api",
                "ftp://sms.example/api",
                "sms.example/api",
                "//sms.example/api",
                "https://",
                "kein url mit leerzeichen",
            ).forEach { url ->
                val meldung = scheitert(PFLICHT + ("DIGIRO_SMS_API_URL" to url))
                meldung shouldContain "DIGIRO_SMS_API_URL"
                meldung shouldNotContain url
            }
        }

        listOf("DIGIRO_NUTZUNGSBEDINGUNGEN_URL", "DIGIRO_DATENSCHUTZ_URL").forEach { name ->
            test("REQ-001 K30: $name ohne https:// bricht den Start ab, die Meldung nennt den Namen, nicht den Wert") {
                listOf(
                    "http://digiro.example/recht",
                    "ftp://digiro.example/recht",
                    "digiro.example/recht",
                    "//digiro.example/recht",
                    "https://",
                    "kein url mit leerzeichen",
                ).forEach { url ->
                    val meldung = scheitert(PFLICHT + (name to url))
                    meldung shouldContain name
                    meldung shouldNotContain url
                }
            }
        }

        test("REQ-003 K3: DIGIRO_OEFFENTLICHE_URL ist nur ein Hostname, optional mit Port") {
            listOf("digiro.example", "digiro.example:8443", "localhost", "app.digiro.eu").forEach {
                Konfiguration.ausUmgebung(PFLICHT + ("DIGIRO_OEFFENTLICHE_URL" to it)).oeffentlicheUrl shouldBe it
            }
        }

        test("REQ-003 K3: DIGIRO_OEFFENTLICHE_URL mit Schema, Pfad oder Leerzeichen bricht den Start ab") {
            listOf(
                "https://digiro.example",
                "http://digiro.example",
                "digiro.example/pfad",
                "digiro.example/",
                "digiro example",
                " digiro.example",
                "digiro.example?x=1",
                "user@digiro.example",
                "digiro.example:abc",
            ).forEach { wert ->
                val meldung = scheitert(PFLICHT + ("DIGIRO_OEFFENTLICHE_URL" to wert))
                meldung shouldContain "DIGIRO_OEFFENTLICHE_URL"
                meldung shouldNotContain wert
            }
        }

        test("REQ-001 K1: ein zu kurzer oder ungültiger HMAC-Schlüssel bricht den Start ab, ohne den Wert zu nennen") {
            listOf(Base64.getEncoder().encodeToString(ByteArray(31)), "kein base64 !!!", "geheim").forEach { wert ->
                val meldung = scheitert(PFLICHT + ("DIGIRO_HMAC_SCHLUESSEL" to wert))
                meldung shouldContain "DIGIRO_HMAC_SCHLUESSEL"
                meldung shouldNotContain wert
            }
        }

        test("REQ-001 K26: keine Umgebungsvariable schaltet die TLS-Pflicht des SMTP-Versands ab") {
            // Auch gut gemeinte Schalter ändern nichts: die Konfiguration kennt keinen und setzt tlsPflicht nie.
            Konfiguration.ausUmgebung(PFLICHT + mapOf("DIGIRO_SMTP_TLS_PFLICHT" to "false", "DIGIRO_SMTP_STARTTLS" to "false"))
            var wurzel: File? = File("").absoluteFile
            while (wurzel != null && !File(wurzel, "src/main/kotlin").exists()) wurzel = wurzel.parentFile
            val quellen = File(wurzel!!, "src/main/kotlin").walkTopDown().filter { it.extension == "kt" }.toList()
            val treffer = quellen.filter { it.readText().contains("tlsPflicht") }.map { it.name }
            treffer.all { it == "Nachrichtenversand.kt" || it.startsWith("Smtp") } shouldBe true
            quellen.filter { it.name == "Konfiguration.kt" }.forEach { it.readText().contains("TLS", ignoreCase = true) shouldBe false }
        }
    })
