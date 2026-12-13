package eu.digiro.backend.acceptance

import eu.digiro.backend.testhilfe.LogErfasser
import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.mitApi
import eu.digiro.backend.versand.Nachricht
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.collections.shouldBeEmpty
import io.kotest.matchers.collections.shouldNotBeEmpty
import io.kotest.matchers.shouldBe
import io.kotest.matchers.string.shouldNotContain
import kotlinx.coroutines.delay

class GeraetAcceptanceTest :
    FunSpec({
        test("REQ-002 K12: GET /v1/konto mit Token liefert die Kontodaten") {
            mitApi(TestUmgebung()) {
                val token = legeKontoAn(vorname = "Zoë", nachname = "Müller-Lüdenscheidt").token
                val a = konto(token)
                a.status shouldBe 200
                a.json.toString() shouldBe
                    """{"vorname":"Zoë","nachname":"Müller-Lüdenscheidt","email":"anna@example.org","mobilnummer":"+4915112345678"}"""
            }
        }

        test("REQ-003 K12: ohne Token, mit fremdem Token und mit ungültigem Format antwortet GET /v1/konto 401 geraet_nicht_gebunden") {
            mitApi(TestUmgebung()) {
                legeKontoAn()
                listOf(null, "A".repeat(43), "kein token", "").forEach { t ->
                    val a = konto(t)
                    a.status shouldBe 401
                    a.text("fehler") shouldBe "geraet_nicht_gebunden"
                }
                senden("GET", "/v1/konto").status shouldBe 401
            }
        }

        test("REQ-003 K12: das Token eines anderen Kontos gilt nur für dieses Konto") {
            mitApi(TestUmgebung()) {
                val a = legeKontoAn()
                val b = legeKontoAn(email = "bernd@example.org", mobilnummer = "+4915122222222")
                konto(a.token).text("email") shouldBe "anna@example.org"
                konto(b.token).text("email") shouldBe "bernd@example.org"
            }
        }

        test("REQ-003 K1: Abmelden löst die Bindung, danach ist das Token ungültig, es gibt keine Sperr-Benachrichtigung") {
            val env = TestUmgebung()
            mitApi(env) {
                val token = legeKontoAn().token
                abmelden(token).status shouldBe 204
                konto(token).status shouldBe 401
                abmelden(token).status shouldBe 401
                delay(200)
                env.versand.alle<Nachricht.GeraetGesperrt>().shouldBeEmpty()
                env.zahl("SELECT count(*) FROM konto WHERE geraet_token_hash IS NOT NULL") shouldBe 0
            }
        }

        test("REQ-003 K1: Abmelden ohne Token ergibt 401") {
            mitApi(TestUmgebung()) {
                abmelden(null).status shouldBe 401
                abmelden("A".repeat(43)).status shouldBe 401
            }
        }

        test("REQ-002 K10, REQ-003 K6, K7: Sperre macht das Token sofort ungültig und sendet eine Benachrichtigung an das Konto") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                sperre(konto.token).status shouldBe 204
                konto(konto.token).status shouldBe 401
                sperre(konto.token).status shouldBe 401
                warteAuf<Nachricht.GeraetGesperrt>().map { it.an } shouldBe listOf(konto.email)
            }
        }

        test(
            "REQ-003 K16: scheitert der Versand der Sperr-Benachrichtigung, bleibt die Sperre, der Fehler wird geloggt, kein zweiter Versuch",
        ) {
            val env = TestUmgebung()
            LogErfasser().use { log ->
                mitApi(env) {
                    val konto = legeKontoAn()
                    env.versand.scheitertFuer = { it is Nachricht.GeraetGesperrt }
                    val vorher = env.versand.versuche
                    sperre(konto.token).status shouldBe 204
                    env.versand.warteBis { env.versand.versuche > vorher }
                    delay(500)
                    konto(konto.token).status shouldBe 401
                    env.versand.versuche shouldBe vorher + 1
                    log.fehlerOderWarnungen().shouldNotBeEmpty()
                    log.texte().forEach { it shouldNotContain konto.email }
                }
            }
        }

        test("REQ-003 K6: nach der Sperre bleibt das Konto, ein neues Gerät lässt sich per Anmeldung binden") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                sperre(konto.token).status shouldBe 204
                val neu = bindeNeu(konto)
                konto(neu).status shouldBe 200
                konto(konto.token).status shouldBe 401
            }
        }
    })
