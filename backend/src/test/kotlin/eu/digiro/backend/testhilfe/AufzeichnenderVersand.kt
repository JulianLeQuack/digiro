package eu.digiro.backend.testhilfe

import eu.digiro.backend.versand.Nachricht
import eu.digiro.backend.versand.Nachrichtenversand
import eu.digiro.backend.versand.VersandFehler
import kotlinx.coroutines.delay
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicInteger
import kotlin.time.Duration
import kotlin.time.Duration.Companion.ZERO

fun kanalVon(nachricht: Nachricht): String = if (nachricht is Nachricht.SmsCode) "sms" else "email"

/** Was beim Empfänger ankommt: Kanal, Adresse bzw. Nummer und der Inhalt, soweit er Code oder Link enthält. */
data class Eingang(
    val kanal: String,
    val an: String,
    val inhalt: String,
)

/** Aufzeichnende Attrappe von `Nachrichtenversand` (nur Testcode, Art. 6: mit Vertragstest in T4). */
class AufzeichnenderVersand : Nachrichtenversand {
    val nachrichten = CopyOnWriteArrayList<Nachricht>()
    private val versuchsZaehler = AtomicInteger()

    /** Alle Aufrufe von `sende`, auch gescheiterte. */
    val versuche: Int get() = versuchsZaehler.get()

    @Volatile var scheitertFuer: (Nachricht) -> Boolean = { false }

    @Volatile var verzoegerung: Duration = ZERO

    override suspend fun sende(nachricht: Nachricht) {
        versuchsZaehler.incrementAndGet()
        if (verzoegerung > ZERO) delay(verzoegerung)
        if (scheitertFuer(nachricht)) throw VersandFehler(kanalVon(nachricht), null)
        nachrichten += nachricht
    }

    fun eingaenge(): List<Eingang> = nachrichten.map { Eingang(kanalVon(it), empfaengerVon(it), inhaltVon(it)) }

    inline fun <reified T : Nachricht> alle(): List<T> = nachrichten.filterIsInstance<T>()

    fun emailCodeAn(email: String): String? =
        nachrichten
            .filterIsInstance<Nachricht.EmailCode>()
            .lastOrNull { it.an == email }
            ?.code

    fun smsCodeAn(nummer: String): String? =
        nachrichten
            .filterIsInstance<Nachricht.SmsCode>()
            .lastOrNull { it.an == nummer }
            ?.code

    /** Wartet (höchstens 3 s), bis [bedingung] gilt; für Nachrichten, die im Hintergrund versendet werden. */
    suspend fun warteBis(bedingung: () -> Boolean): Boolean {
        repeat(60) {
            if (bedingung()) return true
            delay(50)
        }
        return bedingung()
    }

    companion object {
        fun empfaengerVon(n: Nachricht): String =
            when (n) {
                is Nachricht.EmailCode -> n.an
                is Nachricht.SmsCode -> n.an
                is Nachricht.AnmeldeHinweis -> n.an
                is Nachricht.SperrLink -> n.an
                is Nachricht.NeueBindung -> n.an
                is Nachricht.GeraetGesperrt -> n.an
            }

        fun inhaltVon(n: Nachricht): String =
            when (n) {
                is Nachricht.EmailCode -> n.code
                is Nachricht.SmsCode -> n.code
                is Nachricht.SperrLink -> n.link
                is Nachricht.NeueBindung -> n.sperrLink
                is Nachricht.AnmeldeHinweis, is Nachricht.GeraetGesperrt -> ""
            }
    }
}
