package eu.digiro.backend.versand

import jakarta.mail.Message
import jakarta.mail.Session
import jakarta.mail.Transport
import jakarta.mail.internet.InternetAddress
import jakarta.mail.internet.MimeMessage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.Properties
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

data class SmtpEinstellungen(
    val host: String,
    val port: Int = 587,
    val benutzer: String,
    val passwort: String,
    val absender: String,
    val zeitgrenze: Duration = 3.seconds,
    // nur Testcode setzt false; Konfiguration.ausUmgebung() nie
    val tlsPflicht: Boolean = true,
) {
    // Das Passwort darf nicht ins Log.
    override fun toString(): String = "SmtpEinstellungen(host=$host, port=$port)"
}

/** E-Mail über ein SMTP-Relay (Angus Mail). STARTTLS ist Pflicht, es gibt keinen Rückfall auf Klartext. */
class SmtpVersand(
    private val einstellungen: SmtpEinstellungen,
) {
    private val eigenschaften =
        Properties().apply {
            val ms = einstellungen.zeitgrenze.inWholeMilliseconds.toString()
            put("mail.smtp.host", einstellungen.host)
            put("mail.smtp.port", einstellungen.port.toString())
            put("mail.smtp.auth", "true")
            put("mail.smtp.starttls.enable", "true")
            put("mail.smtp.starttls.required", einstellungen.tlsPflicht.toString())
            put("mail.smtp.ssl.checkserveridentity", "true")
            put("mail.smtp.connectiontimeout", ms)
            put("mail.smtp.timeout", ms)
            put("mail.smtp.writetimeout", ms)
            put("mail.debug", "false")
        }

    suspend fun sende(
        an: String,
        betreff: String,
        text: String,
    ) {
        try {
            withContext(Dispatchers.IO) {
                val sitzung = Session.getInstance(eigenschaften)
                val nachricht =
                    MimeMessage(sitzung).apply {
                        setFrom(InternetAddress(einstellungen.absender))
                        setRecipient(Message.RecipientType.TO, InternetAddress(an))
                        setSubject(betreff, Charsets.UTF_8.name())
                        setText(text, Charsets.UTF_8.name())
                    }
                Transport.send(nachricht, einstellungen.benutzer, einstellungen.passwort)
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            throw VersandFehler("email", e)
        }
    }
}
