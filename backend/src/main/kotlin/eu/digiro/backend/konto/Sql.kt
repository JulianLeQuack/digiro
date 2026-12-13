package eu.digiro.backend.konto

import java.sql.Connection
import java.sql.PreparedStatement
import java.sql.ResultSet
import java.sql.Timestamp
import java.time.Instant
import java.util.UUID

internal fun PreparedStatement.binde(vararg parameter: Any?): PreparedStatement {
    parameter.forEachIndexed { i, wert ->
        when (wert) {
            is Instant -> setTimestamp(i + 1, Timestamp.from(wert))
            else -> setObject(i + 1, wert)
        }
    }
    return this
}

internal fun <T> Connection.abfrage(
    sql: String,
    vararg parameter: Any?,
    lesen: (ResultSet) -> T,
): T = prepareStatement(sql).use { s -> s.binde(*parameter).executeQuery().use(lesen) }

internal fun Connection.aktualisiere(
    sql: String,
    vararg parameter: Any?,
): Int = prepareStatement(sql).use { s -> s.binde(*parameter).executeUpdate() }

internal fun ResultSet.instant(spalte: String): Instant = getTimestamp(spalte).toInstant()

internal fun ResultSet.instantOderNull(spalte: String): Instant? = getTimestamp(spalte)?.toInstant()

internal fun ResultSet.uuid(spalte: String): UUID = getObject(spalte, UUID::class.java)

internal fun ResultSet.uuidOderNull(spalte: String): UUID? = getObject(spalte, UUID::class.java)

/** Wandelt Text in eine UUID; null, wenn er keine ist. */
internal fun parseUuid(text: String): UUID? =
    try {
        UUID.fromString(text)
    } catch (_: IllegalArgumentException) {
        null
    }
