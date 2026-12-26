import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

if (file("google-services.json").exists()) apply(plugin = "com.google.gms.google-services")

fun envValue(name: String, trim: Boolean = true): String? {
    val value = System.getenv(name) ?: return null
    val normalized = if (trim) value.trim() else value
    return normalized.takeIf { it.isNotEmpty() }
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

fun propertyValue(name: String, trim: Boolean = true): String? {
    val value = keystoreProperties.getProperty(name) ?: return null
    val normalized = if (trim) value.trim() else value
    return normalized.takeIf { it.isNotEmpty() }
}

val releaseStoreFile = propertyValue("storeFile") ?: envValue("CM_KEYSTORE_PATH")
val releaseStorePassword = propertyValue("storePassword", trim = false)
    ?: envValue("CM_KEYSTORE_PASSWORD", trim = false)
val releaseKeyAlias = propertyValue("keyAlias") ?: envValue("CM_KEY_ALIAS")
val releaseKeyPassword = propertyValue("keyPassword", trim = false)
    ?: envValue("CM_KEY_PASSWORD", trim = false)
val hasReleaseSigning = listOf(
    releaseStoreFile,
    releaseStorePassword,
    releaseKeyAlias,
    releaseKeyPassword,
).all { it != null }

android {
    namespace = "dev.blasto.pulse_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.blasto.pulse_mobile"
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

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }
    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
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

dependencies {
    implementation("androidx.car.app:app:1.7.0")
    implementation("androidx.car.app:app-projected:1.7.0")
    implementation("androidx.browser:browser:1.8.0")
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
}
