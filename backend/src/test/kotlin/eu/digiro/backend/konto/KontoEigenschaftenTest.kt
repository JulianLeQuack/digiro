package eu.digiro.backend.konto

import eu.digiro.backend.testhilfe.AufzeichnenderVersand
import eu.digiro.backend.testhilfe.LogErfasser
import eu.digiro.backend.testhilfe.Szenario
import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.mitApi
import eu.digiro.backend.versand.Nachricht
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.matchers.string.shouldContain
import io.kotest.matchers.string.shouldNotContain
import io.kotest.property.Arb
import io.kotest.property.arbitrary.element
import io.kotest.property.arbitrary.int
import io.kotest.property.arbitrary.list
import io.kotest.property.arbitrary.map
import io.kotest.property.checkAll
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

private val buchstaben = ('a'..'z').toList()

private fun zufallswort(n: Int) = Arb.list(Arb.element(buchstaben), n..n).map { it.joinToString("") }

private val adresse = zufallswort(10).map { "$it@example.org" }

private val mobilnummer = Arb.list(Arb.int(0..9), 9..9).map { "+49151" + it.joinToString("") }

private const val ERFOLG = "Gerät gesperrt"

private sealed interface Op {
    data object Binden : Op

    data object Abmelden : Op

    data object Sperren : Op

    data object LinkAnfordern : Op

    data class Bestaetigen(
        val index: Int,
    ) : Op
}

private val ops: Arb<Op> =
    Arb.int(0..8).map {
        when (it) {
            0, 1 -> Op.Binden
            2 -> Op.Abmelden
            3 -> Op.Sperren
            4, 5 -> Op.LinkAnfordern
            else -> Op.Bestaetigen(it)
        }
    }

private class Link(
    val token: String,
    val geraet: String?,
    var benutzt: Boolean = false,
)

class KontoEigenschaftenTest :
    FunSpec({
        test("REQ-019 K3, K9: Eigenschaft 11: nach n parallelen Bindungen ist genau ein Token gültig") {
            checkAll(4, Arb.int(2..6)) { n ->
                val env = TestUmgebung()
                mitApi(env) {
                    val k = legeKontoAn()
                    val kontoId = kontoId(k.email)
                    val ids = (1..n).map { vorgangDirekt("anmeldung", kontoId = kontoId) }
                    val antworten = coroutineScope { ids.map { async(Dispatchers.Default) { schliesseAb(it, null) } }.awaitAll() }
                    val tokens = antworten.map { it.text("geraeteToken")!! } + k.token
                    tokens.count { konto(it).status == 200 } shouldBe 1
                    tokens.count { konto(it).status == 401 } shouldBe n
                }
            }
        }

        test(
            "REQ-003 K3, K17: Eigenschaft 12: ein bestätigter Sperr-Link sperrt genau dann, wenn das bei seiner Erzeugung gebundene Gerät noch gebunden ist",
        ) {
            checkAll(6, Arb.list(ops, 3..9)) { folge ->
                val env = TestUmgebung()
                mitApi(env) {
                    val k = legeKontoAn()
                    val kontoId = kontoId(k.email)
                    var aktuell: String? = k.token
                    val links = mutableListOf<Link>()
                    var linkAnforderungen = 0
                    folge.forEach { op ->
                        when (op) {
                            Op.Binden -> {
                                val id = vorgangDirekt("anmeldung", kontoId = kontoId)
                                aktuell = schliesseAb(id, null).text("geraeteToken")
                            }

                            Op.Abmelden -> {
                                aktuell?.let { abmelden(it).status shouldBe 204 }.also { aktuell = null }
                            }

                            Op.Sperren -> {
                                aktuell?.let { sperre(it).status shouldBe 204 }.also { aktuell = null }
                            }

                            Op.LinkAnfordern -> {
                                if (linkAnforderungen < 3) {
                                    linkAnforderungen++
                                    env.uhr.vor(61.seconds)
                                    sperrLinkAnfordern(k.email).status shouldBe 202
                                    val nachricht = warteAuf<Nachricht.SperrLink>(linkAnforderungen).last()
                                    links += Link(Szenario.tokenAusLink(nachricht.link), aktuell)
                                }
                            }

                            is Op.Bestaetigen -> {
                                if (links.isNotEmpty()) {
                                    val l = links[op.index % links.size]
                                    val a = formular("/sperren", "t", l.token)
                                    val sollSperren = !l.benutzt && l.geraet != null && l.geraet == aktuell
                                    (a.text.contains(ERFOLG)) shouldBe sollSperren
                                    if (l.benutzt) a.text shouldContain "bereits verwendet"
                                    l.benutzt = true
                                    if (sollSperren) aktuell = null
                                }
                            }
                        }
                        // das Modell stimmt jederzeit mit dem System überein
                        aktuell?.let { konto(it).status shouldBe 200 }
                    }
                    links
                        .mapNotNull { it.geraet }
                        .distinct()
                        .filter { it != aktuell }
                        .forEach { konto(it).status shouldBe 401 }
                }
            }
        }

        test(
            "REQ-001 K25: Eigenschaft 13: bei n parallelen Registrierungen mit derselben E-Mail-Adresse oder Mobilnummer entsteht höchstens ein Konto",
        ) {
            checkAll(4, Arb.int(2..8), Arb.element(true, false)) { n, gleicheEmail ->
                val env = TestUmgebung()
                mitApi(env) {
                    val ids =
                        (1..n).map { i ->
                            vorgangDirekt(
                                "registrierung",
                                email = if (gleicheEmail) "gleich@example.org" else "n$i@example.org",
                                mobilnummer = if (gleicheEmail) "+49151100000%02d".format(i) else "+4915112345678",
                            )
                        }
                    val antworten = coroutineScope { ids.map { async(Dispatchers.Default) { schliesseAb(it) } }.awaitAll() }
                    antworten.count { it.status == 201 } shouldBe 1
                    env.zahl("SELECT count(*) FROM konto") shouldBe 1
                }
            }
        }

        test("Artikel 13: Eigenschaft 14: die Log-Ausgabe enthält weder Namen, E-Mail-Adresse, Mobilnummer, Code noch Token") {
            checkAll(4, zufallswort(9), zufallswort(9), adresse, mobilnummer) { vorname, nachname, email, mobil ->
                val env = TestUmgebung()
                LogErfasser().use { log ->
                    val geheimnisse = mutableListOf(vorname, nachname, email, mobil)
                    mitApi(env) {
                        val k = legeKontoAn(email = email, mobilnummer = mobil, vorname = vorname, nachname = nachname)
                        geheimnisse += k.token
                        // Fehlerpfade, die loggen: Versand der Benachrichtigung scheitert, ungültige Eingaben
                        env.versand.scheitertFuer = { it is Nachricht.NeueBindung || it is Nachricht.GeraetGesperrt }
                        val neu = bindeNeu(k)
                        geheimnisse += neu
                        rohePost("/v1/registrierungen", """{"vorname": "$vorname", "email": """)
                        registriere(registrierungBody(vorname = vorname, nachname = "$nachname 1", email = email, mobilnummer = mobil))
                        sperre(neu)
                        delay(300)
                        geheimnisse += env.versand.alle<Nachricht.EmailCode>().map { it.code }
                        geheimnisse += env.versand.alle<Nachricht.SmsCode>().map { it.code }
                    }
                    val ausgabe = log.texte().joinToString("\n")
                    geheimnisse.forEach { ausgabe shouldNotContain it }
                }
            }
        }

        test(
            "REQ-019 K6: Eigenschaft 15: Antwort von Anmeldung, neuem Code und Sperr-Link ist gleich, ob ein Konto existiert oder nicht, und ob der Versand scheitert",
        ) {
            checkAll(3, adresse, adresse, mobilnummer) { bekannt, unbekannt, mobil ->
                if (bekannt == unbekannt) return@checkAll
                val env = TestUmgebung()
                mitApi(env) {
                    legeKontoAn(email = bekannt, mobilnummer = mobil)
                    env.uhr.vor(61.seconds)
                    val a1 = melde(bekannt)
                    val a2 = melde(unbekannt)
                    a2.status shouldBe a1.status
                    a2.json!!.keys shouldBe a1.json!!.keys
                    env.uhr.vor(61.seconds)
                    val c1 = neuerCode(vorgangId(a1), "email")
                    val c2 = neuerCode(vorgangId(a2), "email")
                    c2.status shouldBe c1.status
                    c2.text shouldBe c1.text
                    env.uhr.vor(61.seconds)
                    val s1 = sperrLinkAnfordern(bekannt)
                    val s2 = sperrLinkAnfordern(unbekannt)
                    s2.status shouldBe s1.status
                    s2.text shouldBe s1.text
                    env.uhr.vor(61.seconds)
                    env.versand.scheitertFuer = { it is Nachricht.SperrLink }
                    val f1 = sperrLinkAnfordern(bekannt)
                    val f2 = sperrLinkAnfordern(unbekannt)
                    f1.status shouldBe s1.status
                    f1.text shouldBe s1.text
                    f2.status shouldBe s2.status
                    f2.text shouldBe s2.text
                }
            }
        }

        test(
            "REQ-001 K23: Eigenschaft 16: Registrierung, Anmeldung und neuer Code antworten bei jedem Versandverlauf nach der Mindestantwortzeit",
        ) {
            // Werte verkleinert: Budget 100 ms, Mindestantwortzeit 150 ms; Toleranz 250 ms
            val modi = listOf("sofort", "langsam", "ueber_budget", "fehler")
            checkAll(
                8,
                Arb.element(modi),
                Arb.element("registrierung", "anmeldung_bekannt", "anmeldung_unbekannt", "code"),
            ) { modus, route ->
                val env = TestUmgebung()
                mitApi(env) {
                    val k = legeKontoAn()
                    val vorgang = vorgangId(registriere(registrierungBody(email = "zweite@example.org", mobilnummer = "+4915100000009")))
                    env.uhr.vor(61.seconds)
                    when (modus) {
                        "langsam" -> env.versand.verzoegerung = 60.milliseconds
                        "ueber_budget" -> env.versand.verzoegerung = 700.milliseconds
                        "fehler" -> env.versand.scheitertFuer = { true }
                    }
                    val a =
                        when (route) {
                            "registrierung" -> registriere(registrierungBody(email = "dritte@example.org", mobilnummer = "+4915100000008"))
                            "anmeldung_bekannt" -> melde(k.email)
                            "anmeldung_unbekannt" -> melde("niemand@example.org")
                            else -> neuerCode(vorgang, "email")
                        }
                    val ms = a.dauerNanos / 1_000_000
                    (ms >= 150) shouldBe true
                    (ms <= 150 + 250) shouldBe true
                    // Antwort mit Versand: nie vor dem Versand-Ergebnis erfolgreich gemeldet
                    if (modus == "fehler" && route != "anmeldung_unbekannt") a.status shouldBe 503
                    if (modus == "sofort") (a.status == 202) shouldBe true
                }
            }
        }
    })
