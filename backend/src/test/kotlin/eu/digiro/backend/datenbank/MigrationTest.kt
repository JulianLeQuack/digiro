package eu.digiro.backend.datenbank

import eu.digiro.backend.testhilfe.TestDatenbank
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import org.flywaydb.core.Flyway
import java.sql.Connection
import java.sql.SQLException
import java.sql.Timestamp
import java.time.Instant
import java.util.UUID
import javax.sql.DataSource

private fun migriere(): DataSource {
    val ds = TestDatenbank.neu()
    Flyway
        .configure()
        .dataSource(ds)
        .locations("classpath:db/migration")
        .load()
        .migrate()
    return ds
}

private fun Connection.fuehreAus(
    sql: String,
    vararg p: Any?,
) = prepareStatement(sql).use { s ->
    p.forEachIndexed { i, v -> s.setObject(i + 1, v) }
    s.executeUpdate()
}

private fun kontoEinfuegen(
    c: Connection,
    id: UUID = UUID.randomUUID(),
    email: String,
    mobil: String,
    tokenHash: ByteArray?,
) = c.fuehreAus(
    "INSERT INTO konto (id, vorname, nachname, email, mobilnummer, geraet_token_hash, angelegt_am, zustimmung_am, " +
        "nutzungsbedingungen_version, datenschutz_version) VALUES (?,?,?,?,?,?,?,?,?,?)",
    id,
    "Anna",
    "Beispiel",
    email,
    mobil,
    tokenHash,
    Timestamp.from(Instant.now()),
    Timestamp.from(Instant.now()),
    "NB-1",
    "DS-1",
)

private fun sqlState(block: () -> Unit): String? = shouldThrow<SQLException> { block() }.sqlState

class MigrationTest :
    FunSpec({
        test("REQ-001: Flyway legt auf leerer Datenbank die Tabellen konto, vorgang, code, versand und sperrlink an") {
            val ds = migriere()
            ds.connection.use { c ->
                val tabellen = mutableSetOf<String>()
                c.createStatement().executeQuery("SELECT table_name FROM information_schema.tables WHERE table_schema = 'public'").use {
                    while (it.next()) tabellen += it.getString(1)
                }
                (tabellen.containsAll(listOf("konto", "vorgang", "code", "versand", "sperrlink"))) shouldBe true
            }
        }

        test("REQ-001 K4: konto.email ist eindeutig (Unique-Constraint)") {
            migriere().connection.use { c ->
                kontoEinfuegen(c, email = "a@example.org", mobil = "+4915111111111", tokenHash = null)
                sqlState { kontoEinfuegen(c, email = "a@example.org", mobil = "+4915122222222", tokenHash = null) } shouldBe "23505"
            }
        }

        test("REQ-001 K4: konto.mobilnummer ist eindeutig (Unique-Constraint)") {
            migriere().connection.use { c ->
                kontoEinfuegen(c, email = "a@example.org", mobil = "+4915111111111", tokenHash = null)
                sqlState { kontoEinfuegen(c, email = "b@example.org", mobil = "+4915111111111", tokenHash = null) } shouldBe "23505"
            }
        }

        test("REQ-019 K3: konto.geraet_token_hash ist eindeutig, mehrere Konten ohne Gerät sind erlaubt") {
            migriere().connection.use { c ->
                val hash = ByteArray(32) { 7 }
                kontoEinfuegen(c, email = "a@example.org", mobil = "+4915111111111", tokenHash = hash)
                sqlState { kontoEinfuegen(c, email = "b@example.org", mobil = "+4915122222222", tokenHash = hash) } shouldBe "23505"
                kontoEinfuegen(c, email = "c@example.org", mobil = "+4915133333333", tokenHash = null)
                kontoEinfuegen(c, email = "d@example.org", mobil = "+4915144444444", tokenHash = null)
            }
        }

        test("REQ-001 K14: code.fehlversuche erlaubt 0 bis 5, nicht 6 und nicht negativ (Check-Constraint)") {
            migriere().connection.use { c ->
                val vorgang = UUID.randomUUID()
                c.fuehreAus(
                    "INSERT INTO vorgang (id, art, email_bestaetigt, sms_bestaetigt, erstellt_am) VALUES (?, 'anmeldung', false, false, ?)",
                    vorgang,
                    Timestamp.from(Instant.now()),
                )

                fun code(
                    empfaenger: Byte,
                    versuche: Int,
                ) = c.fuehreAus(
                    "INSERT INTO code (empfaenger_hash, vorgang_id, kanal, code_hash, erstellt_am, fehlversuche) VALUES (?,?,?,?,?,?)",
                    ByteArray(32) { empfaenger },
                    vorgang,
                    "email",
                    ByteArray(32),
                    Timestamp.from(Instant.now()),
                    versuche,
                )
                code(1, 0)
                code(2, 5)
                sqlState { code(3, 6) } shouldBe "23514"
                sqlState { code(4, -1) } shouldBe "23514"
            }
        }

        test("REQ-003 K17: sperrlink hat geraet_token_hash (null erlaubt) und wird mit dem Konto gelöscht") {
            migriere().connection.use { c ->
                val konto = UUID.randomUUID()
                kontoEinfuegen(c, id = konto, email = "a@example.org", mobil = "+4915111111111", tokenHash = null)
                c.fuehreAus(
                    "INSERT INTO sperrlink (token_hash, konto_id, geraet_token_hash, erstellt_am) VALUES (?,?,?,?)",
                    ByteArray(32) { 1 },
                    konto,
                    null,
                    Timestamp.from(Instant.now()),
                )
                c.fuehreAus(
                    "INSERT INTO sperrlink (token_hash, konto_id, geraet_token_hash, erstellt_am) VALUES (?,?,?,?)",
                    ByteArray(32) { 2 },
                    konto,
                    ByteArray(32) { 9 },
                    Timestamp.from(Instant.now()),
                )
                c.fuehreAus("DELETE FROM konto WHERE id = ?", konto)
                c.createStatement().executeQuery("SELECT count(*) FROM sperrlink").use {
                    it.next()
                    it.getInt(1) shouldBe 0
                }
            }
        }
    })
