package eu.digiro.backend.acceptance

import eu.digiro.backend.testhilfe.LogErfasser
import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.anderer
import eu.digiro.backend.testhilfe.mitApi
import eu.digiro.backend.versand.Nachricht
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.collections.shouldBeEmpty
import io.kotest.matchers.collections.shouldNotBeEmpty
import io.kotest.matchers.shouldBe
import io.kotest.matchers.string.shouldNotContain
import io.kotest.matchers.string.shouldStartWith
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlin.time.Duration.Companion.seconds

class AnmeldungAcceptanceTest :
    FunSpec({
        test("REQ-019 K1: bekannte E-Mail-Adresse: je ein Code an E-Mail und Mobilnummer des Kontos") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn(email = "anna@example.org", mobilnummer = "+4915112345678")
                env.uhr.vor(61.seconds)
                val a = melde("Anna@Example.org ")
                a.status shouldBe 202
                vorgangId(a).isNotBlank() shouldBe true
                env.versand.alle<Nachricht.EmailCode>().map { it.an } shouldBe listOf(konto.email, konto.email)
                env.versand.alle<Nachricht.SmsCode>().map { it.an } shouldBe listOf(konto.mobilnummer, konto.mobilnummer)
            }
        }

        test("REQ-019 K6: unbekannte E-Mail-Adresse: gleiche Antwort, nichts versendet") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                env.uhr.vor(61.seconds)
                val bekannt = melde(konto.email)
                env.uhr.vor(61.seconds)
                val vorher = env.versand.nachrichten.size
                val unbekannt = melde("niemand@example.org")
                unbekannt.status shouldBe bekannt.status
                unbekannt.json!!.keys shouldBe bekannt.json!!.keys
                env.versand.nachrichten.size shouldBe vorher
            }
        }

        test(
            "REQ-019 K6, K7: bei unbekannter Adresse verhalten sich Code-Eingaben und neue Codes wie bei bekannter, es gibt nie einen Abschluss",
        ) {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                env.uhr.vor(61.seconds)
                val idBekannt = vorgangId(melde(konto.email))
                env.uhr.vor(61.seconds)
                val idUnbekannt = vorgangId(melde("niemand@example.org"))
                listOf("email", "sms").forEach { kanal ->
                    val k =
                        bestaetige(
                            idBekannt,
                            kanal,
                            anderer(
                                env.versand
                                    .alle<Nachricht.EmailCode>()
                                    .last()
                                    .code,
                            ),
                        )
                    val u = bestaetige(idUnbekannt, kanal, "000000")
                    u.status shouldBe k.status
                    u.text("fehler") shouldBe k.text("fehler")
                    u.text("verbleibendeVersuche") shouldBe k.text("verbleibendeVersuche")
                    u.text("kanal") shouldBe k.text("kanal")
                }
                env.uhr.vor(61.seconds)
                val vorher = env.versand.nachrichten.size
                neuerCode(idUnbekannt, "email").status shouldBe neuerCode(idBekannt, "email").status
                env.versand.nachrichten.size shouldBe vorher + 1 // nur für die bekannte Adresse
                // bei unbekannter Adresse lässt sich nie ein Konto binden, selbst mit geratenen Codes
                schliesseAb(idUnbekannt, null).status shouldBe 409
                env.zahl("SELECT count(*) FROM konto") shouldBe 1
            }
        }

        test(
            "REQ-019 K2-K5, REQ-003 K4: Abschluss bindet ein neues Token, das alte Gerät bekommt 401, eine E-Mail mit Sperr-Link und Hinweis",
        ) {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                val neu = bindeNeu(konto)
                (neu != konto.token) shouldBe true
                konto(konto.token).status shouldBe 401
                konto(neu).status shouldBe 200
                val bindungen = warteAuf<Nachricht.NeueBindung>()
                bindungen.size shouldBe 1
                bindungen.single().an shouldBe konto.email
                bindungen.single().sperrLink shouldStartWith "https://digiro.example/sperren?t="
                bindungen.single().altesGeraetGesperrt shouldBe true
                delay(200)
                // eine E-Mail statt zwei: keine zusätzliche Sperr-Benachrichtigung
                env.versand.alle<Nachricht.GeraetGesperrt>().shouldBeEmpty()
                env.zahl("SELECT count(*) FROM vorgang") shouldBe 0
            }
        }

        test("REQ-019 K5: war kein Gerät gebunden (abgemeldet), sagt die Benachrichtigung nichts von einer Sperre") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                abmelden(konto.token).status shouldBe 204
                bindeNeu(konto)
                val b = warteAuf<Nachricht.NeueBindung>().single()
                b.altesGeraetGesperrt shouldBe false
            }
        }

        test("REQ-019 K2: ohne beide bestätigte Codes bindet der Abschluss nichts") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                env.uhr.vor(61.seconds)
                val id = vorgangId(melde(konto.email))
                bestaetige(id, "email", env.versand.emailCodeAn(konto.email)!!).status shouldBe 200
                val a = schliesseAb(id, null)
                a.status shouldBe 409
                a.text("fehler") shouldBe "nicht_bestaetigt"
                konto(konto.token).status shouldBe 200
            }
        }

        test("REQ-019 K7: Codes der Anmeldung: falsch, fünfmal falsch und abgelaufen verhalten sich wie bei der Registrierung") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                env.uhr.vor(61.seconds)
                val id = vorgangId(melde(konto.email))
                val richtig = env.versand.emailCodeAn(konto.email)!!
                val a = bestaetige(id, "email", anderer(richtig))
                a.status shouldBe 400
                a.text("verbleibendeVersuche") shouldBe "4"
                repeat(4) { bestaetige(id, "email", anderer(richtig)) }
                bestaetige(id, "email", richtig).text("grund") shouldBe "zu_viele_versuche"
                env.uhr.vor(601.seconds)
                bestaetige(id, "sms", env.versand.smsCodeAn(konto.mobilnummer)!!).text("grund") shouldBe "abgelaufen"
            }
        }

        test(
            "REQ-003 K16: scheitert der Versand der Bindungs-Benachrichtigung, bleibt die Bindung, der Fehler wird geloggt, kein zweiter Versuch",
        ) {
            val env = TestUmgebung()
            LogErfasser().use { log ->
                mitApi(env) {
                    val konto = legeKontoAn()
                    env.versand.scheitertFuer = { it is Nachricht.NeueBindung }
                    val neu = bindeNeu(konto)
                    env.versand.warteBis { env.versand.versuche >= 5 }
                    delay(500)
                    konto(neu).status shouldBe 200
                    env.versand.alle<Nachricht.NeueBindung>().shouldBeEmpty()
                    // zwei Codes + zwei Codes + genau ein Versuch der Benachrichtigung, keine Wiederholung
                    env.versand.versuche shouldBe 2 + 2 + 1
                    log.fehlerOderWarnungen().shouldNotBeEmpty()
                    log.texte().forEach {
                        it shouldNotContain konto.email
                        it shouldNotContain konto.mobilnummer
                    }
                }
            }
        }

        test("REQ-019 K9: zwei parallele Abschlüsse für dasselbe Konto lassen genau ein Token gültig") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                val kontoId = kontoId(konto.email)
                val a = vorgangDirekt("anmeldung", kontoId = kontoId)
                val b = vorgangDirekt("anmeldung", kontoId = kontoId)
                val antworten =
                    coroutineScope { listOf(a, b).map { async(Dispatchers.Default) { schliesseAb(it, null) } }.awaitAll() }
                antworten.forEach { it.status shouldBe 201 }
                val token = antworten.map { it.text("geraeteToken")!! }
                token.toSet().size shouldBe 2
                token.count { konto(it).status == 200 } shouldBe 1
                konto(konto.token).status shouldBe 401
            }
        }
    })
