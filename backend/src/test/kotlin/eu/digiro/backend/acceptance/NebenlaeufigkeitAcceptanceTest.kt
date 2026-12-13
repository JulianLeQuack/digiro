package eu.digiro.backend.acceptance

import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.anderer
import eu.digiro.backend.testhilfe.mitApi
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.collections.shouldHaveSize
import io.kotest.matchers.comparables.shouldBeLessThanOrEqualTo
import io.kotest.matchers.shouldBe
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.time.Duration.Companion.seconds

private const val EMAIL = "anna@example.org"
private const val MOBIL = "+4915112345678"

class NebenlaeufigkeitAcceptanceTest :
    FunSpec({
        test("REQ-001 K25: 20 parallele Abschlüsse mit derselben E-Mail-Adresse legen genau ein Konto an") {
            val env = TestUmgebung()
            mitApi(env) {
                val ids =
                    (1..20).map { i ->
                        vorgangDirekt("registrierung", email = "gleich@example.org", mobilnummer = "+49151100000%02d".format(i))
                    }
                val antworten =
                    coroutineScope { ids.map { async(Dispatchers.Default) { schliesseAb(it) } }.awaitAll() }
                antworten.filter { it.status == 201 } shouldHaveSize 1
                antworten.filter { it.status != 201 }.forEach {
                    it.status shouldBe 409
                    it.text("fehler") shouldBe "konto_existiert"
                }
                env.zahl("SELECT count(*) FROM konto") shouldBe 1
            }
        }

        test("REQ-001 K25: 20 parallele Abschlüsse mit derselben Mobilnummer legen genau ein Konto an") {
            val env = TestUmgebung()
            mitApi(env) {
                val ids =
                    (1..20).map { i -> vorgangDirekt("registrierung", email = "nutzer$i@example.org", mobilnummer = MOBIL) }
                val antworten =
                    coroutineScope { ids.map { async(Dispatchers.Default) { schliesseAb(it) } }.awaitAll() }
                antworten.filter { it.status == 201 } shouldHaveSize 1
                antworten.filter { it.status != 201 }.forEach { it.text("fehler") shouldBe "konto_existiert" }
                env.zahl("SELECT count(*) FROM konto") shouldBe 1
            }
        }

        test("REQ-001 K14: parallele falsche Code-Eingaben zählen höchstens fünf Fehlversuche, jede Restzahl kommt einmal vor") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                val richtig = env.versand.emailCodeAn(EMAIL)!!
                val antworten =
                    coroutineScope { (1..20).map { async(Dispatchers.Default) { bestaetige(id, "email", anderer(richtig)) } }.awaitAll() }
                val falsch = antworten.filter { it.status == 400 }
                (falsch.size <= 5) shouldBe true
                falsch.map { it.text("verbleibendeVersuche") }.toSet().size shouldBe falsch.size
                antworten.filter { it.status != 400 }.forEach {
                    it.status shouldBe 410
                    it.text("grund") shouldBe "zu_viele_versuche"
                }
                env.abfrage("SELECT max(fehlversuche) FROM code") {
                    it.next()
                    it.getInt(1)
                } shouldBeLessThanOrEqualTo 5
                bestaetige(id, "email", richtig).status shouldBe 410
            }
        }

        test("REQ-001 K17: parallele Versandanfragen an denselben Empfänger lassen höchstens eine zu") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                env.uhr.vor(61.seconds)
                val antworten =
                    coroutineScope { (1..10).map { async(Dispatchers.Default) { neuerCode(id, "email") } }.awaitAll() }
                antworten.count { it.status == 202 } shouldBe 1
                antworten.count { it.status == 429 } shouldBe 9
                env.zahl(
                    "SELECT count(*) FROM versand WHERE gesendet_am > ?",
                    java.sql.Timestamp.from(env.uhr.instant().minusSeconds(5)),
                ) shouldBe
                    1
            }
        }

        test("REQ-001 K17: parallele Registrierungen mit derselben E-Mail-Adresse senden höchstens einmal an sie") {
            val env = TestUmgebung()
            mitApi(env) {
                val antworten =
                    coroutineScope {
                        (1..8)
                            .map { i ->
                                async(Dispatchers.Default) { registriere(registrierungBody(mobilnummer = "+49151100010%02d".format(i))) }
                            }.awaitAll()
                    }
                antworten.count { it.status == 202 } shouldBe 1
                env.versand.nachrichten.count { it is eu.digiro.backend.versand.Nachricht.EmailCode } shouldBe 1
            }
        }

        test("REQ-003 K13: Anfragen nach der Sperre werden mit 401 abgelehnt, auch wenn gerade Anfragen desselben Tokens laufen") {
            val env = TestUmgebung()
            mitApi(env) {
                val token = legeKontoAn().token
                val gesperrt = AtomicBoolean(false)
                val stop = AtomicBoolean(false)
                val verletzungen = AtomicInteger()
                val erfolge = AtomicInteger()
                coroutineScope {
                    val laeufer =
                        (1..4).map {
                            async(Dispatchers.Default) {
                                while (!stop.get()) {
                                    val schonGesperrt = gesperrt.get()
                                    val a = konto(token)
                                    if (a.status == 200) erfolge.incrementAndGet()
                                    if (schonGesperrt && a.status != 401) verletzungen.incrementAndGet()
                                }
                            }
                        }
                    delay(300)
                    sperre(token).status shouldBe 204
                    gesperrt.set(true)
                    delay(500)
                    stop.set(true)
                    laeufer.awaitAll()
                }
                (erfolge.get() > 0) shouldBe true
                verletzungen.get() shouldBe 0
                konto(token).status shouldBe 401
            }
        }
    })
