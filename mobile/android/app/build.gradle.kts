import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// https://docs.flutter.dev/deployment/android#sign-the-app
val signingFile = rootProject.file("key.properties")
val signingProperties = Properties()
if (signingFile.isFile) signingFile.inputStream().use(signingProperties::load)

fun signingValue(property: String, variable: String): String? =
    providers.environmentVariable(variable).orNull?.takeIf { it.isNotBlank() }
        ?: signingProperties.getProperty(property)?.takeIf { it.isNotBlank() }

val releaseValues = mapOf(
    "storeFile" to signingValue("storeFile", "ANDROID_KEYSTORE_PATH"),
    "storePassword" to signingValue("storePassword", "ANDROID_KEYSTORE_PASSWORD"),
    "keyAlias" to signingValue("keyAlias", "ANDROID_KEY_ALIAS"),
    "keyPassword" to signingValue("keyPassword", "ANDROID_KEY_PASSWORD"),
)

android {
    namespace = "uz.onlinedars.student"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "uz.onlinedars.student"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (releaseValues.values.all { it != null }) {
        signingConfigs.create("release") {
            storeFile = rootProject.file(releaseValues.getValue("storeFile")!!)
            storePassword = releaseValues.getValue("storePassword")
            keyAlias = releaseValues.getValue("keyAlias")
            keyPassword = releaseValues.getValue("keyPassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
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
