package eu.digiro.backend.konto

import eu.digiro.backend.testhilfe.TestUmgebung
import eu.digiro.backend.testhilfe.mitApi
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import java.sql.Timestamp
import kotlin.time.Duration.Companion.hours
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds

private fun TestUmgebung.vor(sekunden: Long): Timestamp = Timestamp.from(uhr.instant().minusSeconds(sekunden))

private fun TestUmgebung.vorgangEinfuegen(
    alterSekunden: Long,
    email: String,
): String {
    val id = java.util.UUID.randomUUID()
    ausfuehren(
        "INSERT INTO vorgang (id, art, vorname, nachname, email, mobilnummer, email_bestaetigt, sms_bestaetigt, erstellt_am) " +
            "VALUES (?, 'registrierung', 'Anna', 'Beispiel', ?, '+4915112345678', false, false, ?)",
        id,
        email,
        vor(alterSekunden),
    )
    ausfuehren(
        "INSERT INTO code (empfaenger_hash, vorgang_id, kanal, code_hash, erstellt_am, fehlversuche) VALUES (?,?,?,?,?,0)",
        email.toByteArray(),
        id,
        "email",
        ByteArray(32),
        vor(alterSekunden),
    )
    return id.toString()
}

class AufraeumenTest :
    FunSpec({
        test(
            "REQ-001 K27: Vorgänge älter als 24 Stunden werden samt Codes und Angaben gelöscht, jüngere und genau 24 Stunden alte bleiben",
        ) {
            val env = TestUmgebung()
            mitApi(env) {
                env.vorgangEinfuegen(24 * 3600 + 1, "alt@example.org")
                env.vorgangEinfuegen(24 * 3600, "grenze@example.org")
                env.vorgangEinfuegen(3600, "frisch@example.org")
                Aufraeumen.einmal(env.datenquelle, env.uhr)
                env.abfrage("SELECT email FROM vorgang ORDER BY email") {
                    generateSequence { if (it.next()) it.getString(1) else null }.toList()
                } shouldBe listOf("frisch@example.org", "grenze@example.org")
                env.zahl("SELECT count(*) FROM code") shouldBe 2
                env.zahl("SELECT count(*) FROM vorgang WHERE email = 'alt@example.org'") shouldBe 0
            }
        }

        test("REQ-001 K27: ein Vorgang nach 24 Stunden ist unbekannt und nach dem Aufräumen physisch weg") {
            val env = TestUmgebung()
            mitApi(env) {
                val id = vorgangId(registriere())
                env.uhr.vor(24.hours + 1.seconds)
                bestaetige(id, "email", "123456").status shouldBe 404
                Aufraeumen.einmal(env.datenquelle, env.uhr)
                env.zahl("SELECT count(*) FROM vorgang") shouldBe 0
                env.zahl("SELECT count(*) FROM code") shouldBe 0
            }
        }

        test("REQ-001 K18: Versand-Einträge älter als 60 Minuten werden gelöscht, jüngere bleiben") {
            val env = TestUmgebung()
            mitApi(env) {
                fun versand(
                    alter: Long,
                    kennung: Byte,
                ) = env.ausfuehren(
                    "INSERT INTO versand (empfaenger_hash, gesendet_am) VALUES (?, ?)",
                    ByteArray(32) { kennung },
                    env.vor(alter),
                )
                versand(3600 + 1, 1)
                versand(3600, 2)
                versand(60, 3)
                Aufraeumen.einmal(env.datenquelle, env.uhr)
                env.zahl("SELECT count(*) FROM versand") shouldBe 2
                env.zahl("SELECT count(*) FROM versand WHERE empfaenger_hash = ?", ByteArray(32) { 1 }) shouldBe 0
            }
        }

        test("REQ-003 K5: Sperr-Links älter als 30 Minuten werden gelöscht, jüngere bleiben; das Konto bleibt") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                val kontoId = java.util.UUID.fromString(kontoId(k.email))

                fun link(
                    alter: Long,
                    kennung: Byte,
                ) = env.ausfuehren(
                    "INSERT INTO sperrlink (token_hash, konto_id, geraet_token_hash, erstellt_am) VALUES (?,?,NULL,?)",
                    ByteArray(32) { kennung },
                    kontoId,
                    env.vor(alter),
                )
                link(1800 + 1, 1)
                link(1800, 2)
                link(60, 3)
                Aufraeumen.einmal(env.datenquelle, env.uhr)
                env.zahl("SELECT count(*) FROM sperrlink") shouldBe 2
                env.zahl("SELECT count(*) FROM sperrlink WHERE token_hash = ?", ByteArray(32) { 1 }) shouldBe 0
                env.zahl("SELECT count(*) FROM konto") shouldBe 1
            }
        }

        test("REQ-001 K27: Aufräumen ist wiederholbar, ohne Abgelaufenes ändert es nichts und Konten bleiben") {
            val env = TestUmgebung()
            mitApi(env) {
                val k = legeKontoAn()
                Aufraeumen.einmal(env.datenquelle, env.uhr)
                Aufraeumen.einmal(env.datenquelle, env.uhr)
                konto(k.token).status shouldBe 200
                env.uhr.vor(48.hours)
                Aufraeumen.einmal(env.datenquelle, env.uhr)
                env.zahl("SELECT count(*) FROM konto") shouldBe 1
                env.uhr.vor(10.minutes)
            }
        }
    })
