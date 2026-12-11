package eu.digiro.backend.konto

import eu.digiro.backend.Abhaengigkeiten
import eu.digiro.backend.datenbank.transaktion
import eu.digiro.backend.versand.Nachricht
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.slf4j.LoggerFactory
import java.time.Duration
import java.time.Instant
import java.util.UUID

private val GUELTIG: Duration = Duration.ofMinutes(30)

/** Ein Aufruf der Sperrseite: HTML und ob das Ergebnis eine Sperre war. */
internal enum class Seite { KNOPF, GESPERRT, KEIN_GERAET, BEREITS_VERWENDET, ABGELAUFEN, UNGUELTIG }

private class SperrlinkZeile(
    val konto: UUID,
    val geraet: ByteArray?,
    val erstellt: Instant,
    val benutzt: Boolean,
)

/** Sperr-Links (REQ-003 K3, K5, K9, K10, K17): GET zeigt nur den Knopf, erst POST sperrt. */
class Sperrseite(
    private val abh: Abhaengigkeiten,
    private val scope: CoroutineScope,
) {
    private val log = LoggerFactory.getLogger(Sperrseite::class.java)

    /** GET: sperrt nie. Liefert den Seitentyp; `token` nur, wenn das Format stimmt. */
    internal suspend fun zeige(token: String?): Seite {
        val hash = Krypto.tokenHash(token) ?: return Seite.UNGUELTIG
        val zeit = abh.clock.instant()
        val link =
            abh.datenquelle.transaktion { c -> c.ladeLink(hash, sperren = false) }
                ?: return Seite.UNGUELTIG
        return when {
            link.benutzt -> Seite.BEREITS_VERWENDET
            abgelaufen(link, zeit) -> Seite.ABGELAUFEN
            else -> Seite.KNOPF
        }
    }

    /** POST: sperrt, wenn der Link gültig ist und das damals gebundene Gerät noch gebunden ist. */
    internal suspend fun sperre(token: String?): Seite {
        val hash = Krypto.tokenHash(token) ?: return Seite.UNGUELTIG
        val zeit = abh.clock.instant()

        class Ergebnis(
            val seite: Seite,
            val email: String? = null,
            val konto: UUID? = null,
        )
        val ergebnis =
            abh.datenquelle.transaktion { c ->
                val link = c.ladeLink(hash, sperren = true) ?: return@transaktion Ergebnis(Seite.UNGUELTIG)
                when {
                    link.benutzt -> {
                        Ergebnis(Seite.BEREITS_VERWENDET)
                    }

                    abgelaufen(link, zeit) -> {
                        Ergebnis(Seite.ABGELAUFEN)
                    }

                    else -> {
                        c.aktualisiere("UPDATE sperrlink SET benutzt_am = ? WHERE token_hash = ?", zeit, hash)
                        val gebunden =
                            c.abfrage("SELECT geraet_token_hash, email FROM konto WHERE id = ? FOR UPDATE", link.konto) {
                                if (it.next()) it.getBytes(1) to it.getString(2) else null
                            }
                        if (gebunden?.first != null && link.geraet != null && Krypto.gleich(gebunden.first!!, link.geraet)) {
                            c.aktualisiere("UPDATE konto SET geraet_token_hash = NULL WHERE id = ?", link.konto)
                            Ergebnis(Seite.GESPERRT, gebunden.second, link.konto)
                        } else {
                            Ergebnis(Seite.KEIN_GERAET)
                        }
                    }
                }
            }
        if (ergebnis.email != null && ergebnis.konto != null) {
            benachrichtige(Nachricht.GeraetGesperrt(ergebnis.email), ergebnis.konto)
        }
        return ergebnis.seite
    }

    private fun abgelaufen(
        link: SperrlinkZeile,
        jetzt: Instant,
    ): Boolean = Duration.between(link.erstellt, jetzt) > GUELTIG

    private fun java.sql.Connection.ladeLink(
        hash: ByteArray,
        sperren: Boolean,
    ): SperrlinkZeile? =
        abfrage(
            "SELECT konto_id, geraet_token_hash, erstellt_am, benutzt_am FROM sperrlink WHERE token_hash = ?" +
                if (sperren) " FOR UPDATE" else "",
            hash,
        ) {
            if (it.next()) {
                SperrlinkZeile(
                    it.uuid("konto_id"),
                    it.getBytes(2),
                    it.instant("erstellt_am"),
                    it.instantOderNull("benutzt_am") != null,
                )
            } else {
                null
            }
        }

    private fun benachrichtige(
        nachricht: Nachricht,
        konto: UUID,
    ) {
        scope.launch {
            try {
                abh.versand.sende(nachricht)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                log.error(
                    "Versand im Hintergrund fehlgeschlagen: Konto={} Nachricht={} Ursache={}",
                    konto,
                    nachricht::class.simpleName,
                    e::class.simpleName,
                )
            }
        }
    }

    companion object {
        private fun seite(
            titel: String,
            absatz: String,
            formular: String = "",
        ): String =
            "<!DOCTYPE html>\n<html lang=\"de\">\n<head>\n<meta charset=\"utf-8\">\n" +
                "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n" +
                "<title>$titel</title>\n</head>\n<body>\n<main>\n<h1>$titel</h1>\n<p>$absatz</p>\n$formular</main>\n</body>\n</html>\n"

        private const val APP_HINWEIS = "Öffne die App und wähle „Gerät verloren?“, um einen neuen SperrlinkZeile anzufordern."

        /** HTML der Seite; [token] wird nur für den Knopf übernommen und ist dann schon formatgeprüft. */
        internal fun html(
            art: Seite,
            token: String?,
        ): String =
            when (art) {
                Seite.KNOPF -> {
                    seite(
                        "Gerät sperren",
                        "Mit dem Knopf sperrst du das Gerät, das mit deinem Digiro-Konto verbunden ist. " +
                            "Danach muss es sich neu anmelden.",
                        "<form method=\"post\" action=\"/sperren\">\n<input type=\"hidden\" name=\"t\" value=\"$token\">\n" +
                            "<button type=\"submit\">Gerät jetzt sperren</button>\n</form>\n",
                    )
                }

                Seite.GESPERRT -> {
                    seite(
                        "Gerät gesperrt",
                        "Das Gerät kann nicht mehr auf dein Konto zugreifen. Du bekommst eine E-Mail. " +
                            "Melde dich in der App auf einem Gerät neu an, wenn du weitermachen möchtest.",
                    )
                }

                Seite.KEIN_GERAET -> {
                    seite(
                        "Nichts gesperrt",
                        "Für diesen SperrlinkZeile ist kein zu sperrendes Gerät mehr gebunden. Der SperrlinkZeile ist jetzt verbraucht.",
                    )
                }

                Seite.BEREITS_VERWENDET -> {
                    seite("SperrlinkZeile bereits verwendet", "Dieser SperrlinkZeile wurde bereits verwendet. $APP_HINWEIS")
                }

                Seite.ABGELAUFEN -> {
                    seite("SperrlinkZeile abgelaufen", "Dieser SperrlinkZeile ist abgelaufen. $APP_HINWEIS")
                }

                Seite.UNGUELTIG -> {
                    seite("Ungültiger SperrlinkZeile", "Dieser SperrlinkZeile ist ungültig. $APP_HINWEIS")
                }
            }
    }
}
