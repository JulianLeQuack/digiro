package eu.digiro.backend

import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import kotlin.system.exitProcess

private const val DEFAULT_PORT = 8080

// Nur der Einstiegspunkt; die Logik steckt in Application.module und ist getestet.
fun main() {
    val abh =
        try {
            Konfiguration.ausUmgebung()
        } catch (e: IllegalStateException) {
            System.err.println("Konfiguration unvollständig: ${e.message}")
            exitProcess(1)
        }
    val port = System.getenv("PORT")?.toIntOrNull() ?: DEFAULT_PORT
    embeddedServer(Netty, port = port) { module(abh) }.start(wait = true)
}
