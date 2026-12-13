package eu.digiro.backend.acceptance

import eu.digiro.backend.module
import eu.digiro.backend.testhilfe.TestUmgebung
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.ktor.client.request.get
import io.ktor.http.HttpStatusCode
import io.ktor.server.testing.testApplication

// Akzeptanztests: API-Szenarien aus specs/features. Jeder Test nennt die REQ-ID, die er abdeckt.
class HealthAcceptanceTest :
    FunSpec({
        test("Betrieb: Dienst meldet sich als erreichbar") {
            testApplication {
                application { module(TestUmgebung().abh) }
                client.get("/health").status shouldBe HttpStatusCode.OK
            }
        }
    })
