import java.io.FileInputStream
import java.io.InputStreamReader
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: read from android/key.properties (ignored by Git).
// On CI the workflow writes that file from the repository secrets.
// If it is missing, release builds fall back to the debug key, with a
// warning (decision 08, 2026-12-06): such an APK is for testing only.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    // UTF-8, so a password with non-ASCII letters reads back as written.
    InputStreamReader(FileInputStream(keystorePropertiesFile), Charsets.UTF_8).use {
        keystoreProperties.load(it)
    }
} else if (gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }) {
    // `flutter build` runs Gradle with -q, which hides logger.warn: QUIET
    // is the one level that is always shown.
    logger.quiet(
        "\nWARNING: android/key.properties is missing, so this release " +
            "build is signed with the DEBUG key. Do not hand this APK out: " +
            "it cannot be installed over the real app. Real release APKs " +
            "come from the iso-abdo/LudoRank CI.\n",
    )
}

android {
    namespace = "com.ludorank.ludo_rank"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Fixed for good (decision 08, 2026-12-02): changing it makes a new app.
        applicationId = "com.ludorank.ludo_rank"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
