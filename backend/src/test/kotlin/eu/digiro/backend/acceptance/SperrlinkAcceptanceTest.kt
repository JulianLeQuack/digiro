package eu.digiro.backend.acceptance

import eu.digiro.backend.testhilfe.Antwort
import eu.digiro.backend.testhilfe.Konto
import eu.digiro.backend.testhilfe.Szenario
import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.mitApi
import eu.digiro.backend.versand.Nachricht
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.matchers.string.shouldContain
import io.kotest.matchers.string.shouldMatch
import io.kotest.matchers.string.shouldNotContain
import io.kotest.matchers.string.shouldStartWith
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds

private const val ERFOLG = "Gerät gesperrt"
private const val KNOPF = "Gerät jetzt sperren"
private const val KEIN_GERAET = "kein zu sperrendes Gerät mehr gebunden"

/** Fordert einen Sperr-Link an und liefert dessen Token. */
private suspend fun Szenario.neuerSperrLinkToken(email: String): String {
    env.uhr.vor(61.seconds)
    val bisher = env.versand.alle<Nachricht.SperrLink>().size
    sperrLinkAnfordern(email).status shouldBe 202
    val links = warteAuf<Nachricht.SperrLink>(bisher + 1)
    return Szenario.tokenAusLink(links.last().link)
}

private fun Antwort.nichtErfolg() {
    text shouldNotContain ERFOLG
    text shouldNotContain "<form"
}

class SperrlinkAcceptanceTest :
    FunSpec({
        test("REQ-003 K2: Anforderung für bekannte Adresse sendet einen Sperr-Link auf die öffentliche URL") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                env.uhr.vor(61.seconds)
                val a = sperrLinkAnfordern(k.email)
                a.status shouldBe 202
                a.text shouldBe "{}"
                val link = warteAuf<Nachricht.SperrLink>().single()
                link.an shouldBe k.email
                link.link shouldStartWith "https://digiro.example/sperren?t="
                Szenario.tokenAusLink(link.link) shouldMatch Regex("[A-Za-z0-9_-]{43}")
            }
        }

        test("REQ-003 K8: unbekannte Adresse: gleiche Antwort, nichts versendet") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                env.uhr.vor(61.seconds)
                val bekannt = sperrLinkAnfordern(k.email)
                warteAuf<Nachricht.SperrLink>() // Versand im Hintergrund abwarten, erst dann zählen
                env.uhr.vor(61.seconds)
                val vorher = env.versand.nachrichten.size
                val unbekannt = sperrLinkAnfordern("niemand@example.org")
                unbekannt.status shouldBe bekannt.status
                unbekannt.text shouldBe bekannt.text
                delay(400)
                env.versand.nachrichten.size shouldBe vorher // für die unbekannte Adresse wird nichts versendet
            }
        }

        test("REQ-003 K15: scheitert der Versand, ist die Antwort dieselbe wie bei Erfolg") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                env.uhr.vor(61.seconds)
                val gut = sperrLinkAnfordern(k.email)
                env.uhr.vor(61.seconds)
                env.versand.scheitertFuer = { it is Nachricht.SperrLink }
                val schlecht = sperrLinkAnfordern(k.email)
                schlecht.status shouldBe gut.status
                schlecht.text shouldBe gut.text
            }
        }

        test("REQ-003 K3: GET zeigt nur den Knopf und sperrt nicht") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val t = neuerSperrLinkToken(k.email)
                val a = seite("/sperren?t=$t")
                a.status shouldBe 200
                a.text shouldContain KNOPF
                a.text shouldContain "<form"
                a.text.lowercase() shouldContain "method=\"post\""
                a.text shouldContain t
                a.text shouldNotContain ERFOLG
                a.text.split("<form").size shouldBe 2 // genau ein Formular
                konto(k.token).status shouldBe 200
                seite("/sperren?t=$t").text shouldContain KNOPF // beliebig oft abrufbar, verbraucht nichts
                konto(k.token).status shouldBe 200
            }
        }

        test("REQ-003 K3, K7: POST sperrt das Gerät, zeigt die Bestätigung und löst die Benachrichtigung aus") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val t = neuerSperrLinkToken(k.email)
                val a = formular("/sperren", "t", t)
                a.status shouldBe 200
                a.text shouldContain ERFOLG
                konto(k.token).status shouldBe 401
                warteAuf<Nachricht.GeraetGesperrt>().map { it.an } shouldBe listOf(k.email)
            }
        }

        test("REQ-003 K10: ein zweiter POST sperrt nichts und meldet 'bereits verwendet'") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val t = neuerSperrLinkToken(k.email)
                formular("/sperren", "t", t)
                warteAuf<Nachricht.GeraetGesperrt>()
                val neu = bindeNeu(k)
                val zweiter = formular("/sperren", "t", t)
                zweiter.text shouldContain "bereits verwendet"
                zweiter.nichtErfolg()
                konto(neu).status shouldBe 200
                seite("/sperren?t=$t").text shouldContain "bereits verwendet"
                env.versand.alle<Nachricht.GeraetGesperrt>().size shouldBe 1
            }
        }

        test("REQ-003 K5: Eigenschaft: bis genau 30 Minuten gültig, eine Sekunde später abgelaufen") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val t = neuerSperrLinkToken(k.email)
                env.uhr.vor(30.minutes)
                seite("/sperren?t=$t").text shouldContain KNOPF
                val t2 = neuerSperrLinkToken(k.email)
                env.uhr.vor(30.minutes + 1.seconds)
                val get = seite("/sperren?t=$t2")
                get.text shouldContain "abgelaufen"
                get.text shouldContain "Gerät verloren?"
                get.nichtErfolg()
                val post = formular("/sperren", "t", t2)
                post.text shouldContain "abgelaufen"
                post.nichtErfolg()
                konto(k.token).status shouldBe 200
            }
        }

        test("REQ-003 K9: ein bei 30 Minuten abgelaufener Link sperrt nichts, auch der Link bis 30 Minuten sperrt noch") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val t = neuerSperrLinkToken(k.email)
                env.uhr.vor(30.minutes)
                formular("/sperren", "t", t).text shouldContain ERFOLG
                konto(k.token).status shouldBe 401
            }
        }

        test("REQ-003 K10: zwei parallele POST sperren genau einmal") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val t = neuerSperrLinkToken(k.email)
                val antworten =
                    coroutineScope { (1..2).map { async(Dispatchers.Default) { formular("/sperren", "t", t) } }.awaitAll() }
                antworten.count { it.text.contains(ERFOLG) } shouldBe 1
                antworten.count { it.text.contains("bereits verwendet") } shouldBe 1
                warteAuf<Nachricht.GeraetGesperrt>()
                delay(300)
                env.versand.alle<Nachricht.GeraetGesperrt>().size shouldBe 1
            }
        }

        test("REQ-003 K17: Link aus der Bindungs-Benachrichtigung für Gerät A sperrt das später gebundene Gerät B nicht") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val geraetA = bindeNeu(k)
                val linkA = Szenario.tokenAusLink(warteAuf<Nachricht.NeueBindung>().last().sperrLink)
                val geraetB = bindeNeu(Konto(k.vorgangId, geraetA, k.email, k.mobilnummer))
                val a = formular("/sperren", "t", linkA)
                a.status shouldBe 200
                a.text shouldContain KEIN_GERAET
                a.nichtErfolg()
                konto(geraetB).status shouldBe 200
                // der Link gilt als benutzt
                formular("/sperren", "t", linkA).text shouldContain "bereits verwendet"
                env.versand.alle<Nachricht.GeraetGesperrt>().size shouldBe 0
            }
        }

        test("REQ-003 K17: Link aus der Bindungs-Benachrichtigung sperrt Gerät A, solange es gebunden ist") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val geraetA = bindeNeu(k)
                val linkA = Szenario.tokenAusLink(warteAuf<Nachricht.NeueBindung>().last().sperrLink)
                formular("/sperren", "t", linkA).text shouldContain ERFOLG
                konto(geraetA).status shouldBe 401
            }
        }

        test("REQ-003 K17: angefordert für Gerät A, danach Gerät B gebunden: nichts wird gesperrt") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val t = neuerSperrLinkToken(k.email)
                val geraetB = bindeNeu(k)
                formular("/sperren", "t", t).text shouldContain KEIN_GERAET
                konto(geraetB).status shouldBe 200
            }
        }

        test("REQ-003 K17: wurde das Gerät nach dem Anfordern abgemeldet, sperrt der Link nichts mehr") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val t = neuerSperrLinkToken(k.email)
                abmelden(k.token).status shouldBe 204
                val a = formular("/sperren", "t", t)
                a.text shouldContain KEIN_GERAET
                a.nichtErfolg()
                env.versand.alle<Nachricht.GeraetGesperrt>().size shouldBe 0
            }
        }

        test("REQ-003 K17: Link angefordert ohne gebundenes Gerät sperrt auch ein später gebundenes nicht") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                abmelden(k.token).status shouldBe 204
                val t = neuerSperrLinkToken(k.email)
                val neu = bindeNeu(k)
                val a = formular("/sperren", "t", t)
                a.text shouldContain KEIN_GERAET
                a.nichtErfolg()
                konto(neu).status shouldBe 200
            }
        }

        test("REQ-003 K3: die Sperrseiten setzen die Sicherheits-Kopfzeilen") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val t = neuerSperrLinkToken(k.email)
                val seiten =
                    listOf(
                        seite("/sperren?t=$t"),
                        seite("/sperren?t=" + "A".repeat(43)),
                        seite("/sperren?t=zu-kurz"),
                        formular("/sperren", "t", t),
                        formular("/sperren", "t", t),
                    )
                seiten.forEach { a ->
                    a.status shouldBe 200
                    a.kopfzeilen["Content-Security-Policy"] shouldBe "default-src 'none'; form-action 'self'; frame-ancestors 'none'"
                    a.kopfzeilen["Referrer-Policy"] shouldBe "no-referrer"
                    a.kopfzeilen["Cache-Control"] shouldBe "no-store"
                    a.kopfzeilen["X-Content-Type-Options"] shouldBe "nosniff"
                    (a.kopfzeilen["Content-Type"] ?: "") shouldContain "text/html"
                }
            }
        }

        test("REQ-003 K8: Sperr-Link für unbekannte Adresse ergibt keinen gültigen Link (nichts zu sperren)") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                env.uhr.vor(61.seconds)
                sperrLinkAnfordern("niemand@example.org").status shouldBe 202
                delay(300)
                env.versand.alle<Nachricht.SperrLink>().size shouldBe 0
                konto(k.token).status shouldBe 200
            }
        }

        test("REQ-003 K3, K9, K10, K17: jede Sperrseite zeigt wörtlich Titel und Text, ohne Reste von Platzhaltern") {
            val env = TestUmgebung()
            mitApi(env) {
                val hinweis = "Öffne die App und wähle „Gerät verloren?“, um einen neuen Sperr-Link anzufordern."

                fun Antwort.zeigt(
                    titel: String,
                    absatz: String,
                ) {
                    text shouldContain "<title>$titel</title>"
                    text shouldContain "<h1>$titel</h1>"
                    text shouldContain "<p>$absatz</p>"
                    text shouldNotContain "SperrlinkZeile"
                }
                val k = legeKontoAn()
                val knopf = neuerSperrLinkToken(k.email)
                seite("/sperren?t=$knopf").zeigt(
                    "Gerät sperren",
                    "Mit dem Knopf sperrst du das Gerät, das mit deinem Digiro-Konto verbunden ist. " +
                        "Danach muss es sich neu anmelden.",
                )
                seite("/sperren?t=" + "A".repeat(43)).zeigt("Ungültiger Sperr-Link", "Dieser Sperr-Link ist ungültig. $hinweis")
                seite("/sperren?t=zu-kurz").zeigt("Ungültiger Sperr-Link", "Dieser Sperr-Link ist ungültig. $hinweis")
                formular("/sperren", "t", knopf).zeigt(
                    "Gerät gesperrt",
                    "Das Gerät kann nicht mehr auf dein Konto zugreifen. Du bekommst eine E-Mail. " +
                        "Melde dich in der App auf einem Gerät neu an, wenn du weitermachen möchtest.",
                )
                formular("/sperren", "t", knopf).zeigt(
                    "Sperr-Link bereits verwendet",
                    "Dieser Sperr-Link wurde bereits verwendet. $hinweis",
                )
                seite("/sperren?t=$knopf").zeigt(
                    "Sperr-Link bereits verwendet",
                    "Dieser Sperr-Link wurde bereits verwendet. $hinweis",
                )
                val alt = neuerSperrLinkToken(k.email)
                env.uhr.vor(30.minutes + 1.seconds)
                seite("/sperren?t=$alt").zeigt("Sperr-Link abgelaufen", "Dieser Sperr-Link ist abgelaufen. $hinweis")
                formular("/sperren", "t", alt).zeigt("Sperr-Link abgelaufen", "Dieser Sperr-Link ist abgelaufen. $hinweis")
                val ohneGeraet = neuerSperrLinkToken(k.email)
                formular("/sperren", "t", ohneGeraet).zeigt(
                    "Nichts gesperrt",
                    "Für diesen Sperr-Link ist kein zu sperrendes Gerät mehr gebunden. Der Sperr-Link ist jetzt verbraucht.",
                )
            }
        }
    })
