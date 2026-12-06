import org.gradle.api.GradleException
import java.util.Properties

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

val isReleaseTaskRequested = gradle.startParameter.taskNames.any {
    it.contains("release", ignoreCase = true)
}

if (isReleaseTaskRequested && !hasReleaseKeystore) {
    throw GradleException(
        "Missing android/key.properties for release build. Copy android/key.properties.example " +
            "to android/key.properties and configure your upload keystore. Release builds never " +
            "fall back to debug signing."
    )
}

android {
    namespace = "com.qareeblak.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.qareeblak.app"
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            val alias = keystoreProperties.getProperty("keyAlias")?.trim().orEmpty()
            val keyPass = keystoreProperties.getProperty("keyPassword")?.trim().orEmpty()
            val storePath = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
            val storePass = keystoreProperties.getProperty("storePassword")?.trim().orEmpty()

            if (alias.isEmpty() || keyPass.isEmpty() || storePath.isEmpty() || storePass.isEmpty()) {
                if (isReleaseTaskRequested) {
                    throw GradleException(
                        "Incomplete android/key.properties: keyAlias, keyPassword, storeFile, and " +
                            "storePassword are all required for release signing."
                    )
                }
            } else {
                val resolvedStoreFile = rootProject.file(storePath).let {
                    if (it.exists()) it else file(storePath)
                }
                if (isReleaseTaskRequested && !resolvedStoreFile.exists()) {
                    throw GradleException(
                        "Release keystore file not found at '$storePath' (checked relative to android/ and android/app/)."
                    )
                }
                create("release") {
                    keyAlias = alias
                    keyPassword = keyPass
                    storeFile = resolvedStoreFile
                    storePassword = storePass
                }
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            if (signingConfigs.findByName("release") != null) {
                signingConfig = signingConfigs.getByName("release")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
