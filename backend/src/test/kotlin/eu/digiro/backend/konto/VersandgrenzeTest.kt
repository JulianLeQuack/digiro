package eu.digiro.backend.konto

import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.matchers.types.shouldBeInstanceOf
import io.kotest.property.Arb
import io.kotest.property.arbitrary.choice
import io.kotest.property.arbitrary.list
import io.kotest.property.arbitrary.long
import io.kotest.property.checkAll
import java.time.Instant

private val T0: Instant = Instant.parse("2026-12-11T10:00:00Z")

private fun s(sekunden: Long): Instant = T0.plusSeconds(sekunden)

private const val FRIST_MS = 60_000L
private const val FENSTER_MS = 3_600_000L

class VersandgrenzeTest :
    FunSpec({
        test("REQ-001 K17: ohne bisherige Nachricht ist der Versand erlaubt") {
            pruefeVersand(emptyList(), T0) shouldBe Versandpruefung.Erlaubt
        }

        test("REQ-001 K17: nach 59 Sekunden warten (Frist), nach 60 Sekunden erlaubt") {
            pruefeVersand(listOf(T0), s(59)) shouldBe Versandpruefung.Warten(Grund.FRIST, s(60))
            pruefeVersand(listOf(T0), s(60)) shouldBe Versandpruefung.Erlaubt
        }

        test("REQ-001 K18: die sechste Nachricht in 60 Minuten wird abgelehnt, wartenBis ist der Ablauf der ältesten") {
            val bisher = (0L..4L).map { s(it * 60) }
            pruefeVersand(bisher, s(300)) shouldBe Versandpruefung.Warten(Grund.LIMIT, s(3600))
            pruefeVersand(bisher, s(3599)) shouldBe Versandpruefung.Warten(Grund.LIMIT, s(3600))
            pruefeVersand(bisher, s(3600)) shouldBe Versandpruefung.Erlaubt
        }

        test("REQ-001 K18: vier Nachrichten in 60 Minuten blockieren nicht") {
            pruefeVersand((0L..3L).map { s(it * 60) }, s(240)) shouldBe Versandpruefung.Erlaubt
        }

        test("REQ-001 K17: Eigenschaft 6: für jede Folge von Anfragen gelten 60 Sekunden Abstand und höchstens 5 je 60 Minuten") {
            val luecke = Arb.choice(Arb.long(0L..120_000L), Arb.long(0L..2_000_000L))
            checkAll(300, Arb.list(luecke, 1..40)) { luecken ->
                val erlaubt = mutableListOf<Instant>()
                var jetzt = T0
                luecken.forEach { l ->
                    jetzt = jetzt.plusMillis(l)
                    val ergebnis = pruefeVersand(erlaubt.toList(), jetzt)
                    val frist = erlaubt.isNotEmpty() && jetzt.toEpochMilli() - erlaubt.last().toEpochMilli() < FRIST_MS
                    val limit = erlaubt.count { it.toEpochMilli() > jetzt.toEpochMilli() - FENSTER_MS } >= 5
                    when (ergebnis) {
                        Versandpruefung.Erlaubt -> {
                            // erlaubt nur, wenn keine der beiden Regeln verletzt wäre
                            (frist || limit) shouldBe false
                            erlaubt += jetzt
                        }

                        is Versandpruefung.Warten -> {
                            // abgelehnt nur, wenn eine der beiden Regeln verletzt wäre, mit passendem Grund
                            (frist || limit) shouldBe true
                            if (frist && !limit) ergebnis.grund shouldBe Grund.FRIST
                            if (limit && !frist) ergebnis.grund shouldBe Grund.LIMIT
                            // wartenBis liegt nie in der Vergangenheit und ist der früheste erlaubte Zeitpunkt
                            (ergebnis.bis.isAfter(jetzt)) shouldBe true
                            pruefeVersand(erlaubt.toList(), ergebnis.bis) shouldBe Versandpruefung.Erlaubt
                            pruefeVersand(erlaubt.toList(), ergebnis.bis.minusMillis(1)).shouldBeInstanceOf<Versandpruefung.Warten>()
                        }
                    }
                }
                // Abstand und Fenster der erlaubten Anfragen
                erlaubt.zipWithNext().forEach { (a, b) -> (b.toEpochMilli() - a.toEpochMilli() >= FRIST_MS) shouldBe true }
                erlaubt.forEach { t ->
                    erlaubt.count { it.toEpochMilli() > t.toEpochMilli() - FENSTER_MS && !it.isAfter(t) } shouldBe
                        minOf(5, erlaubt.count { it.toEpochMilli() > t.toEpochMilli() - FENSTER_MS && !it.isAfter(t) })
                }
            }
        }
    })
