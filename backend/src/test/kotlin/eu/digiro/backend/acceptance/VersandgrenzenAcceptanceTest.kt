package eu.digiro.backend.acceptance

import eu.digiro.backend.testhilfe.Antwort
import eu.digiro.backend.testhilfe.Szenario
import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.mitApi
import eu.digiro.backend.versand.Nachricht
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import java.time.Instant
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds

private const val EMAIL = "anna@example.org"
private const val MOBIL = "+4915112345678"

private fun Antwort.warten(
    kanal: String,
    grund: String,
    bis: Instant,
) {
    status shouldBe 429
    text("fehler") shouldBe "warten"
    text("kanal") shouldBe kanal
    text("grund") shouldBe grund
    Instant.parse(text("wartenBis")!!) shouldBe bis
}

private suspend fun Szenario.registriereMit(
    email: String,
    mobil: String,
) = registriere(registrierungBody(email = email, mobilnummer = mobil))

class VersandgrenzenAcceptanceTest :
    FunSpec({
        test("REQ-001 K17: ein zweiter Code nach 59 Sekunden wird abgelehnt (frist), nach 60 Sekunden erlaubt") {
            val env = TestUmgebung()
            mitApi(env) {
                val start = env.uhr.instant()
                val id = vorgangId(registriere())
                env.uhr.vor(59.seconds)
                neuerCode(id, "email").warten("email", "frist", start.plusSeconds(60))
                env.versand.alle<Nachricht.EmailCode>().size shouldBe 1
                env.uhr.vor(1.seconds)
                neuerCode(id, "email").status shouldBe 202
                env.versand.alle<Nachricht.EmailCode>().size shouldBe 2
            }
        }

        test("REQ-001 K18: die sechste Nachricht in 60 Minuten wird abgelehnt (limit) mit wartenBis, danach wieder erlaubt") {
            val env = TestUmgebung()
            mitApi(env) {
                val start = env.uhr.instant()
                val id = vorgangId(registriere())
                repeat(4) {
                    env.uhr.vor(60.seconds)
                    neuerCode(id, "email").status shouldBe 202
                }
                env.uhr.vor(60.seconds)
                neuerCode(id, "email").warten("email", "limit", start.plusSeconds(3600))
                env.versand.alle<Nachricht.EmailCode>().size shouldBe 5
                env.uhr.vor(3600.seconds - 301.seconds) // jetzt: Start + 59 min 59 s
                neuerCode(id, "email").status shouldBe 429
                env.uhr.vor(1.seconds)
                neuerCode(id, "email").status shouldBe 202
            }
        }

        test("REQ-001 K18: Anmelde-Hinweise zählen zur Grenze mit") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                val zaehlerBasis = 1 // der E-Mail-Code der Registrierung
                repeat(5 - zaehlerBasis) { i ->
                    env.uhr.vor(61.seconds)
                    registriereMit(konto.email, "+491511000000$i").status shouldBe 202
                }
                env.versand.alle<Nachricht.AnmeldeHinweis>().size shouldBe 4
                env.uhr.vor(61.seconds)
                val a = registriereMit(konto.email, "+491512000000")
                a.status shouldBe 429
                a.text("grund") shouldBe "limit"
                a.text("kanal") shouldBe "email"
                env.versand.alle<Nachricht.AnmeldeHinweis>().size shouldBe 4
            }
        }

        test("REQ-003 K11: Sperr-Link-Anforderungen unterliegen derselben Frist und Grenze") {
            val env = TestUmgebung()
            mitApi(env) {
                val start = env.uhr.instant()
                sperrLinkAnfordern(EMAIL).status shouldBe 202
                env.uhr.vor(59.seconds)
                sperrLinkAnfordern(EMAIL).warten("email", "frist", start.plusSeconds(60))
                env.uhr.vor(1.seconds)
                repeat(4) {
                    sperrLinkAnfordern(EMAIL).status shouldBe 202
                    env.uhr.vor(60.seconds)
                }
                val a = sperrLinkAnfordern(EMAIL)
                a.status shouldBe 429
                a.text("grund") shouldBe "limit"
                a.text("kanal") shouldBe "email"
            }
        }

        test("REQ-003 K15: die Reservierung eines Sperr-Links bleibt auch nach einem Versandfehler bestehen") {
            val env = TestUmgebung()
            mitApi(env) {
                legeKontoAn()
                env.uhr.vor(61.seconds)
                env.versand.scheitertFuer = { it is Nachricht.SperrLink }
                sperrLinkAnfordern(EMAIL).status shouldBe 202
                env.versand.warteBis { env.versand.versuche >= 3 }
                env.uhr.vor(30.seconds)
                sperrLinkAnfordern(EMAIL).status shouldBe 429
            }
        }

        test("REQ-003 K15: auch für eine unbekannte Adresse wird reserviert (gleiche Wartezeit wie bei bekannter)") {
            val env = TestUmgebung()
            mitApi(env) {
                sperrLinkAnfordern("unbekannt@example.org").status shouldBe 202
                env.uhr.vor(30.seconds)
                sperrLinkAnfordern("unbekannt@example.org").status shouldBe 429
            }
        }

        test("REQ-019 K8: Benachrichtigungen (Bindung, Sperre) zählen nicht zur Grenze") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                env.uhr.vor(61.seconds)
                val id = vorgangId(melde(konto.email))
                bestaetigeBeide(id, konto.email, konto.mobilnummer)
                env.uhr.vor(61.seconds)
                val neuesToken = schliesseAb(id, null).text("geraeteToken")!!
                warteAuf<Nachricht.NeueBindung>()
                sperre(neuesToken).status shouldBe 204
                warteAuf<Nachricht.GeraetGesperrt>()
                // gezählt: Registrierung + Anmeldung (je 1 E-Mail-Code); die beiden Benachrichtigungen nicht.
                // Wären sie gezählt, läge die letzte Nachricht höchstens 1 s zurück und die 60-Sekunden-Regel schlüge zu.
                sperrLinkAnfordern(konto.email).status shouldBe 202
                repeat(2) {
                    env.uhr.vor(61.seconds)
                    sperrLinkAnfordern(konto.email).status shouldBe 202
                }
            }
        }

        test("REQ-001 K31: ist nur die Mobilnummer an der Grenze, wird an keinen gesendet, nichts reserviert") {
            val env = TestUmgebung()
            mitApi(env) {
                val start = env.uhr.instant()
                registriereMit("erste@example.org", MOBIL).status shouldBe 202
                val vorher = env.versand.nachrichten.size
                env.uhr.vor(30.seconds)
                registriereMit("zweite@example.org", MOBIL).warten("sms", "frist", start.plusSeconds(60))
                env.versand.nachrichten.size shouldBe vorher
                env.uhr.vor(30.seconds)
                // wäre für "zweite" reserviert worden, läge das erst 30 s zurück und die Registrierung würde abgelehnt
                registriereMit("zweite@example.org", MOBIL).status shouldBe 202
            }
        }

        test("REQ-001 K31: ist nur die E-Mail-Adresse an der Grenze, wird an keinen gesendet, nichts reserviert") {
            val env = TestUmgebung()
            mitApi(env) {
                val start = env.uhr.instant()
                registriereMit(EMAIL, MOBIL).status shouldBe 202
                val vorher = env.versand.nachrichten.size
                env.uhr.vor(30.seconds)
                registriereMit(EMAIL, "+4915199999999").warten("email", "frist", start.plusSeconds(60))
                env.versand.nachrichten.size shouldBe vorher
                env.uhr.vor(30.seconds)
                registriereMit(EMAIL, "+4915199999999").status shouldBe 202
            }
        }

        test("REQ-001 K31: sind beide an der Grenze, nennt die Antwort den Kanal mit dem späteren wartenBis") {
            val env = TestUmgebung()
            mitApi(env) {
                val start = env.uhr.instant()
                registriereMit(EMAIL, "+4915100000001").status shouldBe 202
                env.uhr.vor(20.seconds)
                registriereMit("andere@example.org", MOBIL).status shouldBe 202
                env.uhr.vor(10.seconds)
                registriereMit(EMAIL, MOBIL).warten("sms", "frist", start.plusSeconds(80))
                env.uhr.vor(60.seconds)
                registriereMit(EMAIL, MOBIL).status shouldBe 202
            }
        }

        test("REQ-019 K8: bei der Anmeldung gelten dieselben Grenzen, auch wenn nur ein Kanal an der Grenze ist") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                env.uhr.vor(61.seconds)
                melde(konto.email).status shouldBe 202
                env.uhr.vor(30.seconds)
                val a = melde(konto.email)
                a.status shouldBe 429
                a.text("grund") shouldBe "frist"
                env.uhr.vor(31.seconds)
                melde(konto.email).status shouldBe 202
            }
        }

        test("REQ-001 K18: die Zählung gilt je Empfänger, eine andere Adresse ist nicht betroffen") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                repeat(4) {
                    env.uhr.vor(60.seconds)
                    neuerCode(id, "email")
                }
                env.uhr.vor(60.seconds)
                neuerCode(id, "email").status shouldBe 429
                neuerCode(id, "sms").status shouldBe 202
                env.uhr.vor(1.minutes)
                registriereMit("andere@example.org", "+4915100000002").status shouldBe 202
            }
        }
    })
