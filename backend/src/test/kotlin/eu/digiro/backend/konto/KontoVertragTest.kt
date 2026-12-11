package eu.digiro.backend.konto

import eu.digiro.backend.testhilfe.Antwort
import eu.digiro.backend.testhilfe.Szenario
import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.Vertraege
import eu.digiro.backend.testhilfe.VertragsBeispiel
import eu.digiro.backend.testhilfe.anderer
import eu.digiro.backend.testhilfe.mitApi
import eu.digiro.backend.versand.Nachricht
import io.kotest.assertions.withClue
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import java.sql.Timestamp
import java.util.UUID
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds

// Backend-Vertragstest (ADR 0006): jede Route liefert für jedes Beispiel aus vertraege/konto.json Status und Struktur.
// Das Beispiel "rechtstexte_nicht_verfuegbar" prüft nur die App: das Design nennt keinen Auslöser für 503.
private val NUR_APP = setOf("rechtstexte_nicht_verfuegbar")

private suspend fun Szenario.antwortFuer(name: String): Antwort {
    val email = "anna@example.org"
    val mobil = "+4915112345678"
    val zufallsId = UUID.randomUUID().toString()
    return when (name) {
        "rechtstexte_ok" -> {
            senden("GET", "/v1/rechtstexte")
        }

        "registrierung_ok" -> {
            registriere()
        }

        "registrierung_eingabe_ungueltig" -> {
            registriere(registrierungBody(vorname = "", mobilnummer = "+4930123456"))
        }

        "registrierung_zustimmung_veraltet" -> {
            registriere(registrierungBody(ueberschreibe = mapOf("nutzungsbedingungenVersion" to "NB-0")))
        }

        "registrierung_warten_frist" -> {
            registriere()
            registriere(registrierungBody(email = "zweite@example.org"))
        }

        "registrierung_warten_limit" -> {
            repeat(5) { i ->
                env.uhr.vor(61.seconds)
                registriere(registrierungBody(mobilnummer = "+491511000000$i"))
            }
            env.uhr.vor(61.seconds)
            registriere(registrierungBody(mobilnummer = "+491512000000"))
        }

        "registrierung_versand_fehlgeschlagen" -> {
            env.versand.scheitertFuer = { it is Nachricht.EmailCode }
            registriere()
        }

        "anmeldung_ok" -> {
            legeKontoAn()
            env.uhr.vor(61.seconds)
            melde(email)
        }

        "anmeldung_eingabe_ungueltig" -> {
            melde("kein-email")
        }

        "anmeldung_warten" -> {
            legeKontoAn()
            env.uhr.vor(61.seconds)
            melde(email)
            melde(email)
        }

        "anmeldung_versand_fehlgeschlagen" -> {
            legeKontoAn()
            env.uhr.vor(61.seconds)
            env.versand.scheitertFuer = { it is Nachricht.SmsCode }
            melde(email)
        }

        "code_neu_ok" -> {
            val id = vorgangId(registriere())
            env.uhr.vor(61.seconds)
            neuerCode(id, "email")
        }

        "code_neu_vorgang_unbekannt" -> {
            neuerCode(zufallsId, "email")
        }

        "code_neu_warten" -> {
            val id = vorgangId(registriere())
            neuerCode(id, "email")
        }

        "code_neu_versand_fehlgeschlagen" -> {
            val id = vorgangId(registriere())
            env.uhr.vor(61.seconds)
            env.versand.scheitertFuer = { it is Nachricht.EmailCode }
            neuerCode(id, "email")
        }

        "bestaetigung_ok" -> {
            val id = vorgangId(registriere())
            bestaetige(id, "email", env.versand.emailCodeAn(email)!!)
        }

        "bestaetigung_code_falsch" -> {
            val id = vorgangId(registriere())
            bestaetige(id, "email", anderer(env.versand.emailCodeAn(email)!!))
        }

        "bestaetigung_zu_viele_versuche" -> {
            val id = vorgangId(registriere())
            val richtig = env.versand.emailCodeAn(email)!!
            repeat(5) { bestaetige(id, "email", anderer(richtig)) }
            bestaetige(id, "email", richtig)
        }

        "bestaetigung_abgelaufen" -> {
            val id = vorgangId(registriere())
            env.uhr.vor(10.minutes + 1.seconds)
            bestaetige(id, "email", env.versand.emailCodeAn(email)!!)
        }

        "bestaetigung_mobilnummer_vergeben" -> {
            legeKontoAn(email = "erste@example.org", mobilnummer = mobil)
            env.uhr.vor(61.seconds)
            val id = vorgangId(registriere(registrierungBody(email = "zweite@example.org", mobilnummer = mobil)))
            bestaetige(id, "sms", env.versand.smsCodeAn(mobil)!!)
        }

        "bestaetigung_vorgang_unbekannt" -> {
            bestaetige(zufallsId, "email", "123456")
        }

        "abschluss_registrierung_ok" -> {
            val id = vorgangId(registriere())
            bestaetigeBeide(id, email, mobil)
            schliesseAb(id)
        }

        "abschluss_anmeldung_ok" -> {
            legeKontoAn()
            env.uhr.vor(61.seconds)
            val id = vorgangId(melde(email))
            bestaetigeBeide(id, email, mobil)
            schliesseAb(id, null)
        }

        "abschluss_nicht_bestaetigt" -> {
            schliesseAb(vorgangId(registriere()))
        }

        "abschluss_konto_existiert" -> {
            val id = vorgangId(registriere())
            bestaetigeBeide(id, email, mobil)
            env.ausfuehren(
                "INSERT INTO konto (id, vorname, nachname, email, mobilnummer, geraet_token_hash, angelegt_am, zustimmung_am, " +
                    "nutzungsbedingungen_version, datenschutz_version) VALUES (?,?,?,?,?,?,?,?,?,?)",
                UUID.randomUUID(),
                "Eva",
                "Muster",
                email,
                "+4915199999999",
                null,
                Timestamp.from(env.uhr.instant()),
                Timestamp.from(env.uhr.instant()),
                "NB-1",
                "DS-1",
            )
            schliesseAb(id)
        }

        "abschluss_zustimmung_veraltet" -> {
            val id = vorgangId(registriere())
            bestaetigeBeide(id, email, mobil)
            schliesseAb(id, nutzungsbedingungen = "NB-0")
        }

        "abschluss_vorgang_unbekannt" -> {
            schliesseAb(zufallsId)
        }

        "konto_ok" -> {
            konto(legeKontoAn().token)
        }

        "konto_nicht_gebunden" -> {
            val k = legeKontoAn()
            abmelden(k.token)
            konto(k.token)
        }

        "geraet_abmelden_ok" -> {
            abmelden(legeKontoAn().token)
        }

        "geraet_abmelden_nicht_gebunden" -> {
            val k = legeKontoAn()
            abmelden(k.token)
            abmelden(k.token)
        }

        "geraet_sperre_ok" -> {
            sperre(legeKontoAn().token)
        }

        "geraet_sperre_nicht_gebunden" -> {
            val k = legeKontoAn()
            sperre(k.token)
            sperre(k.token)
        }

        "sperrlink_ok" -> {
            legeKontoAn()
            env.uhr.vor(61.seconds) // Frist je E-Mail-Adresse, Codes und Sperr-Links zählen gemeinsam
            sperrLinkAnfordern(email)
        }

        "sperrlink_eingabe_ungueltig" -> {
            sperrLinkAnfordern("kein-email")
        }

        "sperrlink_warten" -> {
            repeat(5) {
                env.uhr.vor(61.seconds)
                sperrLinkAnfordern(email)
            }
            env.uhr.vor(61.seconds)
            sperrLinkAnfordern(email)
        }

        else -> {
            error("Kein Aufbau für das Vertragsbeispiel '$name' im Backend-Vertragstest")
        }
    }
}

private fun VertragsBeispiel.pruefe(a: Antwort) {
    withClue("Status von $name: $a") { a.status shouldBe status }
    if (antwortBody != null) {
        withClue("Struktur von $name: ${a.text}") {
            Vertraege.vergleiche(antwortBody, a.json).shouldBe(emptyList())
        }
    } else {
        withClue("$name soll keinen Inhalt haben") { a.text shouldBe "" }
    }
}

class KontoVertragTest :
    FunSpec({
        Vertraege.beispiele().filter { it.name !in NUR_APP }.forEach { b ->
            test("${b.req}: Vertrag ${b.name}: Status ${b.status} und Struktur wie in vertraege/konto.json") {
                val antwort = mitApi(TestUmgebung()) { antwortFuer(b.name) }
                b.pruefe(antwort)
            }
        }

        test("REQ-001 K1: das Beispiel für Rechtstexte stimmt Wert für Wert mit der Konfiguration überein") {
            mitApi(TestUmgebung()) {
                val a = senden("GET", "/v1/rechtstexte")
                a.status shouldBe 200
                a.json!!["nutzungsbedingungen"].toString() shouldBe
                    """{"version":"NB-1","url":"https://digiro.example/nutzungsbedingungen"}"""
                a.json!!["datenschutz"].toString() shouldBe """{"version":"DS-1","url":"https://digiro.example/datenschutz"}"""
            }
        }
    })
