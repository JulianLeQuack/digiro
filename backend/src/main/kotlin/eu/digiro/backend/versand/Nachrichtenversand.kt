package eu.digiro.backend.versand

interface Nachrichtenversand {
    /** Wirft [VersandFehler], wenn das Relay bzw. der Anbieter die Nachricht nicht angenommen hat. */
    suspend fun sende(nachricht: Nachricht)
}

/**
 * Nachrichten an Personen. `toString()` nennt weder Empfänger noch Code oder Link (Artikel 13),
 * damit sie nicht versehentlich in Logs landen.
 */
sealed interface Nachricht {
    /** E-Mail-Adresse bzw. Mobilnummer des Empfängers. */
    val an: String

    data class EmailCode(
        override val an: String,
        val code: String,
    ) : Nachricht {
        override fun toString(): String = "EmailCode"
    }

    data class SmsCode(
        override val an: String,
        val code: String,
    ) : Nachricht {
        override fun toString(): String = "SmsCode"
    }

    data class AnmeldeHinweis(
        override val an: String,
    ) : Nachricht {
        override fun toString(): String = "AnmeldeHinweis"
    }

    data class SperrLink(
        override val an: String,
        val link: String,
    ) : Nachricht {
        override fun toString(): String = "SperrLink"
    }

    data class NeueBindung(
        override val an: String,
        val sperrLink: String,
        val altesGeraetGesperrt: Boolean,
    ) : Nachricht {
        override fun toString(): String = "NeueBindung"
    }

    data class GeraetGesperrt(
        override val an: String,
    ) : Nachricht {
        override fun toString(): String = "GeraetGesperrt"
    }
}

/** [kanal] ist `email` oder `sms`. Die Ursache kann personenbezogene Daten enthalten und gehört nicht ins Log. */
class VersandFehler(
    val kanal: String,
    cause: Throwable?,
) : Exception("Versand über $kanal fehlgeschlagen", cause)

/** Einzige echte Implementierung; verteilt nach Kanal. */
class Versand(
    private val smtp: SmtpVersand,
    private val sms: SmsApiVersand,
) : Nachrichtenversand {
    override suspend fun sende(nachricht: Nachricht) {
        when (nachricht) {
            is Nachricht.SmsCode -> sms.sende(nachricht.an, Texte.sms(nachricht))
            else -> smtp.sende(nachricht.an, Texte.betreff(nachricht), Texte.text(nachricht))
        }
    }
}
