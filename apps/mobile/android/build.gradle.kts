allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Only this app's JVM unit tests run under `testDebugUnitTest`. Flutter SDK /
// pub plugin modules ship their own Android unit tests (e.g. integration_test's
// Mockito tests), which are not ours to run and currently fail on the JBR 21
// bundled with Android Studio.
subprojects {
    if (name != "app") {
        tasks.withType<Test>().configureEach { enabled = false }
    }
}
