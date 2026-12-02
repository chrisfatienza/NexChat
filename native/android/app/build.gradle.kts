import java.util.Properties
plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// NexChat production signing: supply secrets only on the build computer.
val nexchatSigning = Properties()
val nexchatSigningFile = rootProject.file("key.properties")
if (nexchatSigningFile.exists()) nexchatSigningFile.inputStream().use { nexchatSigning.load(it) }
android {
    namespace = "co.nexsights.nexchat"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // NexChat application ID.
        applicationId = "co.nexsights.nexchat"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(23, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "device"
    productFlavors {
      create("mobile") { dimension = "device" }
      create("tv") { dimension = "device"; applicationIdSuffix = ".tv" }
    }
    signingConfigs {
        if (nexchatSigningFile.exists()) {
            create("release") {
                keyAlias = nexchatSigning.getProperty("keyAlias")
                keyPassword = nexchatSigning.getProperty("keyPassword")
                storeFile = file(nexchatSigning.getProperty("storeFile"))
                storePassword = nexchatSigning.getProperty("storePassword")
            }
        }
    }
    buildTypes {
        release {
            // Release signing is supplied by the owner.
            // No debug-key fallback for release packages.
            signingConfig = if (nexchatSigningFile.exists()) signingConfigs.getByName("release") else null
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
