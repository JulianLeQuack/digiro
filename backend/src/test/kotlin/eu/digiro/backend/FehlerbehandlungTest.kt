package eu.digiro.backend

import eu.digiro.backend.testhilfe.TestDatenbank
import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.mitApi
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.collections.shouldBeEmpty
import io.kotest.matchers.shouldBe
import io.kotest.matchers.shouldNotBe
import io.kotest.matchers.string.shouldContain
import io.kotest.matchers.string.shouldNotContain
import java.sql.Connection
import java.sql.SQLException
import javax.sql.DataSource

/** Datenquelle, die sich im Test "abschalten" lässt (Datenbank nicht erreichbar). */
private class SchaltbareDatenquelle(
    private val echt: DataSource,
) : DataSource by echt {
    @Volatile var kaputt = false

    override fun getConnection(): Connection =
        if (kaputt) throw SQLException("Verbindung zu geheim-host:5432 verweigert") else echt.connection

    override fun getConnection(
        benutzer: String?,
        passwort: String?,
    ): Connection = getConnection()
}

class FehlerbehandlungTest :
    FunSpec({
        test("REQ-001 K1: ungültiges JSON ergibt 400 ohne Echo der Eingabe, es wird nichts versendet") {
            val env = TestUmgebung()
            mitApi(env) {
                val kaputt = """{"vorname": "GEHEIMNIS-4711", "email": """
                listOf("/v1/registrierungen", "/v1/anmeldungen", "/v1/sperrlinks").forEach { pfad ->
                    val a = rohePost(pfad, kaputt)
                    a.status shouldBe 400
                    a.text shouldNotContain "GEHEIMNIS-4711"
                }
                val a = rohePost("/v1/registrierungen", "kein json GEHEIMNIS-4711")
                a.status shouldBe 400
                a.text shouldNotContain "GEHEIMNIS-4711"
                env.versand.versuche shouldBe 0
                env.versand.nachrichten.shouldBeEmpty()
            }
        }

        test("REQ-001 K1: ein Anfragekörper über 16 KB ergibt 413 ohne Verarbeitung, genau 16 KB werden noch gelesen") {
            val env = TestUmgebung()
            mitApi(env) {
                val grenze = 16 * 1024

                fun koerper(laenge: Int): String = "{\"vorname\":\"GEHEIMNIS-4711\",\"x\":\"" + "a".repeat(laenge - 35) + "\"}"
                listOf("/v1/registrierungen", "/v1/anmeldungen", "/v1/sperrlinks").forEach { pfad ->
                    val zuGross = rohePost(pfad, koerper(grenze + 1))
                    zuGross.status shouldBe 413
                    zuGross.text shouldNotContain "GEHEIMNIS-4711"
                    rohePost(pfad, koerper(grenze)).status shouldNotBe 413
                }
                val riesig = rohePost("/v1/registrierungen", koerper(5 * 1024 * 1024))
                riesig.status shouldBe 413
                env.versand.versuche shouldBe 0
            }
        }

        test("REQ-001 K1: ein Feld mit falschem Typ ergibt 400 ohne Echo") {
            val env = TestUmgebung()
            mitApi(env) {
                val a = rohePost("/v1/anmeldungen", """{"email": {"geheim": "GEHEIMNIS-4711"}}""")
                a.status shouldBe 400
                a.text shouldNotContain "GEHEIMNIS-4711"
                env.versand.versuche shouldBe 0
            }
        }

        test("REQ-019 K10: ist die Datenbank nicht erreichbar, antworten Routen mit 503 nicht_verfuegbar ohne Details") {
            val db = SchaltbareDatenquelle(TestDatenbank.neu())
            val env = TestUmgebung(datenquelle = db)
            mitApi(env) {
                val konto = legeKontoAn()
                db.kaputt = true
                val a = melde(konto.email)
                a.status shouldBe 503
                a.text("fehler") shouldBe "nicht_verfuegbar"
                a.text shouldNotContain "geheim-host"
                val r = registriere(registrierungBody(email = "neu@example.org", mobilnummer = "+4915187654321"))
                r.status shouldBe 503
                r.text("fehler") shouldBe "nicht_verfuegbar"
            }
        }

        test("REQ-003 K12: ist die Datenbank nicht erreichbar, ist das kein 401 (die App würde sonst alle Daten löschen)") {
            val db = SchaltbareDatenquelle(TestDatenbank.neu())
            val env = TestUmgebung(datenquelle = db)
            mitApi(env) {
                val konto = legeKontoAn()
                db.kaputt = true
                val a = konto(konto.token)
                a.status shouldBe 503
                a.text("fehler") shouldBe "nicht_verfuegbar"
                db.kaputt = false
                konto(konto.token).status shouldBe 200
            }
        }

        test("REQ-003 K3: Sperrlink-Token mit ungültigem Format ergibt die Seite 'ungültig' ohne Echo und ohne Formular") {
            val env = TestUmgebung()
            mitApi(env) {
                legeKontoAn()
                val boese =
                    listOf(
                        "<script>alert(1)</script>",
                        "\"><img src=x onerror=alert(1)>",
                        "kurz",
                        "a".repeat(500),
                        "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA?x=1",
                    )
                boese.forEach { t ->
                    val get = seite("/sperren?t=" + java.net.URLEncoder.encode(t, Charsets.UTF_8))
                    get.status shouldBe 200
                    get.text shouldContain "ungültig"
                    get.text shouldNotContain "alert(1)"
                    get.text shouldNotContain "onerror"
                    get.text shouldNotContain t
                    get.text shouldNotContain "<form"
                    val post = formular("/sperren", "t", t)
                    post.status shouldBe 200
                    post.text shouldContain "ungültig"
                    post.text shouldNotContain "alert(1)"
                    post.text shouldNotContain t
                }
                seite("/sperren").text shouldContain "ungültig"
            }
        }

        test("REQ-003 K3: wohlgeformter, aber unbekannter Sperrlink-Token ergibt 'ungültig' und sperrt nichts") {
            val env = TestUmgebung()
            mitApi(env) {
                val konto = legeKontoAn()
                val unbekannt = "A".repeat(43)
                seite("/sperren?t=$unbekannt").text shouldContain "ungültig"
                formular("/sperren", "t", unbekannt).text shouldContain "ungültig"
                konto(konto.token).status shouldBe 200
            }
        }
    })
