package eu.digiro.backend.testhilfe

import java.time.Clock
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import kotlin.time.Duration
import kotlin.time.toJavaDuration

/** Feste, von Hand vorgestellte Uhr (die echte Zeit läuft nur für Wartezeiten wie die Mindestantwortzeit). */
class TestUhr(
    start: Instant = Instant.parse("2026-12-11T10:00:00Z"),
) : Clock() {
    @Volatile
    var jetzt: Instant = start

    override fun getZone(): ZoneId = ZoneOffset.UTC

    override fun withZone(zone: ZoneId): Clock = this

    override fun instant(): Instant = jetzt

    fun vor(dauer: Duration) {
        jetzt = jetzt.plus(dauer.toJavaDuration())
    }
}
