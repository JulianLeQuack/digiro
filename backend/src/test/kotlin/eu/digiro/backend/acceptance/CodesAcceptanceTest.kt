package eu.digiro.backend.acceptance

import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.anderer
import eu.digiro.backend.testhilfe.mitApi
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds

private const val EMAIL = "anna@example.org"
private const val MOBIL = "+4915112345678"

class CodesAcceptanceTest :
    FunSpec({
        test("REQ-001 K13: ein falscher Code wird abgelehnt und die verbleibenden Versuche werden genannt") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                val richtig = env.versand.emailCodeAn(EMAIL)!!
                (1..4).forEach { n ->
                    val a = bestaetige(id, "email", anderer(richtig))
                    a.status shouldBe 400
                    a.text("fehler") shouldBe "code_falsch"
                    a.text("kanal") shouldBe "email"
                    a.text("verbleibendeVersuche") shouldBe (5 - n).toString()
                }
            }
        }

        test("REQ-001 K14: nach fünf falschen Eingaben wird auch der richtige Code abgelehnt (zu_viele_versuche)") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                val richtig = env.versand.emailCodeAn(EMAIL)!!
                val letzte = (1..5).map { bestaetige(id, "email", anderer(richtig)) }.last()
                // der fünfte Fehlversuch meldet entweder 0 verbleibende Versuche (400) oder gleich zu_viele_versuche (410)
                if (letzte.status == 400) letzte.text("verbleibendeVersuche") shouldBe "0" else letzte.status shouldBe 410
                val danach = bestaetige(id, "email", richtig)
                danach.status shouldBe 410
                danach.text("fehler") shouldBe "code_ungueltig"
                danach.text("grund") shouldBe "zu_viele_versuche"
                danach.text("kanal") shouldBe "email"
                bestaetige(id, "email", anderer(richtig)).text("grund") shouldBe "zu_viele_versuche"
                env.abfrage("SELECT max(fehlversuche) FROM code") {
                    it.next()
                    it.getInt(1)
                } shouldBe 5
            }
        }

        test("REQ-001 K14: der andere Kanal bleibt von den Fehlversuchen unberührt") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                repeat(6) { bestaetige(id, "email", anderer(env.versand.emailCodeAn(EMAIL)!!)) }
                bestaetige(id, "sms", env.versand.smsCodeAn(MOBIL)!!).status shouldBe 200
            }
        }

        test("REQ-001 K15: ein Code ist nach genau 10 Minuten noch gültig, eine Sekunde später abgelehnt (abgelaufen)") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                env.uhr.vor(10.minutes)
                bestaetige(id, "email", env.versand.emailCodeAn(EMAIL)!!).status shouldBe 200
                env.uhr.vor(1.seconds)
                val a = bestaetige(id, "sms", env.versand.smsCodeAn(MOBIL)!!)
                a.status shouldBe 410
                a.text("fehler") shouldBe "code_ungueltig"
                a.text("grund") shouldBe "abgelaufen"
                a.text("kanal") shouldBe "sms"
            }
        }

        test("REQ-001 K15: ein abgelaufener Code wird mit einem neuen Code ersetzt, der neue funktioniert") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                env.uhr.vor(10.minutes + 1.seconds)
                neuerCode(id, "email").status shouldBe 202
                bestaetige(id, "email", env.versand.emailCodeAn(EMAIL)!!).status shouldBe 200
            }
        }

        test("REQ-001 K16: ein neuer Code macht den bisherigen für denselben Empfänger ungültig") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                val alt = env.versand.emailCodeAn(EMAIL)!!
                env.uhr.vor(61.seconds)
                neuerCode(id, "email").status shouldBe 202
                var neu = env.versand.emailCodeAn(EMAIL)!!
                while (neu == alt) { // sehr unwahrscheinlich: gleicher Zufallscode
                    env.uhr.vor(61.seconds)
                    neuerCode(id, "email")
                    neu = env.versand.emailCodeAn(EMAIL)!!
                }
                val a = bestaetige(id, "email", alt)
                (a.status in listOf(400, 410)) shouldBe true
                bestaetige(id, "email", neu).status shouldBe 200
            }
        }

        test("REQ-001 K16: ein neuer Code setzt den Fehlversuchszähler dieses Empfängers zurück") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                repeat(5) { bestaetige(id, "email", anderer(env.versand.emailCodeAn(EMAIL)!!)) }
                env.uhr.vor(61.seconds)
                neuerCode(id, "email").status shouldBe 202
                bestaetige(id, "email", env.versand.emailCodeAn(EMAIL)!!).status shouldBe 200
            }
        }
    })
