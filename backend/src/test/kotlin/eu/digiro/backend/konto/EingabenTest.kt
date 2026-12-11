package eu.digiro.backend.konto

import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.property.Arb
import io.kotest.property.arbitrary.Codepoint
import io.kotest.property.arbitrary.az
import io.kotest.property.arbitrary.element
import io.kotest.property.arbitrary.filter
import io.kotest.property.arbitrary.int
import io.kotest.property.arbitrary.list
import io.kotest.property.arbitrary.map
import io.kotest.property.arbitrary.string
import io.kotest.property.checkAll

private val BUCHSTABEN = listOf("a", "Z", "ä", "Ö", "ß", "é", "ñ", "ø", "世", "𠀀", "Ω") // 𠀀 = U+20000, außerhalb der BMP
private val ANDERE_ERLAUBTE = listOf("́", "-", "'", "’", " ") // kombinierender Akzent, Bindestrich, Apostroph, Leerzeichen
private val VERBOTENE = listOf("1", "7", "@", "_", "😀", "\n", "\t", "<", ".", "/", "\u0000", "€")

private fun cp(s: String) = s.codePointCount(0, s.length)

private fun String.wiederholt(n: Int) = repeat(n)

private fun ziffern(laenge: IntRange): Arb<String> = Arb.list(Arb.int(0..9), laenge).map { it.joinToString("") }

private val buchstabe = Arb.element(BUCHSTABEN)
private val erlaubtes = Arb.element(BUCHSTABEN + ANDERE_ERLAUBTE)

/** Gültiger Name: 2 bis 100 Codepoints, außen Buchstaben, innen alles Erlaubte. */
private val gueltigerName: Arb<String> =
    Arb.list(erlaubtes, 0..98).map { mitte -> "a" + mitte.joinToString("") + "b" }.filter { cp(it) <= 100 }

class EingabenTest :
    FunSpec({
        test("REQ-001 K3: Eigenschaft 2: jeder Name aus 1 bis 100 erlaubten Codepoints wird angenommen") {
            checkAll(300, gueltigerName) { name ->
                (cp(name) in 2..100) shouldBe true
                Eingaben.pruefeName(name) shouldBe null
            }
        }

        test("REQ-001 K3: Umlaute, Akzente, Bindestriche, Apostrophe und Leerzeichen werden angenommen") {
            listOf("Müller-Lüdenscheidt", "O'Brien", "D’Artagnan", "Jean Luc", "José", "Zoë", "Łukasz", "Nguyễn", "Anna-Lena Maria")
                .forEach { Eingaben.pruefeName(it) shouldBe null }
        }

        test("REQ-001 K10: Eigenschaft 3: leere oder nur aus Leerraum bestehende Namen sind leer") {
            checkAll(100, Arb.list(Arb.element(" ", "\t", "\n", " ", " "), 0..20)) { teile ->
                Eingaben.pruefeName(teile.joinToString("")) shouldBe EingabeGrund.LEER
            }
        }

        test("REQ-001 K28: Eigenschaft 3: mehr als 100 Codepoints sind zu lang, auch außerhalb der BMP und mit zerlegten Akzenten") {
            checkAll(200, Arb.list(buchstabe, 101..140)) { teile ->
                val name = teile.joinToString("")
                (cp(name) > 100) shouldBe true
                Eingaben.pruefeName(name) shouldBe EingabeGrund.ZU_LANG
            }
        }

        test("REQ-001 K28: Eigenschaft 3: jeder nicht erlaubte Codepoint macht den Namen ungültig") {
            checkAll(300, Arb.list(erlaubtes, 0..20), Arb.element(VERBOTENE), Arb.list(erlaubtes, 0..20)) { vorn, falsch, hinten ->
                // außen Buchstaben, damit das Trimmen den verbotenen Rest nicht entfernt
                val name = "a" + vorn.joinToString("") + falsch + hinten.joinToString("") + "b"
                Eingaben.pruefeName(name) shouldBe EingabeGrund.UNGUELTIG
            }
        }

        test("REQ-001 K28: Grenzwerte 100 und 101 Codepoints") {
            Eingaben.pruefeName("a".wiederholt(100)) shouldBe null
            Eingaben.pruefeName("a".wiederholt(101)) shouldBe EingabeGrund.ZU_LANG
            // Zeichen außerhalb der BMP: 100 Codepoints sind 200 UTF-16-Einheiten
            Eingaben.pruefeName("𠀀".wiederholt(100)) shouldBe null
            Eingaben.pruefeName("𠀀".wiederholt(101)) shouldBe EingabeGrund.ZU_LANG
            // zerlegtes é (e + Akzent) zählt als 2
            Eingaben.pruefeName("é".wiederholt(50)) shouldBe null
            Eingaben.pruefeName("é".wiederholt(51)) shouldBe EingabeGrund.ZU_LANG
            // zusammengesetztes é zählt als 1
            Eingaben.pruefeName("é".wiederholt(100)) shouldBe null
            Eingaben.pruefeName("é".wiederholt(101)) shouldBe EingabeGrund.ZU_LANG
        }

        test("REQ-001 K28: Leerraum außen zählt nicht mit, Leerraum innen schon") {
            Eingaben.pruefeName("  " + "a".wiederholt(100) + "\t ") shouldBe null
            Eingaben.pruefeName("a".wiederholt(50) + " " + "a".wiederholt(50)) shouldBe EingabeGrund.ZU_LANG
        }

        test("REQ-001 K28: Ziffern und Sonderzeichen sind ungültig, innerer Zeilenumbruch auch") {
            listOf("Anna2", "R2-D2", "a@b", "Max_Mustermann", "Max\nMustermann", "Max😀", "<b>Max</b>", "Max.").forEach {
                Eingaben.pruefeName(it) shouldBe EingabeGrund.UNGUELTIG
            }
        }

        test(
            "REQ-001 K4: Eigenschaft 4: E-Mail normalisieren ist idempotent und unabhängig von Groß-/Kleinschreibung und äußeren Leerzeichen",
        ) {
            val teil =
                Arb.string(
                    1..10,
                    io.kotest.property.arbitrary.Codepoint
                        .az(),
                )
            checkAll(200, teil, teil, Arb.int(0..3), Arb.int(0..3)) { lokal, domain, vor, nach ->
                val adresse = "$lokal@$domain.de"
                val gross = adresse.uppercase()
                val n = Eingaben.normalisiereEmail(" ".repeat(vor) + gross + "\t".repeat(nach))
                Eingaben.normalisiereEmail(n) shouldBe n
                n shouldBe Eingaben.normalisiereEmail(adresse)
                n shouldBe adresse
            }
        }

        test("REQ-001 K8: gültige E-Mail-Adressen werden angenommen") {
            listOf("anna@example.org", "a.b-c_d+tag@sub.example.co.uk", "A@B.DE").forEach { Eingaben.pruefeEmail(it) shouldBe null }
        }

        test(
            "REQ-001 K8: ungültige E-Mail-Adressen sind ungültig (kein @, zwei @, leerer lokaler Teil, Domain ohne Punkt, Leer- und Steuerzeichen)",
        ) {
            listOf(
                "anna.example.org",
                "a@b@example.org",
                "@example.org",
                "anna@example",
                "an na@example.org",
                "anna@exa mple.org",
                "anna\r\nBcc: x@y.de@example.org",
                "anna@example.org\r\nBcc: x@y.de",
                "an\u0000na@example.org",
                "a".repeat(250) + "@example.org",
            ).forEach { Eingaben.pruefeEmail(it) shouldBe EingabeGrund.UNGUELTIG }
        }

        test("REQ-001 K8: E-Mail mit genau 254 Zeichen ist erlaubt, mit 255 nicht") {
            val rest = "@example.org"
            Eingaben.pruefeEmail("a".repeat(254 - rest.length) + rest) shouldBe null
            Eingaben.pruefeEmail("a".repeat(255 - rest.length) + rest) shouldBe EingabeGrund.UNGUELTIG
        }

        test("REQ-001 K9: Eigenschaft 5: jede deutsche Mobilfunknummer +49 15x/16x/17x mit 8 oder 9 weiteren Ziffern wird angenommen") {
            val ziffern = ziffern(8..9)
            checkAll(300, Arb.element('5', '6', '7'), ziffern) { netz, rest ->
                Eingaben.pruefeMobilnummer("+491$netz$rest") shouldBe null
            }
        }

        test("REQ-001 K9: Eigenschaft 5: jede andere formal gültige Nummer ist nicht_unterstuetzt") {
            val mobil = Regex("""^\+491[5-7][0-9]{8,9}$""")
            val formalGueltig =
                ziffern(8..15)
                    .filter { it[0] != '0' }
                    .map { "+$it" }
                    .filter { !mobil.matches(it) }
            checkAll(500, formalGueltig) { nummer ->
                Eingaben.pruefeMobilnummer(nummer)?.code shouldBe "nicht_unterstuetzt"
            }
        }

        test("REQ-001 K9: Beispiele nicht unterstützter Nummern: Ausland, Festnetz, andere Mobilvorwahl, falsche Länge") {
            listOf(
                "+4367712345678", // Österreich
                "+33612345678", // Frankreich
                "+4930123456", // Berlin Festnetz
                "+4918012345678", // 018
                "+491412345678", // 014
                "+49151123456", // 15 + 7 Ziffern: zu kurz für Mobilfunk
                "+49151123456789", // 15 + 10 Ziffern: zu lang für Mobilfunk
            ).forEach { Eingaben.pruefeMobilnummer(it)?.code shouldBe "nicht_unterstuetzt" }
        }

        test("REQ-001 K9: Grenzwerte: nach +49 15/16/17 sind 8 und 9 weitere Ziffern ok, 7 und 10 nicht") {
            Eingaben.pruefeMobilnummer("+491511234567") shouldBe null // 8 Ziffern
            Eingaben.pruefeMobilnummer("+4915112345678") shouldBe null // 9 Ziffern
            Eingaben.pruefeMobilnummer("+49151123456")?.code shouldBe "nicht_unterstuetzt" // 7 Ziffern
            Eingaben.pruefeMobilnummer("+49151123456789")?.code shouldBe "nicht_unterstuetzt" // 10 Ziffern
        }

        test("REQ-001 K8: mehr als 15 Ziffern sind als E.164 ungültig, nicht nur nicht unterstützt") {
            Eingaben.pruefeMobilnummer("+4915112345678901") shouldBe EingabeGrund.UNGUELTIG // 16 Ziffern
            Eingaben.pruefeMobilnummer("+491511234567890") shouldBe EingabeGrund.NICHT_UNTERSTUETZT // genau 15 Ziffern
        }

        test("REQ-001 K8: formal ungültige Mobilnummern sind ungueltig") {
            listOf(
                "",
                "015112345678",
                "004915112345678",
                "+0151123456789",
                "+49 151 12345678",
                "+49-151-12345678",
                "+49151abc45678",
                "+4915112",
                "+49151123456789012345",
                "4915112345678",
                "+4915112345678\n",
            ).forEach { Eingaben.pruefeMobilnummer(it) shouldBe EingabeGrund.UNGUELTIG }
        }
    })
