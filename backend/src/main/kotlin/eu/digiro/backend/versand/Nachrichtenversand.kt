@file:Suppress("UNUSED_PARAMETER")

package eu.digiro.backend.versand

import java.net.URI
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds

// Stummel nach specs/features/konto/design.md (T0e); die Umsetzung folgt in T31.

interface Nachrichtenversand {
    /** Wirft [VersandFehler], wenn das Relay bzw. der Anbieter die Nachricht nicht angenommen hat. */
    suspend fun sende(nachricht: Nachricht)
}

sealed interface Nachricht {
    data class EmailCode(
        val an: String,
        val code: String,
    ) : Nachricht

    data class SmsCode(
        val an: String,
        val code: String,
    ) : Nachricht

    data class AnmeldeHinweis(
        val an: String,
    ) : Nachricht

    data class SperrLink(
        val an: String,
        val link: String,
    ) : Nachricht

    data class NeueBindung(
        val an: String,
        val sperrLink: String,
        val altesGeraetGesperrt: Boolean,
    ) : Nachricht

    data class GeraetGesperrt(
        val an: String,
    ) : Nachricht
}

class VersandFehler(
    val kanal: String,
    cause: Throwable?,
) : Exception(cause)

/** Einzige echte Implementierung; verteilt nach Kanal. */
class Versand(
    private val smtp: SmtpVersand,
    private val sms: SmsApiVersand,
) : Nachrichtenversand {
    override suspend fun sende(nachricht: Nachricht): Unit = TODO("T31")
}

data class SmtpEinstellungen(
    val host: String,
    val port: Int = 587,
    val benutzer: String,
    val passwort: String,
    val absender: String,
    val zeitgrenze: Duration = 3.seconds,
    // nur Testcode setzt false; Konfiguration.ausUmgebung() nie
    val tlsPflicht: Boolean = true,
)

class SmtpVersand(
    einstellungen: SmtpEinstellungen,
) {
    suspend fun sende(
        an: String,
        betreff: String,
        text: String,
    ): Unit = TODO("T31")
}

class SmsApiVersand(
    apiUrl: URI,
    schluessel: String,
    zeitgrenze: Duration = 3.seconds,
) {
    suspend fun sende(
        an: String,
        text: String,
    ): Unit = TODO("T31")
}

/** Feste Texte der Nachrichten (deutsch, nur Text, keine Namen). */
object Texte {
    fun sms(nachricht: Nachricht.SmsCode): String = TODO("T31")

    fun betreff(nachricht: Nachricht): String = TODO("T31")

    fun text(nachricht: Nachricht): String = TODO("T31")
}
