import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Firebase is optional for local/offline startup. Apply the Google Services
// plugin only when a matching native configuration is present for the
// requested flavor. For `dev` builds (`com.quest.quest.dev`), skip the plugin
// if neither `src/dev/google-services.json` nor a matching client entry in
// `google-services.json` exists; Firebase-dependent features remain guarded
// at runtime.
val requestedTasks = gradle.startParameter.taskNames.joinToString(" ").lowercase()
val isDevTask = requestedTasks.contains("dev")
val rootGoogleServices = file("google-services.json")
val devGoogleServices = file("src/dev/google-services.json")
val hasDevClientInRoot = rootGoogleServices.isFile &&
    rootGoogleServices.readText().contains("\"com.quest.quest.dev\"")
val shouldApplyGoogleServices = if (isDevTask) {
    devGoogleServices.isFile || hasDevClientInRoot
} else {
    rootGoogleServices.isFile
}
if (shouldApplyGoogleServices) {
    apply(plugin = "com.google.gms.google-services")
}

android {
    namespace = "com.quest.quest"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.quest.quest"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Strip unused third-party plugin ABIs (e.g. x86_64/armeabi-v7a WebRTC & SQLite .so)
        // when building a single-ABI APK via --target-platform without --split-per-abi.
        val splitPerAbi = project.findProperty("split-per-abi")?.toString()?.toBoolean() == true
        val targetPlatformsProp = project.findProperty("target-platform")?.toString()
        if (!splitPerAbi && !targetPlatformsProp.isNullOrBlank()) {
            val abiMap = mapOf(
                "android-arm" to "armeabi-v7a",
                "android-arm64" to "arm64-v8a",
                "android-x86" to "x86",
                "android-x64" to "x86_64",
            )
            val requestedAbis = targetPlatformsProp
                .split(",")
                .mapNotNull { abiMap[it.trim()] }
            if (requestedAbis.isNotEmpty()) {
                ndk {
                    abiFilters.addAll(requestedAbis)
                }
            }
        }
    }

    packaging {
        jniLibs {
            // Compress native .so libraries inside the APK (cuts download/APK size ~40-50%).
            useLegacyPackaging = true
        }
    }

    flavorDimensions += "app"

    productFlavors {
        create("prod") {
            dimension = "app"
            applicationId = "com.quest.quest"
            manifestPlaceholders["appName"] = "Quest"
            manifestPlaceholders["authScheme"] = "io.supabase.quest"
            manifestPlaceholders["launchScheme"] = "quest"
        }
        create("dev") {
            dimension = "app"
            applicationId = "com.quest.quest.dev"
            versionNameSuffix = "-dev"
            manifestPlaceholders["appName"] = "Quest Dev"
            manifestPlaceholders["authScheme"] = "io.supabase.quest.dev"
            manifestPlaceholders["launchScheme"] = "quest-dev"
        }
    }

    val keystorePropertiesFile = rootProject.file("key.properties")
    val keystoreProperties = Properties()
    val hasReleaseKeystore = keystorePropertiesFile.isFile
    if (hasReleaseKeystore) {
        FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}
