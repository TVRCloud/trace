pluginManagement {
    repositories {
        gradlePluginPortal()
        mavenCentral()
    }
}

dependencyResolutionManagement {
    repositories {
        mavenCentral()
    }
}

// Included in the Android app's build (apps/mobile/android/settings.gradle.kts) as com.trace:sms-parser.
rootProject.name = "sms-parser"
