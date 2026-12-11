package eu.digiro.backend.konto

import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.anderer
import eu.digiro.backend.testhilfe.mitApi
import eu.digiro.backend.versand.Nachricht
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.matchers.string.shouldContain
import io.kotest.matchers.string.shouldNotContain
import io.kotest.property.Arb
import io.kotest.property.arbitrary.element
import io.kotest.property.arbitrary.int
import io.kotest.property.arbitrary.long
import io.kotest.property.checkAll
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds

private const val EMAIL = "anna@example.org"

class CodeEigenschaftenTest :
    FunSpec({
        test(
            "REQ-001 K13, K14: Eigenschaft 7: höchstens 5 falsche Eingaben werden gezählt, Rest = 5 minus Fehlversuche, danach wird auch der richtige Code abgelehnt",
        ) {
            checkAll(8, Arb.int(0..8), Arb.element(true, false)) { falsche, danachRichtig ->
                val env = TestUmgebung()
                mitApi(env) {
                    val id = vorgangId(registriere())
                    val richtig = env.versand.emailCodeAn(EMAIL)!!
                    (1..falsche).forEach { n ->
                        val a = bestaetige(id, "email", anderer(richtig))
                        when {
                            n < 5 -> {
                                a.status shouldBe 400
                                a.text("verbleibendeVersuche") shouldBe (5 - n).toString()
                            }

                            // beim fünften Fehlversuch: 0 Versuche übrig (400) oder gleich als ungültig gemeldet (410)
                            n == 5 -> {
                                if (a.status == 400) a.text("verbleibendeVersuche") shouldBe "0" else a.status shouldBe 410
                            }

                            else -> {
                                a.status shouldBe 410
                                a.text("grund") shouldBe "zu_viele_versuche"
                            }
                        }
                    }
                    env.abfrage("SELECT coalesce(max(fehlversuche), 0) FROM code") {
                        it.next()
                        it.getInt(1)
                    } shouldBe minOf(falsche, 5)
                    if (danachRichtig) {
                        val r = bestaetige(id, "email", richtig)
                        if (falsche >= 5) {
                            r.status shouldBe 410
                            r.text("grund") shouldBe "zu_viele_versuche"
                        } else {
                            r.status shouldBe 200
                        }
                    }
                }
            }
        }

        test("REQ-001 K15: Eigenschaft 8: ein Code wird genau dann angenommen, wenn er höchstens 10 Minuten alt ist") {
            val alter = Arb.long(0L..660_000L)
            val grenzen = Arb.element(599_999L, 600_000L, 600_001L)
            listOf(alter, grenzen).forEach { arb ->
                checkAll(4, arb) { millis ->
                    val env = TestUmgebung()
                    mitApi(env) {
                        val id = vorgangId(registriere())
                        env.uhr.vor(millis.milliseconds)
                        val a = bestaetige(id, "email", env.versand.emailCodeAn(EMAIL)!!)
                        if (millis <= 600_000L) {
                            a.status shouldBe 200
                        } else {
                            a.status shouldBe 410
                            a.text("grund") shouldBe "abgelaufen"
                        }
                    }
                }
            }
        }

        test("REQ-003 K5, K9: Eigenschaft 8: ein Sperr-Link gilt genau dann, wenn er höchstens 30 Minuten alt und unbenutzt ist") {
            val alter = Arb.long(0L..2_100_000L)
            val grenzen = Arb.element(1_799_999L, 1_800_000L, 1_800_001L)
            listOf(alter, grenzen).forEach { arb ->
                checkAll(3, arb) { millis ->
                    val env = TestUmgebung()
                    mitApi(env) {
                        val k = legeKontoAn()
                        env.uhr.vor(61.seconds)
                        sperrLinkAnfordern(k.email).status shouldBe 202
                        val link = warteAuf<Nachricht.SperrLink>().single().link
                        val t =
                            eu.digiro.backend.testhilfe.Szenario
                                .tokenAusLink(link)
                        env.uhr.vor(millis.milliseconds)
                        val a = formular("/sperren", "t", t)
                        if (millis <= 1_800_000L) {
                            a.text shouldContain "Gerät gesperrt"
                            konto(k.token).status shouldBe 401
                            formular("/sperren", "t", t).text shouldContain "bereits verwendet"
                        } else {
                            a.text shouldContain "abgelaufen"
                            a.text shouldNotContain "Gerät gesperrt"
                            konto(k.token).status shouldBe 200
                        }
                    }
                }
            }
        }

        test("REQ-001 K15: ein abgelaufener Code bleibt auch nach weiteren 10 Minuten abgelehnt, ein neuer Code beginnt neu") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                env.uhr.vor(11.minutes)
                bestaetige(id, "email", env.versand.emailCodeAn(EMAIL)!!).status shouldBe 410
                neuerCode(id, "email").status shouldBe 202
                env.uhr.vor(10.minutes)
                bestaetige(id, "email", env.versand.emailCodeAn(EMAIL)!!).status shouldBe 200
            }
        }
    })
