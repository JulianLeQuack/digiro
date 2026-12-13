// Kotlin bleibt unter 2.4.30, solange CodeQL neuere Versionen nicht analysieren kann.
plugins {
    kotlin("jvm") version "2.4.21"
    kotlin("plugin.serialization") version "2.4.21"
    id("io.ktor.plugin") version "3.6.2"
    id("org.jlleitschuh.gradle.ktlint") version "15.0.1"
    id("org.jetbrains.kotlinx.kover") version "0.9.11"
}

group = "eu.digiro"
version = "0.1.0"

application {
    mainClass.set("eu.digiro.backend.MainKt")
}

kotlin {
    jvmToolchain(21)
    compilerOptions {
        allWarningsAsErrors.set(true)
    }
}

// Lockfiles für reproduzierbare Builds und den OSV-Scanner.
dependencyLocking {
    lockAllConfigurations()
}

val ktorVersion = "3.6.2"
val kotestVersion = "6.2.7"
val flywayVersion = "13.14.0"

dependencies {
    implementation("io.ktor:ktor-server-core:$ktorVersion")
    implementation("io.ktor:ktor-server-netty:$ktorVersion")
    implementation("io.ktor:ktor-server-content-negotiation:$ktorVersion")
    implementation("io.ktor:ktor-serialization-kotlinx-json:$ktorVersion")
    implementation("io.ktor:ktor-server-auth:$ktorVersion")
    implementation("ch.qos.logback:logback-classic:1.6.8")
    implementation("org.postgresql:postgresql:42.7.15")
    implementation("org.flywaydb:flyway-core:$flywayVersion")
    implementation("org.flywaydb:flyway-database-postgresql:$flywayVersion")
    implementation("org.eclipse.angus:angus-mail:2.0.5")

    testImplementation("io.ktor:ktor-server-test-host:$ktorVersion")
    testImplementation("io.kotest:kotest-runner-junit5:$kotestVersion")
    testImplementation("io.kotest:kotest-property:$kotestVersion")
    testImplementation(platform("io.zonky.test.postgres:embedded-postgres-binaries-bom:18.7.0"))
    testImplementation("io.zonky.test:embedded-postgres:2.2.3")
}

ktlint {
    version.set("1.8.0")
}

// ktlint bringt ein altes logback mit bekannten Schwachstellen mit; auf die Version des Backends anheben.
configurations.matching { it.name.startsWith("ktlint") }.configureEach {
    resolutionStrategy.eachDependency {
        if (requested.group == "ch.qos.logback") {
            useVersion("1.6.8")
            because("GHSA-25qh-j22f-pwp8 u. a. in logback 1.3.14")
        }
    }
}

tasks.withType<Test>().configureEach {
    useJUnitPlatform()
}

// Unit- und Eigenschaftstests: alles außer dem Paket "acceptance".
tasks.test {
    filter { excludeTestsMatching("eu.digiro.backend.acceptance.*") }
}

// Akzeptanztests: API-Szenarien aus den Specs gegen die echte Ktor-Anwendung.
tasks.register<Test>("acceptanceTest") {
    description = "Runs API acceptance tests."
    group = "verification"
    testClassesDirs =
        sourceSets.test
            .get()
            .output.classesDirs
    classpath = sourceSets.test.get().runtimeClasspath
    filter { includeTestsMatching("eu.digiro.backend.acceptance.*") }
}

kover {
    reports {
        filters {
            excludes {
                // reiner Einstiegspunkt ohne Logik
                classes("eu.digiro.backend.MainKt")
            }
        }
        verify {
            rule {
                minBound(80)
            }
        }
    }
}
