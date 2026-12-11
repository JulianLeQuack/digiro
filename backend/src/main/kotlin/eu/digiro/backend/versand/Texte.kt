package eu.digiro.backend.versand

/** Feste Texte der Nachrichten (deutsch, nur Text, kein HTML, keine Namen). */
object Texte {
    fun sms(nachricht: Nachricht.SmsCode): String = "Dein Digiro-Code: ${nachricht.code}. Er gilt 10 Minuten. Gib ihn nie weiter."

    fun betreff(nachricht: Nachricht): String =
        when (nachricht) {
            is Nachricht.EmailCode, is Nachricht.SmsCode -> "Dein Digiro-Code"
            is Nachricht.AnmeldeHinweis -> "Digiro: Anmeldung mit deiner E-Mail-Adresse"
            is Nachricht.SperrLink -> "Digiro: Gerät sperren"
            is Nachricht.NeueBindung -> "Digiro: Neues Gerät angemeldet"
            is Nachricht.GeraetGesperrt -> "Digiro: Dein Gerät wurde gesperrt"
        }

    fun text(nachricht: Nachricht): String =
        when (nachricht) {
            is Nachricht.EmailCode -> {
                "Dein Digiro-Code lautet ${nachricht.code}.\n\n" +
                    "Er gilt 10 Minuten. Gib ihn niemandem weiter. " +
                    "Wenn du ihn nicht angefordert hast, kannst du diese E-Mail ignorieren."
            }

            is Nachricht.SmsCode -> {
                sms(nachricht)
            }

            is Nachricht.AnmeldeHinweis -> {
                "Jemand hat versucht, mit dieser E-Mail-Adresse ein Digiro-Konto anzulegen. " +
                    "Du hast schon ein Konto. Melde dich in der App mit \"Anmelden\" an.\n\n" +
                    "Wenn du das nicht warst, kannst du diese E-Mail ignorieren."
            }

            is Nachricht.SperrLink -> {
                "Mit diesem Link kannst du das Gerät sperren, das mit deinem Digiro-Konto verbunden ist:\n\n" +
                    "${nachricht.link}\n\n" +
                    "Der Link gilt 30 Minuten und lässt sich einmal verwenden. " +
                    "Wenn du ihn nicht angefordert hast, kannst du diese E-Mail ignorieren."
            }

            is Nachricht.NeueBindung -> {
                val sperre =
                    if (nachricht.altesGeraetGesperrt) {
                        "Das bisherige Gerät wurde dadurch gesperrt.\n\n"
                    } else {
                        "\n"
                    }
                "Dein Digiro-Konto wurde auf einem neuen Gerät angemeldet.\n" + sperre +
                    "Warst du das nicht? Dann sperre das neue Gerät sofort mit diesem Link:\n\n" +
                    "${nachricht.sperrLink}\n\n" +
                    "Der Link gilt 30 Minuten und lässt sich einmal verwenden."
            }

            is Nachricht.GeraetGesperrt -> {
                "Das mit deinem Digiro-Konto verbundene Gerät wurde gesperrt. " +
                    "Du kannst dich in der App auf einem Gerät neu anmelden.\n\n" +
                    "Warst du das nicht, melde dich neu an und wende dich an uns."
            }
        }
}
