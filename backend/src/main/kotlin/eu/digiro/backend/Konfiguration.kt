package eu.digiro.backend

import eu.digiro.backend.versand.Nachrichtenversand
import eu.digiro.backend.versand.SmsApiVersand
import eu.digiro.backend.versand.SmtpEinstellungen
import eu.digiro.backend.versand.SmtpVersand
import eu.digiro.backend.versand.Versand
import org.postgresql.ds.PGSimpleDataSource
import java.net.URI
import java.net.URISyntaxException
import java.time.Clock
import java.util.Base64
import javax.sql.DataSource
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

data class RechtstextFassung(
    val version: String,
    val url: String,
)

data class Rechtstexte(
    val nutzungsbedingungen: RechtstextFassung,
    val datenschutz: RechtstextFassung,
)

/** Alles, was `Application.module` von außen bekommt. */
class Abhaengigkeiten(
    val datenquelle: DataSource,
    val clock: Clock,
    val versand: Nachrichtenversand,
    val hmacSchluessel: ByteArray,
    /** Nur Hostname, optional mit Port, ohne Schema; Links werden immer mit `https://` gebaut. */
    val oeffentlicheUrl: String,
    val rechtstexte: Rechtstexte,
    val versandbudget: Duration,
    val mindestantwortzeit: Duration,
)

object Konfiguration {
    private const val MIN_HMAC_BYTES = 32
    private const val SMTP_STANDARDPORT = 587
    private const val MAX_PORT = 65_535
    private val VERSANDBUDGET = 3.seconds
    private val MINDESTANTWORTZEIT = 3500.milliseconds
    private val HOST = Regex("""^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?(:[0-9]{1,5})?$""")

    private val PFLICHT =
        listOf(
            "DIGIRO_DATENBANK_URL",
            "DIGIRO_DATENBANK_BENUTZER",
            "DIGIRO_DATENBANK_PASSWORT",
            "DIGIRO_OEFFENTLICHE_URL",
            "DIGIRO_HMAC_SCHLUESSEL",
            "DIGIRO_SMTP_HOST",
            "DIGIRO_SMTP_BENUTZER",
            "DIGIRO_SMTP_PASSWORT",
            "DIGIRO_MAIL_ABSENDER",
            "DIGIRO_SMS_API_URL",
            "DIGIRO_SMS_API_SCHLUESSEL",
            "DIGIRO_NUTZUNGSBEDINGUNGEN_VERSION",
            "DIGIRO_NUTZUNGSBEDINGUNGEN_URL",
            "DIGIRO_DATENSCHUTZ_VERSION",
            "DIGIRO_DATENSCHUTZ_URL",
        )

    /**
     * Liest die Umgebungsvariablen. Fehlt eine Pflichtvariable oder ist ein Wert unzulässig, bricht der Start
     * mit einer Meldung ab, die nur den Namen der Variable nennt, nie den Wert.
     */
    fun ausUmgebung(env: Map<String, String> = System.getenv()): Abhaengigkeiten {
        val fehlend = PFLICHT.filter { env[it].isNullOrBlank() }
        check(fehlend.isEmpty()) { "Pflichtvariablen fehlen: ${fehlend.joinToString(", ")}" }

        fun v(name: String): String = env.getValue(name)

        val unzulaessig = mutableListOf<String>()

        fun pruefe(
            name: String,
            ok: Boolean,
        ) {
            if (!ok) unzulaessig += name
        }
        pruefe("DIGIRO_DATENBANK_URL", v("DIGIRO_DATENBANK_URL").startsWith("jdbc:postgresql:"))
        pruefe("DIGIRO_OEFFENTLICHE_URL", HOST.matches(v("DIGIRO_OEFFENTLICHE_URL")))
        val hmac = runCatching { Base64.getDecoder().decode(v("DIGIRO_HMAC_SCHLUESSEL")) }.getOrNull()
        pruefe("DIGIRO_HMAC_SCHLUESSEL", hmac != null && hmac.size >= MIN_HMAC_BYTES)
        val portText = env["DIGIRO_SMTP_PORT"]
        val smtpPort = if (portText.isNullOrBlank()) SMTP_STANDARDPORT else portText.toIntOrNull()
        pruefe("DIGIRO_SMTP_PORT", smtpPort != null && smtpPort in 1..MAX_PORT)
        val smsUrl = parseUri(v("DIGIRO_SMS_API_URL"))
        pruefe("DIGIRO_SMS_API_URL", smsUrl != null && smsUrl.scheme == "https" && !smsUrl.host.isNullOrBlank())
        listOf("DIGIRO_NUTZUNGSBEDINGUNGEN_URL", "DIGIRO_DATENSCHUTZ_URL").forEach { name ->
            val uri = parseUri(v(name))
            pruefe(name, uri != null && uri.scheme == "https" && !uri.host.isNullOrBlank())
        }
        check(unzulaessig.isEmpty()) { "Unzulässige Werte in: ${unzulaessig.joinToString(", ")}" }

        val smtp =
            SmtpVersand(
                SmtpEinstellungen(
                    host = v("DIGIRO_SMTP_HOST"),
                    port = smtpPort ?: SMTP_STANDARDPORT,
                    benutzer = v("DIGIRO_SMTP_BENUTZER"),
                    passwort = v("DIGIRO_SMTP_PASSWORT"),
                    absender = v("DIGIRO_MAIL_ABSENDER"),
                ),
            )
        val sms = SmsApiVersand(checkNotNull(smsUrl), v("DIGIRO_SMS_API_SCHLUESSEL"))
        val datenquelle =
            PGSimpleDataSource().apply {
                setUrl(v("DIGIRO_DATENBANK_URL"))
                user = v("DIGIRO_DATENBANK_BENUTZER")
                password = v("DIGIRO_DATENBANK_PASSWORT")
            }
        return Abhaengigkeiten(
            datenquelle = datenquelle,
            clock = Clock.systemUTC(),
            versand = Versand(smtp, sms),
            hmacSchluessel = checkNotNull(hmac),
            oeffentlicheUrl = v("DIGIRO_OEFFENTLICHE_URL"),
            rechtstexte =
                Rechtstexte(
                    RechtstextFassung(v("DIGIRO_NUTZUNGSBEDINGUNGEN_VERSION"), v("DIGIRO_NUTZUNGSBEDINGUNGEN_URL")),
                    RechtstextFassung(v("DIGIRO_DATENSCHUTZ_VERSION"), v("DIGIRO_DATENSCHUTZ_URL")),
                ),
            versandbudget = VERSANDBUDGET,
            mindestantwortzeit = MINDESTANTWORTZEIT,
        )
    }

    private fun parseUri(text: String): URI? =
        try {
            URI(text)
        } catch (_: URISyntaxException) {
            null
        }
}
