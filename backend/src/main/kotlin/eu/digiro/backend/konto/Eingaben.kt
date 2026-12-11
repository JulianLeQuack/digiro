package eu.digiro.backend.konto

import java.util.Locale

// Prüfregeln nach specs/features/konto/design.md, Abschnitt "Eingaberegeln". Rückgabe null = angenommen,
// sonst der Grund. Dieselben Regeln gelten in der App (app/lib/src/konto/eingaben.dart); das Backend entscheidet.

enum class EingabeGrund(
    val code: String,
) {
    LEER("leer"),
    UNGUELTIG("ungueltig"),
    NICHT_UNTERSTUETZT("nicht_unterstuetzt"),
    ZU_LANG("zu_lang"),
    FEHLT("fehlt"),
}

object Eingaben {
    private const val MAX_NAME = 100
    private const val MAX_EMAIL = 254
    private val MOBILNUMMER_FORMAT = Regex("""^\+[1-9][0-9]{7,14}$""")

    // Deutsche Mobilfunknummern (0)15, (0)16, (0)17; Quelle: Bundesnetzagentur, Mobile Dienste
    private val DEUTSCHE_MOBILNUMMER = Regex("""^\+491[5-7][0-9]{8,9}$""")
    private val ERLAUBTE_ZEICHEN = setOf('-', '\'', '’', ' ')
    private val MARKEN =
        setOf(
            Character.NON_SPACING_MARK,
            Character.COMBINING_SPACING_MARK,
            Character.ENCLOSING_MARK,
        )

    /** Vor- oder Nachname (REQ-001 K3, K10, K28); Länge in Codepoints, ohne Normalisierung. */
    fun pruefeName(name: String): EingabeGrund? {
        val getrimmt = name.trim()
        return when {
            getrimmt.isEmpty() -> EingabeGrund.LEER
            getrimmt.codePointCount(0, getrimmt.length) > MAX_NAME -> EingabeGrund.ZU_LANG
            getrimmt.codePoints().allMatch { istErlaubt(it) } -> null
            else -> EingabeGrund.UNGUELTIG
        }
    }

    private fun istErlaubt(codepoint: Int): Boolean =
        Character.isLetter(codepoint) ||
            Character.getType(codepoint).toByte() in MARKEN ||
            (codepoint <= Char.MAX_VALUE.code && codepoint.toChar() in ERLAUBTE_ZEICHEN)

    /** Getrimmt und klein geschrieben; idempotent. */
    fun normalisiereEmail(email: String): String = email.trim().lowercase(Locale.ROOT)

    fun pruefeEmail(email: String): EingabeGrund? {
        val e = normalisiereEmail(email)
        val teile = e.split('@')
        val ok =
            e.length <= MAX_EMAIL &&
                teile.size == 2 &&
                teile[0].isNotEmpty() &&
                '.' in teile[1] &&
                !teile[1].startsWith('.') &&
                !teile[1].endsWith('.') &&
                e.none { it.isWhitespace() || it.isISOControl() }
        return if (ok) null else EingabeGrund.UNGUELTIG
    }

    /** E.164; nur deutsche Mobilfunknummern (REQ-001 K8, K9). */
    fun pruefeMobilnummer(nummer: String): EingabeGrund? =
        when {
            !MOBILNUMMER_FORMAT.matches(nummer) -> EingabeGrund.UNGUELTIG
            !DEUTSCHE_MOBILNUMMER.matches(nummer) -> EingabeGrund.NICHT_UNTERSTUETZT
            else -> null
        }
}
