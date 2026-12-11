@file:Suppress("UNUSED_PARAMETER")

package eu.digiro.backend.konto

// Stummel nach specs/features/konto/design.md, Abschnitt "Eingaberegeln" (T0e); die Umsetzung folgt in T28.
// Rückgabe null = angenommen, sonst der Grund (design.md: leer, ungueltig, nicht_sepa, zu_lang, fehlt).

enum class EingabeGrund(
    val code: String,
) {
    LEER("leer"),
    UNGUELTIG("ungueltig"),
    NICHT_SEPA("nicht_sepa"),
    ZU_LANG("zu_lang"),
    FEHLT("fehlt"),
}

object Eingaben {
    /** Vor- oder Nachname (REQ-001 K3, K10, K28); Länge in Codepoints. */
    fun pruefeName(name: String): EingabeGrund? = TODO("T28")

    /** Getrimmt und klein geschrieben; idempotent. */
    fun normalisiereEmail(email: String): String = TODO("T28")

    fun pruefeEmail(email: String): EingabeGrund? = TODO("T28")

    /** E.164, Ländervorwahl aus der SEPA-Liste (REQ-001 K8, K9). */
    fun pruefeMobilnummer(nummer: String): EingabeGrund? = TODO("T28")
}
