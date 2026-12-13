package eu.digiro.backend.konto

import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/** Ein neues Token: der Text für die Person und sein SHA-256-Hash für die Datenbank. */
class NeuesToken(
    val text: String,
    val hash: ByteArray,
)

/** HMAC- und Hash-Funktionen des Kontos (design.md, Datenmodell). Nichts davon wird geloggt. */
class Krypto(
    private val schluessel: ByteArray,
) {
    private val zufall = SecureRandom()

    fun hmac(daten: ByteArray): ByteArray =
        Mac
            .getInstance(HMAC)
            .apply { init(SecretKeySpec(schluessel, HMAC)) }
            .doFinal(daten)

    /** Empfänger (normalisierte E-Mail-Adresse oder Mobilnummer) für Versandgrenzen und Codes. */
    fun empfaenger(wert: String): ByteArray = hmac(wert.toByteArray(Charsets.UTF_8))

    /** SMS-Empfänger bei der Anmeldung ohne Konto: verhält sich wie ein echter Empfänger, existiert aber nicht. */
    fun smsOhneKonto(email: String): ByteArray = empfaenger("sms-ohne-konto:$email")

    fun codeHash(
        empfaengerHash: ByteArray,
        code: String,
    ): ByteArray = hmac("code:".toByteArray() + empfaengerHash + ":".toByteArray() + code.toByteArray(Charsets.UTF_8))

    /** Sechs Ziffern aus `SecureRandom`. */
    fun zufallsCode(): String = "%06d".format(zufall.nextInt(CODE_BEREICH))

    fun neuesToken(): NeuesToken {
        val bytes = ByteArray(TOKEN_BYTES).also { zufall.nextBytes(it) }
        return NeuesToken(Base64.getUrlEncoder().withoutPadding().encodeToString(bytes), sha256(bytes))
    }

    companion object {
        private const val HMAC = "HmacSHA256"
        private const val CODE_BEREICH = 1_000_000
        private const val TOKEN_BYTES = 32
        private val TOKEN_FORMAT = Regex("^[A-Za-z0-9_-]{43}$")

        fun sha256(bytes: ByteArray): ByteArray = MessageDigest.getInstance("SHA-256").digest(bytes)

        fun gleich(
            a: ByteArray,
            b: ByteArray,
        ): Boolean = MessageDigest.isEqual(a, b)

        /** Hash eines Tokens aus Kopfzeile oder Link; null, wenn es nicht dem Format von 32 Byte in Base64url entspricht. */
        fun tokenHash(text: String?): ByteArray? {
            if (text == null || !TOKEN_FORMAT.matches(text)) return null
            return sha256(Base64.getUrlDecoder().decode(text))
        }
    }
}
