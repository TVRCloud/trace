plugins {
    kotlin("jvm") version "2.4.21"
}

group = "com.trace"
version = "1.0.0"

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    // The golden file is read with a real JSON parser (Android's own org.json is a stub on the JVM).
    testImplementation("org.json:json:20260814")
}

tasks.test {
    // A different GOLDEN_ONLY must rerun the test.
    inputs.property("goldenOnly", System.getenv("GOLDEN_ONLY") ?: "")
    inputs.property("goldenShow", System.getenv("GOLDEN_SHOW") ?: "")
    // The golden file lives with the TypeScript parser it is made from.
    systemProperty("golden.file", file("../sms-parser/golden/parse-golden.json").absolutePath)
    testLogging {
        events("failed")
        exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL
        showStandardStreams = true
    }
}
