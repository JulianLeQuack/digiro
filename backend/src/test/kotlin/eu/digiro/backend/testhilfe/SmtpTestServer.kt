package eu.digiro.backend.testhilfe

import jakarta.mail.Session
import jakarta.mail.internet.MimeMessage
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.ServerSocket
import java.net.Socket
import java.util.Properties
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.concurrent.thread

/** Eine über SMTP angekommene Nachricht. */
data class SmtpEingang(
    val von: String,
    val an: List<String>,
    val betreff: String,
    val text: String,
    val roh: String,
)

/**
 * Minimaler SMTP-Server für Vertragstests (ADR 0004): nur EHLO, AUTH PLAIN/LOGIN, MAIL, RCPT, DATA, QUIT.
 * Bietet absichtlich kein STARTTLS an; deshalb gehört er nur zu Tests mit `tlsPflicht = false` und zu dem
 * Test, der belegt, dass `tlsPflicht = true` dagegen scheitert.
 */
class SmtpTestServer : AutoCloseable {
    enum class Modus { NORMAL, ABLEHNEN, SCHWEIGEN }

    @Volatile var modus: Modus = Modus.NORMAL
    val eingegangen = CopyOnWriteArrayList<SmtpEingang>()

    /** Alles, was Clients im Klartext geschickt haben (um zu belegen, dass bei TLS-Pflicht nichts ankommt). */
    val klartext = CopyOnWriteArrayList<String>()

    private val server = ServerSocket(0)
    val port: Int get() = server.localPort

    private val annehmer =
        thread(isDaemon = true, name = "smtp-test-server") {
            while (!server.isClosed) {
                val socket = runCatching { server.accept() }.getOrNull() ?: break
                thread(isDaemon = true) { runCatching { bediene(socket) } }
            }
        }

    private fun bediene(socket: Socket) {
        socket.use {
            if (modus == Modus.SCHWEIGEN) {
                Thread.sleep(10_000)
                return
            }
            val ein = BufferedReader(InputStreamReader(socket.getInputStream(), Charsets.ISO_8859_1))
            val aus = socket.getOutputStream()

            fun sag(zeile: String) {
                aus.write((zeile + "\r\n").toByteArray(Charsets.ISO_8859_1))
                aus.flush()
            }
            sag("220 localhost ESMTP test")
            var von = ""
            val an = mutableListOf<String>()
            while (true) {
                val zeile = ein.readLine() ?: return
                klartext += zeile
                val befehl = zeile.uppercase()
                when {
                    befehl.startsWith("EHLO") || befehl.startsWith("HELO") -> {
                        sag("250-localhost\r\n250-AUTH PLAIN LOGIN\r\n250 8BITMIME")
                    }

                    befehl.startsWith("AUTH PLAIN") -> {
                        sag("235 ok")
                    }

                    befehl.startsWith("AUTH LOGIN") -> {
                        sag("334 VXNlcm5hbWU6")
                        klartext += ein.readLine() ?: return
                        sag("334 UGFzc3dvcmQ6")
                        klartext += ein.readLine() ?: return
                        sag("235 ok")
                    }

                    befehl.startsWith("MAIL FROM") -> {
                        von = zeile.substringAfter('<').substringBefore('>')
                        an.clear()
                        sag("250 ok")
                    }

                    befehl.startsWith("RCPT TO") -> {
                        if (modus == Modus.ABLEHNEN) {
                            sag("550 abgelehnt")
                        } else {
                            an += zeile.substringAfter('<').substringBefore('>')
                            sag("250 ok")
                        }
                    }

                    befehl == "DATA" -> {
                        sag("354 los")
                        val roh = StringBuilder()
                        while (true) {
                            val d = ein.readLine() ?: return
                            if (d == ".") break
                            roh.append(if (d.startsWith("..")) d.substring(1) else d).append("\r\n")
                        }
                        val msg = MimeMessage(Session.getInstance(Properties()), roh.toString().byteInputStream(Charsets.ISO_8859_1))
                        eingegangen += SmtpEingang(von, an.toList(), msg.subject ?: "", msg.content.toString(), roh.toString())
                        sag("250 angenommen")
                    }

                    befehl == "QUIT" -> {
                        sag("221 tschuess")
                        return
                    }

                    befehl == "RSET" || befehl == "NOOP" -> {
                        sag("250 ok")
                    }

                    befehl.startsWith("STARTTLS") -> {
                        sag("502 nicht unterstuetzt")
                    }

                    else -> {
                        sag("500 unbekannt")
                    }
                }
            }
        }
    }

    override fun close() {
        server.close()
        annehmer.interrupt()
    }
}
