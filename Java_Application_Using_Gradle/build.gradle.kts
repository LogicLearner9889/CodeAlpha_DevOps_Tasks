plugins {
    application
    jacoco
}

group = "com.devops"
// CI passes -PappVersion=1.2.3 (derived from the git tag); local builds default to a snapshot.
version = providers.gradleProperty("appVersion").getOrElse("1.0.0-SNAPSHOT")

java {
    toolchain { languageVersion.set(JavaLanguageVersion.of(17)) }
}

repositories {
    mavenCentral()
}

dependencies {
    // BOMs keep related artifacts on one consistent version.
    implementation(platform(libs.jackson.bom))
    implementation(libs.jackson.databind)
    implementation(libs.slf4j.api)
    runtimeOnly(libs.logback.classic)

    testImplementation(platform(libs.junit.bom))
    testImplementation(libs.junit.jupiter)
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
    testImplementation(libs.assertj.core)
}

application {
    mainClass.set("com.devops.taskapi.Main")
    applicationDefaultJvmArgs = listOf("-XX:MaxRAMPercentage=75", "-Dfile.encoding=UTF-8")
}

tasks.withType<JavaCompile>().configureEach {
    options.encoding = "UTF-8"
    options.release.set(17)
    options.compilerArgs.addAll(listOf("-Xlint:all", "-parameters"))
}

// Stamp the build version into app.properties so /health can report it.
tasks.processResources {
    inputs.property("appVersion", project.version.toString())
    filesMatching("app.properties") {
        expand("version" to project.version.toString())
    }
}

tasks.jar {
    manifest {
        attributes(
            "Implementation-Title" to project.name,
            "Implementation-Version" to project.version.toString()
        )
    }
}

tasks.test {
    useJUnitPlatform()
    testLogging {
        events("passed", "skipped", "failed")
        exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL
    }
    finalizedBy(tasks.jacocoTestReport)
}

tasks.jacocoTestReport {
    dependsOn(tasks.test)
    reports {
        xml.required.set(true)
        html.required.set(true)
    }
}

// Quality gate: the build fails if instruction coverage drops below 75%.
tasks.jacocoTestCoverageVerification {
    dependsOn(tasks.jacocoTestReport)
    violationRules {
        rule { limit { minimum = "0.75".toBigDecimal() } }
    }
}

tasks.check { dependsOn(tasks.jacocoTestCoverageVerification) }

// Handy for CI scripts: gradle -q printVersion
val projectVersion = project.version.toString()
tasks.register("printVersion") {
    group = "help"
    description = "Prints the project version."
    doLast { println(projectVersion) }
}
