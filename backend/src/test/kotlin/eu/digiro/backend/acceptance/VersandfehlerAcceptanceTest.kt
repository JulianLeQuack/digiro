package eu.digiro.backend.acceptance

import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.mitApi
import eu.digiro.backend.versand.Nachricht
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import kotlin.time.Duration.Companion.hours
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

private const val EMAIL = "anna@example.org"
private const val MOBIL = "+4915112345678"
private const val MINDEST_NANOS = 150_000_000L

class VersandfehlerAcceptanceTest :
    FunSpec({
        test(
            "REQ-001 K26: scheitert der E-Mail-Versand, antwortet die Registrierung 503 mit Kanal und Vorgang, nach der Mindestantwortzeit",
        ) {
            val env = TestUmgebung()
            mitApi(env) {
                env.versand.scheitertFuer = { it is Nachricht.EmailCode }
                val a = registriere()
                a.status shouldBe 503
                a.text("fehler") shouldBe "versand_fehlgeschlagen"
                a.text("kanal") shouldBe "email"
                a.text("vorgangId")!!.isNotBlank() shouldBe true
                (a.dauerNanos >= MINDEST_NANOS) shouldBe true
            }
        }

        test("REQ-001 K26: die Reservierung wird zurückgenommen, der erneute Versuch sendet nur den fehlenden Kanal, ohne Wartezeit") {
            val env = TestUmgebung()
            mitApi(env) {
                env.versand.scheitertFuer = { it is Nachricht.EmailCode }
                val id = registriere().text("vorgangId")!!
                env.versand.scheitertFuer = { false }
                neuerCode(id, "email").status shouldBe 202
                env.versand.alle<Nachricht.SmsCode>().size shouldBe 1
                env.versand.alle<Nachricht.EmailCode>().size shouldBe 1
                // der Vorgang bleibt: beide Codes lassen sich bestätigen und das Konto anlegen
                bestaetigeBeide(id, EMAIL, MOBIL)
                schliesseAb(id).status shouldBe 201
            }
        }

        test("REQ-001 K26: scheitern beide Kanäle, bleibt der Vorgang, und beide lassen sich sofort erneut anfordern") {
            val env = TestUmgebung()
            mitApi(env) {
                env.versand.scheitertFuer = { true }
                val a = registriere()
                a.status shouldBe 503
                a.text("fehler") shouldBe "versand_fehlgeschlagen"
                env.versand.scheitertFuer = { false }
                env.zahl("SELECT count(*) FROM vorgang") shouldBe 1
                val id =
                    env.abfrage("SELECT id FROM vorgang") {
                        it.next()
                        it.getString(1)
                    }
                neuerCode(id, "email").status shouldBe 202
                neuerCode(id, "sms").status shouldBe 202
            }
        }

        test(
            "REQ-001 K26: dauert der Versand länger als das Budget, antwortet das System 503 nach der Mindestantwortzeit, nicht erst nach dem Versand",
        ) {
            val env = TestUmgebung()
            mitApi(env) {
                env.versand.verzoegerung = 1500.milliseconds
                val a = registriere()
                a.status shouldBe 503
                a.text("fehler") shouldBe "versand_fehlgeschlagen"
                a.text("kanal")!!.isNotBlank() shouldBe true
                (a.dauerNanos >= MINDEST_NANOS) shouldBe true
                (a.dauerNanos < 1_200_000_000L) shouldBe true
            }
        }

        test(
            "REQ-001 K18: gelingt der Versand erst nach dem Budget, bleibt die Reservierung bestehen, nur ein bestätigter Fehler nimmt sie zurück",
        ) {
            fun eintraege(env: TestUmgebung): Int =
                env.datenquelle.connection.use { c ->
                    c.createStatement().use { st ->
                        st.executeQuery("SELECT count(*) FROM versand").use { r ->
                            r.next()
                            r.getInt(1)
                        }
                    }
                }

            val spaet = TestUmgebung()
            mitApi(spaet) {
                spaet.versand.verzoegerung = 700.milliseconds // Budget der Testumgebung: 100 ms
                registriere().status shouldBe 503
                spaet.versand.warteBis { spaet.versand.nachrichten.size == 2 } shouldBe true
                eintraege(spaet) shouldBe 2
            }
            val fehler = TestUmgebung()
            mitApi(fehler) {
                fehler.versand.scheitertFuer = { true }
                registriere().status shouldBe 503
                eintraege(fehler) shouldBe 0
            }
        }

        test("REQ-019 K10: scheitert bei der Anmeldung der SMS-Versand, kommt 503 mit Kanal, der erneute Versuch sendet nur die SMS") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                env.uhr.vor(61.seconds)
                env.versand.scheitertFuer = { it is Nachricht.SmsCode }
                val a = melde(konto.email)
                a.status shouldBe 503
                a.text("fehler") shouldBe "versand_fehlgeschlagen"
                a.text("kanal") shouldBe "sms"
                val id = a.text("vorgangId")!!
                env.versand.scheitertFuer = { false }
                val emailCodesVorher = env.versand.alle<Nachricht.EmailCode>().size
                neuerCode(id, "sms").status shouldBe 202
                env.versand.alle<Nachricht.EmailCode>().size shouldBe emailCodesVorher
                bestaetigeBeide(id, konto.email, konto.mobilnummer)
                schliesseAb(id, null).status shouldBe 201
            }
        }

        test("REQ-001 K27: ein Vorgang ist 24 Stunden bekannt, danach 404 vorgang_unbekannt") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                env.uhr.vor(24.hours)
                schliesseAb(id).status shouldBe 409 // Vorgang noch bekannt, aber nicht bestätigt
                env.uhr.vor(1.seconds)
                val a = bestaetige(id, "email", env.versand.emailCodeAn(EMAIL)!!)
                a.status shouldBe 404
                a.text("fehler") shouldBe "vorgang_unbekannt"
                schliesseAb(id).status shouldBe 404
                neuerCode(id, "email").status shouldBe 404
            }
        }
    })
