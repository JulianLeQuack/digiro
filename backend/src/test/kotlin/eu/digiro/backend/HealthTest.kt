package eu.digiro.backend

import eu.digiro.backend.testhilfe.TestUmgebung
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.shouldBe
import io.kotest.property.Arb
import io.kotest.property.arbitrary.Codepoint
import io.kotest.property.arbitrary.printableAscii
import io.kotest.property.arbitrary.string
import io.kotest.property.checkAll
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.bodyAsText
import io.ktor.http.HttpStatusCode
import io.ktor.server.testing.testApplication

class HealthTest :
    FunSpec({
        test("Health-Endpunkt antwortet mit ok") {
            testApplication {
                application { module(TestUmgebung().abh) }
                val response = client.get("/health")
                response.status shouldBe HttpStatusCode.OK
                response.bodyAsText() shouldBe """{"status":"ok"}"""
            }
        }

        test("Health-Endpunkt bleibt bei beliebigen Request-IDs stabil (Eigenschaft)") {
            testApplication {
                application { module(TestUmgebung().abh) }
                checkAll(
                    50,
                    Arb.string(
                        0..64,
                        io.kotest.property.arbitrary.Codepoint
                            .printableAscii(),
                    ),
                ) { id ->
                    client.get("/health") { header("X-Request-Id", id) }.status shouldBe HttpStatusCode.OK
                }
            }
        }
    })
