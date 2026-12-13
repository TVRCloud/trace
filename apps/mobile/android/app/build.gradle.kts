import java.util.Properties

plugins {
    id("com.android.application")
    id("com.google.devtools.ksp")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing from android/key.properties (gitignored, see docs/release.md).
// Without it, release builds fail unless ALLOW_DEBUG_SIGNED_RELEASE=1.
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

// The Firebase project's PUBLIC values for push (ADR 0038), committed in android/firebase.properties. Empty values (the
// default) mean push is not set up in this build: no Firebase start, no crash, the Settings rows say so. No
// google-services plugin and no Analytics: FirebaseApp is started by hand in Kotlin from these (`push/PushConfig.kt`).
val firebaseProps = Properties().apply {
    val f = rootProject.file("firebase.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
fun firebaseValue(key: String): String =
    (firebaseProps.getProperty(key) ?: "").trim().replace("\\", "").replace("\"", "")

android {
    namespace = "com.trace.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The id Android and Google know the app by. The Kotlin package and `namespace` stay `com.trace.app` (code only).
        applicationId = "app.tracemoney.android"
        // Android 8.0+: NotificationListenerService.requestRebind, java.time,
        // Keystore AES-GCM.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        buildConfigField("String", "FIREBASE_PROJECT_ID", "\"${firebaseValue("projectId")}\"")
        buildConfigField("String", "FIREBASE_APPLICATION_ID", "\"${firebaseValue("applicationId")}\"")
        buildConfigField("String", "FIREBASE_SENDER_ID", "\"${firebaseValue("gcmSenderId")}\"")
        buildConfigField("String", "FIREBASE_API_KEY", "\"${firebaseValue("apiKey")}\"")
    }

    buildFeatures {
        buildConfig = true
    }

    signingConfigs {
        if (keyProps.isNotEmpty()) {
            create("release") {
                storeFile = file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Updates only install over an app signed with the same key, so
            // switching keys once means uninstalling the old build.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            // R8 shrinks and renames the Kotlin side and drops unused resources.
            // Rules for libraries that need them live in proguard-rules.pro.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    // The release build is arm64 only: leave out the native libraries other phone types would use (Sentry ships them).
    // Debug builds keep them so an x86_64 emulator still runs.
    if (gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }) {
        packaging {
            jniLibs {
                excludes += listOf("lib/x86_64/**", "lib/x86/**", "lib/armeabi-v7a/**")
            }
        }
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
    }
}

// A Play upload must be signed with the real upload key, never the debug key.
gradle.taskGraph.whenReady {
    val release = hasTask(":app:bundleRelease") || hasTask(":app:assembleRelease")
    if (release && keyProps.isEmpty() && System.getenv("ALLOW_DEBUG_SIGNED_RELEASE") != "1") {
        throw GradleException(
            "android/key.properties is missing: refusing to build a release with the debug key, which never updates over a real release " +
                "(see docs/release.md). For a throwaway local build set ALLOW_DEBUG_SIGNED_RELEASE=1.",
        )
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    val room = "2.8.5"
    implementation("androidx.room:room-runtime:$room")
    implementation("androidx.room:room-ktx:$room")
    ksp("androidx.room:room-compiler:$room")
    implementation("com.trace:sms-parser")
    implementation("androidx.work:work-runtime-ktx:2.12.0")
    implementation("androidx.security:security-crypto:1.1.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    // Push (ADR 0038): FCM only. No Analytics, no google-services plugin. play-services-base is for the Play services
    // check (firebase-messaging pulls it in at run time only).
    implementation("com.google.firebase:firebase-messaging:26.0.3")
    implementation("com.google.android.gms:play-services-base:18.9.0")

    testImplementation("junit:junit:4.13.2")
    // Android's org.json is a stub on the JVM; use the real one in unit tests.
    testImplementation("org.json:json:20260814")
}

flutter {
    source = "../.."
}
