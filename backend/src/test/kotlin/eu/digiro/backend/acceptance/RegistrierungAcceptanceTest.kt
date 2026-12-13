package eu.digiro.backend.acceptance

import eu.digiro.backend.RechtstextFassung
import eu.digiro.backend.Rechtstexte
import eu.digiro.backend.testhilfe.TEST_RECHTSTEXTE
import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.anderer
import eu.digiro.backend.testhilfe.mitApi
import eu.digiro.backend.versand.Nachricht
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.collections.shouldBeEmpty
import io.kotest.matchers.collections.shouldHaveSize
import io.kotest.matchers.shouldBe
import io.kotest.matchers.string.shouldMatch
import kotlin.time.Duration.Companion.seconds

private const val EMAIL = "anna@example.org"
private const val MOBIL = "+4915112345678"

class RegistrierungAcceptanceTest :
    FunSpec({
        test("REQ-001 K1: gültige Angaben senden je einen Code an E-Mail und SMS (Attrappe)") {
            val env = TestUmgebung()
            mitApi(env) {
                val r = registriere()
                r.status shouldBe 202
                vorgangId(r).isNotBlank() shouldBe true
                env.versand.alle<Nachricht.EmailCode>().map { it.an } shouldBe listOf(EMAIL)
                env.versand.alle<Nachricht.SmsCode>().map { it.an } shouldBe listOf(MOBIL)
                env.versand.emailCodeAn(EMAIL)!! shouldMatch Regex("[0-9]{6}")
                env.versand.smsCodeAn(MOBIL)!! shouldMatch Regex("[0-9]{6}")
            }
        }

        test("REQ-001 K5, K7: beide Codes, dann Abschluss legt das Konto an und gibt Token und Kontodaten zurück") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                val e = bestaetige(id, "email", env.versand.emailCodeAn(EMAIL)!!)
                e.status shouldBe 200
                e.text("emailBestaetigt") shouldBe "true"
                e.text("smsBestaetigt") shouldBe "false"
                val s = bestaetige(id, "sms", env.versand.smsCodeAn(MOBIL)!!)
                s.status shouldBe 200
                s.text("smsBestaetigt") shouldBe "true"
                val a = schliesseAb(id)
                a.status shouldBe 201
                val token = a.text("geraeteToken")!!
                token.isNotBlank() shouldBe true
                a.json!!["konto"].toString() shouldBe
                    """{"vorname":"Anna-Lena","nachname":"O'Brien","email":"$EMAIL","mobilnummer":"$MOBIL"}"""
                konto(token).status shouldBe 200
                konto(token).text("email") shouldBe EMAIL
                env.zahl("SELECT count(*) FROM konto") shouldBe 1
            }
        }

        test("REQ-001 K7: ohne beide bestätigte Codes ist kein Abschluss möglich (nicht_bestaetigt), nur E-Mail genügt nicht") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                schliesseAb(id).text("fehler") shouldBe "nicht_bestaetigt"
                bestaetige(id, "email", env.versand.emailCodeAn(EMAIL)!!)
                val a = schliesseAb(id)
                a.status shouldBe 409
                a.text("fehler") shouldBe "nicht_bestaetigt"
                env.zahl("SELECT count(*) FROM konto") shouldBe 0
            }
        }

        test("REQ-001 K4: die E-Mail-Adresse wird getrimmt und klein geschrieben gesendet und gespeichert") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere(registrierungBody(email = "  Anna@Example.ORG ")))
                env.versand.emailCodeAn(EMAIL) shouldMatch Regex("[0-9]{6}")
                bestaetigeBeide(id, EMAIL, MOBIL)
                schliesseAb(id).status shouldBe 201
                env.abfrage("SELECT email FROM konto") {
                    it.next()
                    it.getString(1)
                } shouldBe EMAIL
            }
        }

        test("REQ-001 K29: das Konto speichert Zeitpunkt und die beim Abschluss gesendeten Versionen") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                bestaetigeBeide(id, EMAIL, MOBIL)
                val zeitpunkt = env.uhr.instant()
                schliesseAb(id).status shouldBe 201
                env.abfrage("SELECT nutzungsbedingungen_version, datenschutz_version, zustimmung_am FROM konto") {
                    it.next()
                    Triple(it.getString(1), it.getString(2), it.getTimestamp(3).toInstant())
                } shouldBe Triple("NB-1", "DS-1", zeitpunkt)
            }
        }

        context("REQ-001 K8-K12, K28: ungültige Eingaben ergeben 422 mit Feld und Grund, nichts wird versendet") {
            data class Fall(
                val name: String,
                val ueberschreibe: Map<String, Any?>,
                val feld: String,
                val grund: String,
            )
            val f101 = "𠀀".repeat(101)
            listOf(
                Fall("K8 E-Mail ohne @", mapOf("email" to "anna.example.org"), "email", "ungueltig"),
                Fall("K8 E-Mail mit Zeilenumbruch", mapOf("email" to "a\r\nb@example.org"), "email", "ungueltig"),
                Fall("K8 Mobilnummer mit führender 0", mapOf("mobilnummer" to "015112345678"), "mobilnummer", "ungueltig"),
                Fall("K8 Mobilnummer mit Leerzeichen", mapOf("mobilnummer" to "+49 151 12345678"), "mobilnummer", "ungueltig"),
                Fall("K9 Mobilnummer aus Österreich", mapOf("mobilnummer" to "+4367712345678"), "mobilnummer", "nicht_unterstuetzt"),
                Fall("K9 deutsches Festnetz", mapOf("mobilnummer" to "+4930123456"), "mobilnummer", "nicht_unterstuetzt"),
                Fall("K10 Vorname leer", mapOf("vorname" to ""), "vorname", "leer"),
                Fall("K10 Vorname nur Leerzeichen", mapOf("vorname" to "   "), "vorname", "leer"),
                Fall("K10 Nachname leer", mapOf("nachname" to ""), "nachname", "leer"),
                Fall("K11 nicht volljährig", mapOf("volljaehrig" to false), "volljaehrig", "fehlt"),
                Fall(
                    "K12 Nutzungsbedingungen nicht zugestimmt",
                    mapOf("zustimmungNutzungsbedingungen" to false),
                    "zustimmungNutzungsbedingungen",
                    "fehlt",
                ),
                Fall("K12 Datenschutzhinweis nicht zugestimmt", mapOf("zustimmungDatenschutz" to false), "zustimmungDatenschutz", "fehlt"),
                Fall("K28 Vorname mit 101 Zeichen", mapOf("vorname" to "a".repeat(101)), "vorname", "zu_lang"),
                Fall("K28 Nachname mit 101 Codepoints außerhalb der BMP", mapOf("nachname" to f101), "nachname", "zu_lang"),
                Fall("K28 Nachname mit Ziffern", mapOf("nachname" to "Meier2"), "nachname", "ungueltig"),
                Fall("K28 Vorname mit Sonderzeichen", mapOf("vorname" to "<b>Anna</b>"), "vorname", "ungueltig"),
            ).forEach { f ->
                test("REQ-001 ${f.name}") {
                    val env = TestUmgebung()
                    mitApi(env) {
                        val a = registriere(registrierungBody(ueberschreibe = f.ueberschreibe))
                        a.status shouldBe 422
                        a.text("fehler") shouldBe "eingabe_ungueltig"
                        a.feld(f.feld) shouldBe f.grund
                        env.versand.versuche shouldBe 0
                        env.zahl("SELECT count(*) FROM vorgang") shouldBe 0
                    }
                }
            }
        }

        test("REQ-001 K8: mehrere ungültige Felder werden gemeinsam gemeldet") {
            val env = TestUmgebung()
            mitApi(env) {
                val a = registriere(registrierungBody(vorname = "", email = "kaputt", mobilnummer = "+4930123456"))
                a.status shouldBe 422
                a.feld("vorname") shouldBe "leer"
                a.feld("email") shouldBe "ungueltig"
                a.feld("mobilnummer") shouldBe "nicht_unterstuetzt"
                env.versand.versuche shouldBe 0
            }
        }

        test("REQ-001 K3, K28: Namen mit Umlauten, Akzenten, Bindestrich, Apostroph, Leerzeichen und genau 100 Zeichen werden angenommen") {
            val env = TestUmgebung()
            mitApi(env) {
                registriere(registrierungBody(vorname = "Jean-Luc Müller", nachname = "D’Ñoño")).status shouldBe 202
                env.uhr.vor(61.seconds)
                registriere(registrierungBody(email = "b@example.org", mobilnummer = "+4915112345679", vorname = "a".repeat(100)))
                    .status shouldBe 202
                env.uhr.vor(61.seconds)
                registriere(registrierungBody(email = "c@example.org", mobilnummer = "+4915112345670", nachname = "𠀀".repeat(100)))
                    .status shouldBe 202
                env.uhr.vor(61.seconds)
                registriere(registrierungBody(email = "d@example.org", mobilnummer = "+4915112345671", vorname = "é".repeat(50)))
                    .status shouldBe 202
            }
        }

        test("REQ-001 K30: Start mit veralteter Fassung ergibt 409 zustimmung_veraltet mit der aktuellen Fassung, nichts wird versendet") {
            val env = TestUmgebung()
            mitApi(env) {
                val a = registriere(registrierungBody(ueberschreibe = mapOf("nutzungsbedingungenVersion" to "NB-0")))
                a.status shouldBe 409
                a.text("fehler") shouldBe "zustimmung_veraltet"
                a.json!!["aktuell"].toString() shouldBe
                    """{"nutzungsbedingungen":{"version":"NB-1","url":"https://digiro.example/nutzungsbedingungen"},""" +
                    """"datenschutz":{"version":"DS-1","url":"https://digiro.example/datenschutz"}}"""
                env.versand.versuche shouldBe 0
                env.zahl("SELECT count(*) FROM vorgang") shouldBe 0
                registriere(registrierungBody(ueberschreibe = mapOf("datenschutzVersion" to "DS-0"))).status shouldBe 409
            }
        }

        test("REQ-001 K30: ändert sich die Fassung zwischen Start und Abschluss, legt der alte Abschluss kein Konto an, der neue schon") {
            val env = TestUmgebung()
            val neu =
                Rechtstexte(
                    RechtstextFassung("NB-2", "https://digiro.example/nutzungsbedingungen"),
                    TEST_RECHTSTEXTE.datenschutz,
                )
            val id =
                mitApi(env) {
                    val id = vorgangId(registriere())
                    bestaetigeBeide(id, EMAIL, MOBIL)
                    id
                }
            mitApi(env.mit(neu)) {
                val alt = schliesseAb(id, "NB-1", "DS-1")
                alt.status shouldBe 409
                alt.text("fehler") shouldBe "zustimmung_veraltet"
                (alt.json!!["aktuell"].toString().contains("NB-2")) shouldBe true
                env.zahl("SELECT count(*) FROM konto") shouldBe 0
                val a = schliesseAb(id, "NB-2", "DS-1")
                a.status shouldBe 201
                env.abfrage("SELECT nutzungsbedingungen_version, datenschutz_version FROM konto") {
                    it.next()
                    it.getString(1) to it.getString(2)
                } shouldBe ("NB-2" to "DS-1")
            }
        }

        test("REQ-001 K1: GET /v1/rechtstexte liefert Version und URL der aktuellen Fassungen") {
            mitApi(TestUmgebung()) {
                val a = senden("GET", "/v1/rechtstexte")
                a.status shouldBe 200
                a.json!!["nutzungsbedingungen"].toString() shouldBe
                    """{"version":"NB-1","url":"https://digiro.example/nutzungsbedingungen"}"""
            }
        }

        test("REQ-001 K23: bekannte E-Mail-Adresse: gleiche Antwort wie bei neuer, Anmelde-Hinweis statt Code") {
            val env = TestUmgebung()
            mitApi(env) {
                val vorhandenes = legeKontoAn()
                env.uhr.vor(61.seconds)
                val vorher = env.versand.alle<Nachricht.EmailCode>().size
                val neu = registriere(registrierungBody(email = "neu@example.org", mobilnummer = "+4915111111111"))
                env.uhr.vor(61.seconds)
                val bekannt = registriere(registrierungBody(email = vorhandenes.email, mobilnummer = "+4915122222222"))
                bekannt.status shouldBe neu.status
                bekannt.json!!.keys shouldBe neu.json!!.keys
                env.versand.alle<Nachricht.AnmeldeHinweis>().map { it.an } shouldBe listOf(vorhandenes.email)
                // kein weiterer E-Mail-Code an die bekannte Adresse; die neue Adresse bekam ihren
                env.versand.alle<Nachricht.EmailCode>().filter { it.an == vorhandenes.email } shouldHaveSize 1
                env.versand.alle<Nachricht.EmailCode>().size shouldBe vorher + 1
                // die Person bekommt trotzdem einen SMS-Code
                env.versand.smsCodeAn("+4915122222222")!! shouldMatch Regex("[0-9]{6}")
            }
        }

        test("REQ-001 K23: bei bekannter E-Mail-Adresse verhalten sich Code-Eingabe und Abschluss wie bei neuer, es entsteht kein Konto") {
            val env = TestUmgebung()
            mitApi(env) {
                val vorhandenes = legeKontoAn()
                env.uhr.vor(61.seconds)
                val id = vorgangId(registriere(registrierungBody(email = vorhandenes.email, mobilnummer = "+4915122222222")))
                val falsch = bestaetige(id, "email", "123456")
                falsch.status shouldBe 400
                falsch.text("fehler") shouldBe "code_falsch"
                falsch.text("verbleibendeVersuche") shouldBe "4"
                bestaetige(id, "sms", env.versand.smsCodeAn("+4915122222222")!!).status shouldBe 200
                schliesseAb(id).text("fehler") shouldBe "nicht_bestaetigt"
                env.zahl("SELECT count(*) FROM konto") shouldBe 1
            }
        }

        test("REQ-001 K24: Mobilnummer eines anderen Kontos: erst nach richtigem SMS-Code 409 mobilnummer_vergeben, kein Konto") {
            val env = TestUmgebung()
            mitApi(env) {
                val vorhanden = legeKontoAn(email = "erste@example.org", mobilnummer = MOBIL)
                env.uhr.vor(61.seconds)
                val r = registriere(registrierungBody(email = "zweite@example.org", mobilnummer = vorhanden.mobilnummer))
                r.status shouldBe 202
                val id = vorgangId(r)
                // vor dem richtigen Code verrät nichts, dass die Nummer vergeben ist
                val falsch = bestaetige(id, "sms", anderer(env.versand.smsCodeAn(MOBIL)!!))
                falsch.status shouldBe 400
                falsch.text("fehler") shouldBe "code_falsch"
                bestaetige(id, "email", env.versand.emailCodeAn("zweite@example.org")!!).status shouldBe 200
                val a = bestaetige(id, "sms", env.versand.smsCodeAn(MOBIL)!!)
                a.status shouldBe 409
                a.text("fehler") shouldBe "mobilnummer_vergeben"
                env.zahl("SELECT count(*) FROM konto") shouldBe 1
                schliesseAb(id).status shouldBe 404
                env.abfrage("SELECT email FROM konto") {
                    it.next()
                    it.getString(1)
                } shouldBe "erste@example.org"
            }
        }

        test("REQ-001 K27: unbekannte Vorgang-ID ergibt 404 vorgang_unbekannt") {
            mitApi(TestUmgebung()) {
                val unbekannt = "00000000-0000-4000-8000-000000000000"
                bestaetige(unbekannt, "email", "123456").text("fehler") shouldBe "vorgang_unbekannt"
                neuerCode(unbekannt, "email").status shouldBe 404
                schliesseAb(unbekannt).status shouldBe 404
                bestaetige("kein-uuid", "email", "123456").status shouldBe 404
            }
        }

        test("REQ-001 K7: nach dem Abschluss ist der Vorgang verbraucht (kein zweites Konto, kein zweiter Abschluss)") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                bestaetigeBeide(id, EMAIL, MOBIL)
                schliesseAb(id).status shouldBe 201
                schliesseAb(id).status shouldBe 404
                env.zahl("SELECT count(*) FROM konto") shouldBe 1
                env.versand.alle<Nachricht.GeraetGesperrt>().shouldBeEmpty()
            }
        }
    })
