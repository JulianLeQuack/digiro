package eu.digiro.backend.testhilfe

import ch.qos.logback.classic.Logger
import ch.qos.logback.classic.spi.ILoggingEvent
import ch.qos.logback.classic.spi.ThrowableProxy
import ch.qos.logback.core.AppenderBase
import org.slf4j.LoggerFactory
import java.util.concurrent.CopyOnWriteArrayList

/** Fängt alle Log-Ereignisse ab (Wurzel-Logger), um Art. 13 und "Fehler geloggt" zu prüfen. */
class LogErfasser : AutoCloseable {
    val ereignisse = CopyOnWriteArrayList<ILoggingEvent>()

    private val wurzel = LoggerFactory.getLogger(Logger.ROOT_LOGGER_NAME) as Logger
    private val appender =
        object : AppenderBase<ILoggingEvent>() {
            override fun append(e: ILoggingEvent) {
                ereignisse += e
            }
        }

    init {
        appender.context = wurzel.loggerContext
        appender.start()
        wurzel.addAppender(appender)
    }

    /** Alles, was ein Ereignis an Text enthält: Meldung, Ausnahmekette, Kontextwerte. */
    fun texte(): List<String> =
        ereignisse.map { e ->
            val ausnahme = (e.throwableProxy as? ThrowableProxy)?.throwable
            buildString {
                append(e.formattedMessage)
                append(' ').append(e.mdcPropertyMap)
                generateSequence(ausnahme) { it.cause }.forEach { append(' ').append(it.message) }
                e.argumentArray?.forEach { append(' ').append(it) }
            }
        }

    fun fehlerOderWarnungen(): List<ILoggingEvent> = ereignisse.filter { it.level.isGreaterOrEqual(ch.qos.logback.classic.Level.WARN) }

    override fun close() {
        wurzel.detachAppender(appender)
        appender.stop()
    }
}
