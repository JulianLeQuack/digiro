package eu.digiro.backend.konto

import eu.digiro.backend.Abhaengigkeiten
import eu.digiro.backend.Rechtstexte
import eu.digiro.backend.datenbank.transaktion
import eu.digiro.backend.versand.Nachricht
import eu.digiro.backend.versand.VersandFehler
import io.ktor.http.HttpStatusCode
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.slf4j.LoggerFactory
import java.nio.ByteBuffer
import java.sql.Connection
import java.time.Duration
import java.time.Instant
import java.util.UUID

private const val EMAIL = "email"
private const val SMS = "sms"
private val CODE_GUELTIG: Duration = Duration.ofMinutes(10)
private val VORGANG_GUELTIG: Duration = Duration.ofHours(24)
private val SPERRLINK_GUELTIG: Duration = Duration.ofMinutes(30)
private val VERSAND_FENSTER: Duration = Duration.ofMinutes(60)
private const val MAX_FEHLVERSUCHE = 5
private const val NANOS_PRO_MS = 1_000_000L

private val NICHT_GEFUNDEN = fehler(HttpStatusCode.NotFound, "vorgang_unbekannt")

/** Eine mögliche Empfängerin bzw. ein Empfänger mit Kanal und HMAC. */
private class Empfaenger(
    val kanal: String,
    val hash: ByteArray,
)

/** Ein Empfänger ist an der Versandgrenze: nichts wird reserviert oder gesendet (der Aufrufer bricht ab). */
private class Warten(
    val kanal: String,
    val grund: Grund,
    val bis: Instant,
) : RuntimeException(null, null, false, false)

private class VorgangZeile(
    val id: UUID,
    val art: String,
    val kontoId: UUID?,
    val vorname: String?,
    val nachname: String?,
    val email: String?,
    val mobilnummer: String?,
    val emailBestaetigt: Boolean,
    val smsBestaetigt: Boolean,
)

private class KontoZeile(
    val id: UUID,
    val vorname: String,
    val nachname: String,
    val email: String,
    val mobilnummer: String,
)

private class Ergebnis(
    val resp: Resp,
    val danach: Nachricht? = null,
    val kontoId: UUID? = null,
)

/** Ablauflogik für Registrierung, Anmeldung, Codes, Gerät und Sperr-Links (REQ-001, REQ-002, REQ-003, REQ-019). */
class KontoDienst(
    private val abh: Abhaengigkeiten,
    private val scope: CoroutineScope,
) {
    private val log = LoggerFactory.getLogger(KontoDienst::class.java)
    private val krypto = Krypto(abh.hmacSchluessel)
    private val ds get() = abh.datenquelle

    private fun jetzt(): Instant = abh.clock.instant()

    // ---------------------------------------------------------------- Rechtstexte

    fun rechtstexte(): Resp = Resp(HttpStatusCode.OK, rechtstexteJson(abh.rechtstexte))

    private fun rechtstexteJson(r: Rechtstexte): JsonObject =
        buildJsonObject {
            put(
                "nutzungsbedingungen",
                buildJsonObject {
                    put("version", r.nutzungsbedingungen.version)
                    put("url", r.nutzungsbedingungen.url)
                },
            )
            put(
                "datenschutz",
                buildJsonObject {
                    put("version", r.datenschutz.version)
                    put("url", r.datenschutz.url)
                },
            )
        }

    private fun veraltet(): Resp =
        fehler(HttpStatusCode.Conflict, "zustimmung_veraltet") { put("aktuell", rechtstexteJson(abh.rechtstexte)) }

    private fun istAktuell(
        nutzungsbedingungen: String?,
        datenschutz: String?,
    ): Boolean =
        nutzungsbedingungen == abh.rechtstexte.nutzungsbedingungen.version &&
            datenschutz == abh.rechtstexte.datenschutz.version

    // ---------------------------------------------------------------- Registrierung und Anmeldung

    suspend fun registriere(body: JsonObject): Resp {
        val start = System.nanoTime()
        val vorname = body.text("vorname")
        val nachname = body.text("nachname")
        val email = body.text("email")
        val mobil = body.text("mobilnummer")
        val volljaehrig = body.bool("volljaehrig")
        val zustimmungNb = body.bool("zustimmungNutzungsbedingungen")
        val zustimmungDs = body.bool("zustimmungDatenschutz")
        val nbVersion = body.text("nutzungsbedingungenVersion")
        val dsVersion = body.text("datenschutzVersion")

        val felder = linkedMapOf<String, EingabeGrund>()
        Eingaben.pruefeName(vorname)?.let { felder["vorname"] = it }
        Eingaben.pruefeName(nachname)?.let { felder["nachname"] = it }
        Eingaben.pruefeEmail(email)?.let { felder["email"] = it }
        Eingaben.pruefeMobilnummer(mobil)?.let { felder["mobilnummer"] = it }
        if (!volljaehrig) felder["volljaehrig"] = EingabeGrund.FEHLT
        if (!zustimmungNb) felder["zustimmungNutzungsbedingungen"] = EingabeGrund.FEHLT
        if (!zustimmungDs) felder["zustimmungDatenschutz"] = EingabeGrund.FEHLT
        if (felder.isNotEmpty()) return eingabeUngueltig(felder)
        if (!istAktuell(nbVersion, dsVersion)) return veraltet()

        val emailN = Eingaben.normalisiereEmail(email)
        val vorgangId = UUID.randomUUID()
        val emailCode = krypto.zufallsCode()
        val smsCode = krypto.zufallsCode()
        val emailHash = krypto.empfaenger(emailN)
        val smsHash = krypto.empfaenger(mobil)
        val zeit = jetzt()

        val bekannt =
            try {
                ds.transaktion { c ->
                    c.reserviere(listOf(Empfaenger(EMAIL, emailHash), Empfaenger(SMS, smsHash)), zeit)
                    val bekannt = c.abfrage("SELECT 1 FROM konto WHERE email = ?", emailN) { it.next() }
                    c.legeVorgangAn(vorgangId, "registrierung", null, vorname.trim(), nachname.trim(), emailN, mobil, zeit)
                    c.setzeCode(emailHash, vorgangId, EMAIL, krypto.codeHash(emailHash, emailCode), zeit)
                    c.setzeCode(smsHash, vorgangId, SMS, krypto.codeHash(smsHash, smsCode), zeit)
                    bekannt
                }
            } catch (w: Warten) {
                return warten(w)
            }
        val emailNachricht: Nachricht =
            if (bekannt) Nachricht.AnmeldeHinweis(emailN) else Nachricht.EmailCode(emailN, emailCode)
        val smsNachricht = Nachricht.SmsCode(mobil, smsCode)
        return versendeUndAntworte(
            start,
            zeit,
            listOf(EMAIL to emailNachricht, SMS to smsNachricht),
            mapOf(EMAIL to emailHash, SMS to smsHash),
            vorgangId,
        )
    }

    suspend fun anmelden(body: JsonObject): Resp {
        val start = System.nanoTime()
        val email = body.text("email")
        Eingaben.pruefeEmail(email)?.let { return eingabeUngueltig(mapOf("email" to it)) }
        val emailN = Eingaben.normalisiereEmail(email)
        val vorgangId = UUID.randomUUID()
        val emailCode = krypto.zufallsCode()
        val smsCode = krypto.zufallsCode()
        val emailHash = krypto.empfaenger(emailN)
        val zeit = jetzt()

        class Angelegt(
            val konto: KontoZeile?,
            val smsHash: ByteArray,
        )

        val angelegt =
            try {
                ds.transaktion { c ->
                    val konto = c.kontoNachEmail(emailN)
                    val smsHash = if (konto != null) krypto.empfaenger(konto.mobilnummer) else krypto.smsOhneKonto(emailN)
                    c.reserviere(listOf(Empfaenger(EMAIL, emailHash), Empfaenger(SMS, smsHash)), zeit)
                    c.legeVorgangAn(vorgangId, "anmeldung", konto?.id, null, null, null, null, zeit)
                    c.setzeCode(emailHash, vorgangId, EMAIL, krypto.codeHash(emailHash, emailCode), zeit)
                    c.setzeCode(smsHash, vorgangId, SMS, krypto.codeHash(smsHash, smsCode), zeit)
                    Angelegt(konto, smsHash)
                }
            } catch (w: Warten) {
                return warten(w)
            }
        // Ohne Konto wird nichts versendet; Antwort, Zähler und Wartezeit sind trotzdem gleich (REQ-019 K6).
        val nachrichten =
            angelegt.konto?.let {
                listOf(EMAIL to Nachricht.EmailCode(it.email, emailCode), SMS to Nachricht.SmsCode(it.mobilnummer, smsCode))
            } ?: emptyList()
        return versendeUndAntworte(
            start,
            zeit,
            nachrichten,
            mapOf(EMAIL to emailHash, SMS to angelegt.smsHash),
            vorgangId,
        )
    }

    suspend fun neuerCode(
        vorgangText: String,
        body: JsonObject,
    ): Resp {
        val start = System.nanoTime()
        val kanal = body.text("kanal").also { if (it != EMAIL && it != SMS) throw AnfrageFehler() }
        val id = parseUuid(vorgangText) ?: return NICHT_GEFUNDEN
        val code = krypto.zufallsCode()
        val zeit = jetzt()

        class Vorbereitet(
            val hash: ByteArray,
            val nachricht: Nachricht?,
        )

        val vorbereitet =
            try {
                ds.transaktion { c ->
                    val v = c.ladeVorgang(id, zeit) ?: return@transaktion null
                    val konto = v.kontoId?.let { c.kontoNachId(it) }
                    val adresse =
                        when {
                            v.art == "registrierung" && kanal == EMAIL -> v.email
                            v.art == "registrierung" -> v.mobilnummer
                            konto != null && kanal == EMAIL -> konto.email
                            konto != null -> konto.mobilnummer
                            else -> null
                        }
                    val hash =
                        if (adresse != null) {
                            krypto.empfaenger(adresse)
                        } else {
                            // Anmeldung ohne Konto: der Empfänger steht nur im vorhandenen Code-Eintrag
                            c.abfrage("SELECT empfaenger_hash FROM code WHERE vorgang_id = ? AND kanal = ?", id, kanal) {
                                if (it.next()) it.getBytes(1) else null
                            } ?: return@transaktion null
                        }
                    c.reserviere(listOf(Empfaenger(kanal, hash)), zeit)
                    c.setzeCode(hash, id, kanal, krypto.codeHash(hash, code), zeit)
                    val bekannt =
                        v.art == "registrierung" && kanal == EMAIL &&
                            c.abfrage("SELECT 1 FROM konto WHERE email = ?", adresse) { it.next() }
                    val nachricht: Nachricht? =
                        when {
                            adresse == null -> null
                            bekannt -> Nachricht.AnmeldeHinweis(adresse)
                            kanal == EMAIL -> Nachricht.EmailCode(adresse, code)
                            else -> Nachricht.SmsCode(adresse, code)
                        }
                    Vorbereitet(hash, nachricht)
                }
            } catch (w: Warten) {
                return warten(w)
            } ?: return NICHT_GEFUNDEN
        return versendeUndAntworte(
            start,
            zeit,
            listOfNotNull(vorbereitet.nachricht?.let { kanal to it }),
            mapOf(kanal to vorbereitet.hash),
            null,
        )
    }

    private fun warten(w: Warten): Resp =
        fehler(HttpStatusCode.TooManyRequests, "warten") {
            put("kanal", w.kanal)
            put("grund", if (w.grund == Grund.FRIST) "frist" else "limit")
            put("wartenBis", w.bis.toString())
        }

    private fun eingabeUngueltig(felder: Map<String, EingabeGrund>): Resp =
        fehler(HttpStatusCode.UnprocessableEntity, "eingabe_ungueltig") {
            put(
                "felder",
                buildJsonObject { felder.forEach { (feld, grund) -> put(feld, grund.code) } },
            )
        }

    /**
     * Versendet parallel mit festem Budget (design.md, "Versand und Antwortzeiten"). Was bis dahin nicht bestätigt ist,
     * gilt als Versandfehler (503); die Reservierung wird nur bei bestätigtem Fehler zurückgenommen. Jede Antwort kommt frühestens nach der Mindestantwortzeit.
     */
    private suspend fun versendeUndAntworte(
        startNanos: Long,
        reserviertAm: Instant,
        nachrichten: List<Pair<String, Nachricht>>,
        hashes: Map<String, ByteArray>,
        vorgangId: UUID?,
    ): Resp {
        val auftraege = nachrichten.map { (kanal, n) -> kanal to scope.async { versendeEine(n) } }
        withTimeoutOrNull(abh.versandbudget) { auftraege.forEach { it.second.await() } }
        val gescheitert = auftraege.filter { (_, job) -> !(job.isCompleted && !job.isCancelled && job.await()) }
        // Nur ein bestätigter Fehler nimmt die Reservierung zurück. Läuft der Versand nach dem Budget noch, kann die
        // Nachricht später ankommen; die Reservierung bleibt, damit das Limit nicht umgangen wird (REQ-001 K18).
        gescheitert
            .filter { (_, job) -> job.isCompleted && !job.isCancelled }
            .forEach { (kanal, _) -> hashes[kanal]?.let { nimmReservierungZurueck(it, reserviertAm) } }
        val resp =
            if (gescheitert.isEmpty()) {
                Resp(
                    HttpStatusCode.Accepted,
                    buildJsonObject { vorgangId?.let { put("vorgangId", it.toString()) } },
                )
            } else {
                val kanal = gescheitert.first().first
                log.warn("Versand fehlgeschlagen: Kanal={} Vorgang={}", kanal, vorgangId)
                fehler(HttpStatusCode.ServiceUnavailable, "versand_fehlgeschlagen") {
                    put("kanal", kanal)
                    vorgangId?.let { put("vorgangId", it.toString()) }
                }
            }
        wartMindestzeit(startNanos)
        return resp
    }

    private suspend fun wartMindestzeit(startNanos: Long) {
        val rest = abh.mindestantwortzeit.inWholeNanoseconds - (System.nanoTime() - startNanos)
        if (rest > 0) delay((rest + NANOS_PRO_MS - 1) / NANOS_PRO_MS)
    }

    private suspend fun versendeEine(n: Nachricht): Boolean =
        try {
            abh.versand.sende(n)
            true
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            log.warn("Versand fehlgeschlagen: Nachricht={} Ursache={}", n::class.simpleName, ursache(e))
            false
        }

    /** Nur Klassennamen: Meldungen können Adressen oder Nummern enthalten. */
    private fun ursache(e: Exception): String? = ((e as? VersandFehler)?.cause ?: e)::class.simpleName

    private suspend fun nimmReservierungZurueck(
        hash: ByteArray,
        zeit: Instant,
    ) {
        try {
            ds.transaktion { c ->
                c.aktualisiere(
                    "DELETE FROM versand WHERE ctid = " +
                        "(SELECT ctid FROM versand WHERE empfaenger_hash = ? AND gesendet_am = ? LIMIT 1)",
                    hash,
                    zeit,
                )
            }
        } catch (e: java.sql.SQLException) {
            log.error("Reservierung konnte nicht zurückgenommen werden: Ursache={}", e::class.simpleName)
        }
    }

    /** Sendet im Hintergrund; Fehler werden mit Konto-ID und Nachrichtentyp geloggt, nie wiederholt (E8). */
    private fun imHintergrund(
        nachricht: Nachricht,
        kontoId: UUID,
    ) {
        scope.launch {
            try {
                abh.versand.sende(nachricht)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                log.error(
                    "Versand im Hintergrund fehlgeschlagen: Konto={} Nachricht={} Ursache={}",
                    kontoId,
                    nachricht::class.simpleName,
                    ursache(e),
                )
            }
        }
    }

    // ---------------------------------------------------------------- Bestätigung

    suspend fun bestaetige(
        vorgangText: String,
        body: JsonObject,
    ): Resp {
        val kanal = body.text("kanal").also { if (it != EMAIL && it != SMS) throw AnfrageFehler() }
        val eingegeben = body.text("code")
        val id = parseUuid(vorgangText) ?: return NICHT_GEFUNDEN
        val zeit = jetzt()
        return ds.transaktion { c ->
            val v = c.ladeVorgang(id, zeit) ?: return@transaktion NICHT_GEFUNDEN
            val z =
                c.abfrage(
                    "SELECT empfaenger_hash, code_hash, erstellt_am, fehlversuche FROM code " +
                        "WHERE vorgang_id = ? AND kanal = ? FOR UPDATE",
                    id,
                    kanal,
                ) {
                    if (it.next()) {
                        CodeZeile(it.getBytes(1), it.getBytes(2), it.instant("erstellt_am"), it.getInt(4))
                    } else {
                        null
                    }
                } ?: return@transaktion codeUngueltig(kanal, "abgelaufen")
            when {
                z.fehlversuche >= MAX_FEHLVERSUCHE -> {
                    codeUngueltig(kanal, "zu_viele_versuche")
                }

                Duration.between(z.erstellt, zeit) > CODE_GUELTIG -> {
                    codeUngueltig(kanal, "abgelaufen")
                }

                !Krypto.gleich(z.codeHash, krypto.codeHash(z.empfaenger, eingegeben)) -> {
                    val n =
                        c.abfrage(
                            "UPDATE code SET fehlversuche = fehlversuche + 1 " +
                                "WHERE empfaenger_hash = ? AND fehlversuche < ? RETURNING fehlversuche",
                            z.empfaenger,
                            MAX_FEHLVERSUCHE,
                        ) { if (it.next()) it.getInt(1) else MAX_FEHLVERSUCHE }
                    fehler(HttpStatusCode.BadRequest, "code_falsch") {
                        put("kanal", kanal)
                        put("verbleibendeVersuche", MAX_FEHLVERSUCHE - n)
                    }
                }

                v.art == "registrierung" && kanal == SMS &&
                    c.abfrage("SELECT 1 FROM konto WHERE mobilnummer = ?", v.mobilnummer) { it.next() } -> {
                    c.aktualisiere("DELETE FROM vorgang WHERE id = ?", id)
                    fehler(HttpStatusCode.Conflict, "mobilnummer_vergeben")
                }

                else -> {
                    val spalte = if (kanal == EMAIL) "email_bestaetigt" else "sms_bestaetigt"
                    c.aktualisiere("UPDATE vorgang SET $spalte = true WHERE id = ?", id)
                    val emailOk = v.emailBestaetigt || kanal == EMAIL
                    val smsOk = v.smsBestaetigt || kanal == SMS
                    Resp(
                        HttpStatusCode.OK,
                        buildJsonObject {
                            put("emailBestaetigt", emailOk)
                            put("smsBestaetigt", smsOk)
                        },
                    )
                }
            }
        }
    }

    private class CodeZeile(
        val empfaenger: ByteArray,
        val codeHash: ByteArray,
        val erstellt: Instant,
        val fehlversuche: Int,
    )

    private fun codeUngueltig(
        kanal: String,
        grund: String,
    ): Resp =
        fehler(HttpStatusCode.Gone, "code_ungueltig") {
            put("kanal", kanal)
            put("grund", grund)
        }

    // ---------------------------------------------------------------- Abschluss

    suspend fun schliesseAb(
        vorgangText: String,
        body: JsonObject,
    ): Resp {
        val nbVersion = body.textOderNull("nutzungsbedingungenVersion")
        val dsVersion = body.textOderNull("datenschutzVersion")
        val id = parseUuid(vorgangText) ?: return NICHT_GEFUNDEN
        val zeit = jetzt()
        val ergebnis =
            ds.transaktion { c ->
                val v = c.ladeVorgang(id, zeit, sperren = true) ?: return@transaktion Ergebnis(NICHT_GEFUNDEN)
                when {
                    !(v.emailBestaetigt && v.smsBestaetigt) -> Ergebnis(fehler(HttpStatusCode.Conflict, "nicht_bestaetigt"))
                    v.art == "registrierung" -> abschlussRegistrierung(c, v, nbVersion, dsVersion, zeit)
                    else -> abschlussAnmeldung(c, v, zeit)
                }
            }
        if (ergebnis.danach != null && ergebnis.kontoId != null) imHintergrund(ergebnis.danach, ergebnis.kontoId)
        return ergebnis.resp
    }

    private fun abschlussRegistrierung(
        c: Connection,
        v: VorgangZeile,
        nbVersion: String?,
        dsVersion: String?,
        zeit: Instant,
    ): Ergebnis {
        if (!istAktuell(nbVersion, dsVersion)) return Ergebnis(veraltet())
        val token = krypto.neuesToken()
        val kontoId = UUID.randomUUID()
        val angelegt =
            c.aktualisiere(
                "INSERT INTO konto (id, vorname, nachname, email, mobilnummer, geraet_token_hash, angelegt_am, zustimmung_am, " +
                    "nutzungsbedingungen_version, datenschutz_version) VALUES (?,?,?,?,?,?,?,?,?,?) ON CONFLICT DO NOTHING",
                kontoId,
                v.vorname,
                v.nachname,
                v.email,
                v.mobilnummer,
                token.hash,
                zeit,
                zeit,
                nbVersion,
                dsVersion,
            )
        if (angelegt == 0) return Ergebnis(fehler(HttpStatusCode.Conflict, "konto_existiert"))
        c.aktualisiere("DELETE FROM vorgang WHERE id = ?", v.id)
        val konto =
            KontoZeile(kontoId, checkNotNull(v.vorname), checkNotNull(v.nachname), checkNotNull(v.email), checkNotNull(v.mobilnummer))
        return Ergebnis(Resp(HttpStatusCode.Created, bindung(token.text, konto)))
    }

    private fun abschlussAnmeldung(
        c: Connection,
        v: VorgangZeile,
        zeit: Instant,
    ): Ergebnis {
        val kontoId = v.kontoId ?: return Ergebnis(fehler(HttpStatusCode.Conflict, "nicht_bestaetigt"))
        // Serialisiert gleichzeitige Bindungen: das zuletzt gebundene Gerät gewinnt (REQ-019 K9).
        val alt =
            c.abfrage("SELECT geraet_token_hash FROM konto WHERE id = ? FOR UPDATE", kontoId) {
                if (it.next()) Pair(true, it.getBytes(1)) else Pair(false, null)
            }
        if (!alt.first) return Ergebnis(fehler(HttpStatusCode.Conflict, "nicht_bestaetigt"))
        val konto = c.kontoNachId(kontoId) ?: return Ergebnis(fehler(HttpStatusCode.Conflict, "nicht_bestaetigt"))
        val token = krypto.neuesToken()
        c.aktualisiere("UPDATE konto SET geraet_token_hash = ? WHERE id = ?", token.hash, kontoId)
        c.aktualisiere("DELETE FROM vorgang WHERE id = ?", v.id)
        val link = c.legeSperrlinkAn(kontoId, token.hash, zeit)
        return Ergebnis(
            Resp(HttpStatusCode.Created, bindung(token.text, konto)),
            Nachricht.NeueBindung(konto.email, link, altesGeraetGesperrt = alt.second != null),
            kontoId,
        )
    }

    private fun bindung(
        token: String,
        konto: KontoZeile,
    ): JsonObject =
        buildJsonObject {
            put("geraeteToken", token)
            put("konto", kontoJson(konto.vorname, konto.nachname, konto.email, konto.mobilnummer))
        }

    // ---------------------------------------------------------------- Gerät

    /** Sucht das Konto zum Token bei jeder Anfrage in der Datenbank (kein Cache, REQ-003 K13). */
    suspend fun geraetNachToken(token: String): GeraetPrincipal? {
        val hash = Krypto.tokenHash(token) ?: return null
        return ds.transaktion { c ->
            c.abfrage(
                "SELECT id, vorname, nachname, email, mobilnummer FROM konto WHERE geraet_token_hash = ?",
                hash,
            ) {
                if (it.next()) {
                    GeraetPrincipal(it.uuid("id"), hash, it.getString(2), it.getString(3), it.getString(4), it.getString(5))
                } else {
                    null
                }
            }
        }
    }

    fun konto(p: GeraetPrincipal): Resp = Resp(HttpStatusCode.OK, kontoJson(p.vorname, p.nachname, p.email, p.mobilnummer))

    /** Löst die Bindung, wenn das Token noch gilt. Mit [benachrichtigen] geht eine Sperr-Benachrichtigung raus. */
    suspend fun loeseBindung(
        p: GeraetPrincipal,
        benachrichtigen: Boolean,
    ): Resp {
        val gebunden =
            ds.transaktion { c ->
                c.aktualisiere(
                    "UPDATE konto SET geraet_token_hash = NULL WHERE id = ? AND geraet_token_hash = ?",
                    p.kontoId,
                    p.hash,
                ) == 1
            }
        if (!gebunden) return Resp(HttpStatusCode.Unauthorized)
        if (benachrichtigen) imHintergrund(Nachricht.GeraetGesperrt(p.email), p.kontoId)
        return Resp(HttpStatusCode.NoContent)
    }

    // ---------------------------------------------------------------- Sperr-Links

    suspend fun sperrlinkAnfordern(body: JsonObject): Resp {
        val email = body.text("email")
        Eingaben.pruefeEmail(email)?.let { return eingabeUngueltig(mapOf("email" to it)) }
        val emailN = Eingaben.normalisiereEmail(email)
        val hash = krypto.empfaenger(emailN)
        val zeit = jetzt()
        val link =
            try {
                ds.transaktion { c ->
                    c.reserviere(listOf(Empfaenger(EMAIL, hash)), zeit)
                    // Auch ohne Konto ist reserviert; nur der Link entfällt (REQ-003 K8, K15).
                    c.kontoNachEmail(emailN)?.let {
                        val gebunden =
                            c.abfrage("SELECT geraet_token_hash FROM konto WHERE id = ?", it.id) { rs ->
                                if (rs.next()) rs.getBytes(1) else null
                            }
                        Pair(it, c.legeSperrlinkAn(it.id, gebunden, zeit))
                    }
                }
            } catch (w: Warten) {
                return warten(w)
            }
        link?.let { (konto, url) -> imHintergrund(Nachricht.SperrLink(konto.email, url), konto.id) }
        return Resp(HttpStatusCode.Accepted, JsonObject(emptyMap()))
    }

    // ---------------------------------------------------------------- Hilfen mit Datenbank

    private fun kontoJson(
        vorname: String,
        nachname: String,
        email: String,
        mobilnummer: String,
    ): JsonObject =
        buildJsonObject {
            put("vorname", vorname)
            put("nachname", nachname)
            put("email", email)
            put("mobilnummer", mobilnummer)
        }

    private fun Connection.kontoNachEmail(email: String): KontoZeile? =
        abfrage("SELECT id, vorname, nachname, email, mobilnummer FROM konto WHERE email = ?", email) { it.konto() }

    private fun Connection.kontoNachId(id: UUID): KontoZeile? =
        abfrage("SELECT id, vorname, nachname, email, mobilnummer FROM konto WHERE id = ?", id) { it.konto() }

    private fun java.sql.ResultSet.konto(): KontoZeile? =
        if (next()) KontoZeile(uuid("id"), getString(2), getString(3), getString(4), getString(5)) else null

    private fun Connection.ladeVorgang(
        id: UUID,
        jetzt: Instant,
        sperren: Boolean = false,
    ): VorgangZeile? =
        abfrage(
            "SELECT id, art, konto_id, vorname, nachname, email, mobilnummer, email_bestaetigt, sms_bestaetigt " +
                "FROM vorgang WHERE id = ? AND erstellt_am >= ?" + if (sperren) " FOR UPDATE" else "",
            id,
            jetzt.minus(VORGANG_GUELTIG),
        ) {
            if (it.next()) {
                VorgangZeile(
                    it.uuid("id"),
                    it.getString("art"),
                    it.uuidOderNull("konto_id"),
                    it.getString("vorname"),
                    it.getString("nachname"),
                    it.getString("email"),
                    it.getString("mobilnummer"),
                    it.getBoolean("email_bestaetigt"),
                    it.getBoolean("sms_bestaetigt"),
                )
            } else {
                null
            }
        }

    private fun Connection.legeVorgangAn(
        id: UUID,
        art: String,
        kontoId: UUID?,
        vorname: String?,
        nachname: String?,
        email: String?,
        mobilnummer: String?,
        zeit: Instant,
    ) {
        aktualisiere(
            "INSERT INTO vorgang (id, art, konto_id, vorname, nachname, email, mobilnummer, " +
                "email_bestaetigt, sms_bestaetigt, erstellt_am) VALUES (?,?,?,?,?,?,?,false,false,?)",
            id,
            art,
            kontoId,
            vorname,
            nachname,
            email,
            mobilnummer,
            zeit,
        )
    }

    /** Ein gültiger Code je Empfänger: ein neuer ersetzt den alten und setzt den Zähler zurück (K16). */
    private fun Connection.setzeCode(
        empfaenger: ByteArray,
        vorgangId: UUID,
        kanal: String,
        codeHash: ByteArray,
        zeit: Instant,
    ) {
        aktualisiere(
            "INSERT INTO code (empfaenger_hash, vorgang_id, kanal, code_hash, erstellt_am, fehlversuche) VALUES (?,?,?,?,?,0) " +
                "ON CONFLICT (empfaenger_hash) DO UPDATE SET vorgang_id = EXCLUDED.vorgang_id, kanal = EXCLUDED.kanal, " +
                "code_hash = EXCLUDED.code_hash, erstellt_am = EXCLUDED.erstellt_am, fehlversuche = 0",
            empfaenger,
            vorgangId,
            kanal,
            codeHash,
            zeit,
        )
    }

    private fun Connection.legeSperrlinkAn(
        kontoId: UUID,
        geraetHash: ByteArray?,
        zeit: Instant,
    ): String {
        val token = krypto.neuesToken()
        aktualisiere(
            "INSERT INTO sperrlink (token_hash, konto_id, geraet_token_hash, erstellt_am) VALUES (?,?,?,?)",
            token.hash,
            kontoId,
            geraetHash,
            zeit,
        )
        return "https://${abh.oeffentlicheUrl}/sperren?t=${token.text}"
    }

    /**
     * Prüft die Versandgrenzen aller Empfänger unter Advisory-Lock (feste Reihenfolge gegen Verklemmungen) und
     * reserviert nur, wenn alle erlaubt sind (K17, K18, K31). Bei Warten nennt das Ergebnis den späteren Kanal.
     */
    private fun Connection.reserviere(
        empfaenger: List<Empfaenger>,
        jetzt: Instant,
    ) {
        empfaenger.map { schluessel(it.hash) }.distinct().sorted().forEach { key ->
            abfrage("SELECT pg_advisory_xact_lock(?)", key) { it.next() }
        }
        var spaetestes: Warten? = null
        empfaenger.forEach { e ->
            val bisher =
                abfrage(
                    "SELECT gesendet_am FROM versand WHERE empfaenger_hash = ? AND gesendet_am > ?",
                    e.hash,
                    jetzt.minus(VERSAND_FENSTER),
                ) { rs -> generateSequence { if (rs.next()) rs.instant("gesendet_am") else null }.toList() }
            val pruefung = pruefeVersand(bisher, jetzt)
            if (pruefung is Versandpruefung.Warten && (spaetestes == null || pruefung.bis.isAfter(spaetestes.bis))) {
                spaetestes = Warten(e.kanal, pruefung.grund, pruefung.bis)
            }
        }
        spaetestes?.let { throw it }
        empfaenger.forEach { aktualisiere("INSERT INTO versand (empfaenger_hash, gesendet_am) VALUES (?,?)", it.hash, jetzt) }
    }

    private fun schluessel(hash: ByteArray): Long = ByteBuffer.wrap(hash).long
}

/** Das per Token gefundene Konto samt Hash des Tokens. */
class GeraetPrincipal(
    val kontoId: UUID,
    val hash: ByteArray,
    val vorname: String,
    val nachname: String,
    val email: String,
    val mobilnummer: String,
)
