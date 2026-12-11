package eu.digiro.backend.versand

import eu.digiro.backend.testhilfe.AufzeichnenderVersand
import eu.digiro.backend.testhilfe.SmsStubServer
import eu.digiro.backend.testhilfe.SmtpTestServer
import eu.digiro.backend.testhilfe.kanalVon
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.collections.shouldBeEmpty
import io.kotest.matchers.collections.shouldHaveSize
import io.kotest.matchers.shouldBe
import io.kotest.matchers.shouldNotBe
import io.kotest.matchers.string.shouldContain
import io.kotest.matchers.string.shouldNotContain
import io.kotest.property.Arb
import io.kotest.property.arbitrary.string
import io.kotest.property.checkAll
import io.ktor.http.HttpStatusCode
import java.net.URI
import kotlin.system.measureTimeMillis
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

/** Seite des Empfängers im Vertragstest: was ist angekommen, und wie lässt man den Dienst ablehnen oder hängen. */
interface Pruefling : AutoCloseable {
    val versand: Nachrichtenversand

    fun normal()

    fun ablehnen()

    fun haengen()

    /** Wie oft ist eine Nachricht des Kanals angekommen. */
    fun angekommen(kanal: String): Int

    fun hatEingang(
        kanal: String,
        an: String,
        inhalt: String,
    ): Boolean
}

class AttrappePruefling : Pruefling {
    private val attrappe = AufzeichnenderVersand()
    override val versand: Nachrichtenversand = attrappe

    override fun normal() {
        attrappe.scheitertFuer = { false }
    }

    override fun ablehnen() {
        attrappe.scheitertFuer = { true }
    }

    // Die Attrappe kennt keine Zeit; ein hängender Dienst ist für sie ein Fehler des Versands.
    override fun haengen() = ablehnen()

    override fun angekommen(kanal: String) = attrappe.eingaenge().count { it.kanal == kanal }

    override fun hatEingang(
        kanal: String,
        an: String,
        inhalt: String,
    ) = attrappe.eingaenge().any { it.kanal == kanal && it.an == an && it.inhalt == inhalt }

    override fun close() = Unit
}

/** Echte `Versand`-Kette gegen SMTP-Testserver und SMS-Stub. */
class EchterPruefling : Pruefling {
    val smtp = SmtpTestServer()
    val sms = SmsStubServer()
    override val versand: Nachrichtenversand =
        Versand(
            SmtpVersand(
                SmtpEinstellungen(
                    host = "localhost",
                    port = smtp.port,
                    benutzer = "digiro",
                    passwort = "geheim",
                    absender = "noreply@digiro.example",
                    zeitgrenze = 400.milliseconds,
                    tlsPflicht = false,
                ),
            ),
            SmsApiVersand(URI(sms.url), "schluessel-123", 400.milliseconds),
        )

    override fun normal() {
        smtp.modus = SmtpTestServer.Modus.NORMAL
        sms.antwort = HttpStatusCode.OK
        sms.verzoegerung = 0.milliseconds
    }

    override fun ablehnen() {
        smtp.modus = SmtpTestServer.Modus.ABLEHNEN
        sms.antwort = HttpStatusCode.BadRequest
    }

    override fun haengen() {
        smtp.modus = SmtpTestServer.Modus.SCHWEIGEN
        sms.verzoegerung = 3.seconds
    }

    override fun angekommen(kanal: String) = if (kanal == "email") smtp.eingegangen.size else sms.anfragen.size

    override fun hatEingang(
        kanal: String,
        an: String,
        inhalt: String,
    ) = if (kanal == "email") {
        smtp.eingegangen.any { an in it.an && it.text.contains(inhalt) }
    } else {
        sms.anfragen.any { it.alles.contains(an.removePrefix("+")) && it.alles.contains(inhalt) }
    }

    override fun close() {
        smtp.close()
        sms.close()
    }
}

private val BEISPIELE: List<Pair<Nachricht, String>> =
    listOf(
        Nachricht.EmailCode("anna@example.org", "123456") to "123456",
        Nachricht.SmsCode("+4915112345678", "654321") to "654321",
        Nachricht.AnmeldeHinweis("anna@example.org") to "",
        Nachricht.SperrLink("anna@example.org", "https://digiro.example/sperren?t=abc_DEF-123") to
            "https://digiro.example/sperren?t=abc_DEF-123",
        Nachricht.NeueBindung("anna@example.org", "https://digiro.example/sperren?t=xyz_789", true) to
            "https://digiro.example/sperren?t=xyz_789",
        Nachricht.GeraetGesperrt("anna@example.org") to "",
    )

private fun FunSpec.vertrag(
    titel: String,
    erzeuge: () -> Pruefling,
) {
    context("REQ-001 K26: Vertrag Nachrichtenversand: $titel") {
        test("REQ-001 K1: jede Nachrichtenart kommt auf dem richtigen Kanal beim Empfänger an") {
            erzeuge().use { p ->
                BEISPIELE.forEach { (n, inhalt) ->
                    p.versand.sende(n)
                    p.hatEingang(kanalVon(n), AufzeichnenderVersand.empfaengerVon(n), inhalt) shouldBe true
                }
                p.angekommen("sms") shouldBe 1
                p.angekommen("email") shouldBe BEISPIELE.size - 1
            }
        }

        test("REQ-001 K26: lehnt der Dienst ab, wirft sende VersandFehler mit Kanal, und nichts kommt an") {
            erzeuge().use { p ->
                p.ablehnen()
                BEISPIELE.forEach { (n, _) ->
                    shouldThrow<VersandFehler> { p.versand.sende(n) }.kanal shouldBe kanalVon(n)
                }
                p.angekommen("email") shouldBe 0
            }
        }

        test("REQ-001 K26: antwortet der Dienst nicht, wirft sende nach der Zeitgrenze VersandFehler") {
            erzeuge().use { p ->
                p.haengen()
                listOf(BEISPIELE[0].first, BEISPIELE[1].first).forEach { n ->
                    val dauer = measureTimeMillis { shouldThrow<VersandFehler> { p.versand.sende(n) }.kanal shouldBe kanalVon(n) }
                    (dauer < 2500) shouldBe true
                }
            }
        }

        test("REQ-001 K1: nach einem Fehler funktioniert der Versand wieder") {
            erzeuge().use { p ->
                p.ablehnen()
                shouldThrow<VersandFehler> { p.versand.sende(BEISPIELE[0].first) }
                p.normal()
                p.versand.sende(BEISPIELE[0].first)
                p.angekommen("email") shouldBe 1
            }
        }
    }
}

class VersandVertragTest :
    FunSpec({
        vertrag("aufzeichnende Attrappe") { AttrappePruefling() }
        vertrag("Versand mit SmtpVersand und SmsApiVersand") { EchterPruefling() }

        test("REQ-001 K1: Versand verteilt SmsCode an SMS und alles andere an SMTP") {
            EchterPruefling().use { p ->
                p.versand.sende(Nachricht.SmsCode("+4915112345678", "111222"))
                p.smtp.eingegangen.shouldBeEmpty()
                p.sms.anfragen shouldHaveSize 1
                p.versand.sende(Nachricht.EmailCode("anna@example.org", "333444"))
                p.smtp.eingegangen shouldHaveSize 1
                p.sms.anfragen shouldHaveSize 1
            }
        }

        test("REQ-001 K1: SmtpVersand übergibt Empfänger, Absender, Betreff und Text") {
            SmtpTestServer().use { server ->
                val smtp =
                    SmtpVersand(
                        SmtpEinstellungen("localhost", server.port, "digiro", "geheim", "noreply@digiro.example", 400.milliseconds, false),
                    )
                smtp.sende("anna@example.org", "Dein Code", "Dein Code lautet 123456.")
                val e = server.eingegangen.single()
                e.an shouldBe listOf("anna@example.org")
                e.von shouldBe "noreply@digiro.example"
                e.betreff shouldBe "Dein Code"
                e.text shouldContain "Dein Code lautet 123456."
            }
        }

        test("REQ-001 K26: SmtpVersand mit tlsPflicht gegen Server ohne STARTTLS wirft VersandFehler, nichts kommt im Klartext an") {
            SmtpTestServer().use { server ->
                val smtp =
                    SmtpVersand(
                        SmtpEinstellungen(
                            "localhost",
                            server.port,
                            "digiro",
                            "geheim-passwort",
                            "noreply@digiro.example",
                            400.milliseconds,
                            true,
                        ),
                    )
                shouldThrow<VersandFehler> { smtp.sende("anna@example.org", "Dein Code", "Code 987654") }.kanal shouldBe "email"
                server.eingegangen.shouldBeEmpty()
                val klartext = server.klartext.joinToString("\n")
                klartext shouldNotContain "987654"
                klartext shouldNotContain "RCPT"
                klartext shouldNotContain "AUTH"
            }
        }

        test("REQ-001 K1: SmsApiVersand übermittelt Nummer, Text und Schlüssel; Erfolg bei 2xx") {
            SmsStubServer().use { stub ->
                SmsApiVersand(URI(stub.url), "schluessel-123", 400.milliseconds).sende("+4915112345678", "Code 424242")
                val a = stub.anfragen.single()
                a.alles shouldContain "4915112345678"
                a.alles shouldContain "424242"
                a.alles shouldContain "schluessel-123"
            }
        }

        test("REQ-001 K26: SmsApiVersand wirft VersandFehler bei Ablehnung und bei Zeitüberschreitung") {
            SmsStubServer().use { stub ->
                val sms = SmsApiVersand(URI(stub.url), "schluessel-123", 300.milliseconds)
                stub.antwort = HttpStatusCode.InternalServerError
                shouldThrow<VersandFehler> { sms.sende("+4915112345678", "Code 1") }.kanal shouldBe "sms"
                stub.antwort = HttpStatusCode.OK
                stub.verzoegerung = 2.seconds
                shouldThrow<VersandFehler> { sms.sende("+4915112345678", "Code 1") }.kanal shouldBe "sms"
            }
        }

        test("REQ-001 K26: SmsApiVersand wirft VersandFehler, wenn niemand lauscht") {
            val sms = SmsApiVersand(URI("http://localhost:1/sms"), "schluessel-123", 300.milliseconds)
            shouldThrow<VersandFehler> { sms.sende("+4915112345678", "Code 1") }.kanal shouldBe "sms"
        }

        test("REQ-003 K7: Texte sind reiner Text, nennen Code bzw. Link und unterscheiden die Sperre des alten Geräts") {
            val link = "https://digiro.example/sperren?t=abc"
            Texte.text(Nachricht.EmailCode("a@example.org", "123456")) shouldContain "123456"
            Texte.sms(Nachricht.SmsCode("+4915112345678", "123456")) shouldContain "123456"
            Texte.text(Nachricht.SperrLink("a@example.org", link)) shouldContain link
            val mitSperre = Texte.text(Nachricht.NeueBindung("a@example.org", link, true))
            val ohneSperre = Texte.text(Nachricht.NeueBindung("a@example.org", link, false))
            mitSperre shouldContain link
            ohneSperre shouldContain link
            mitSperre shouldNotBe ohneSperre
            mitSperre shouldContain "gesperrt"
            BEISPIELE.forEach { (n, _) -> Texte.betreff(n).isNotBlank() shouldBe true }
            BEISPIELE.filter { it.first !is Nachricht.SmsCode }.forEach { (n, _) -> Texte.text(n) shouldNotContain "<" }
        }

        test("Artikel 13: toString von Nachricht gibt weder Empfänger noch Code oder Link aus") {
            checkAll(30, Arb.string(8..20), Arb.string(6..6)) { an, code ->
                val n = listOf(Nachricht.EmailCode(an, code), Nachricht.SmsCode(an, code), Nachricht.SperrLink(an, code))
                n.forEach {
                    it.toString() shouldNotContain an
                    it.toString() shouldNotContain code
                }
            }
        }
    })
