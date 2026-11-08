import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

val captainKeystoreProperties = Properties()
val captainKeystorePropertiesFile = rootProject.file("captain-key.properties")
if (captainKeystorePropertiesFile.exists()) {
    captainKeystoreProperties.load(FileInputStream(captainKeystorePropertiesFile))
}

android {
    namespace = "com.alghaith.app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
        // كابتن الغيث تطبيق مستقل على المتجر بمفتاح رفع خاص به.
        if (captainKeystorePropertiesFile.exists()) {
            create("captainRelease") {
                keyAlias = captainKeystoreProperties["keyAlias"] as String?
                keyPassword = captainKeystoreProperties["keyPassword"] as String?
                storeFile = captainKeystoreProperties["storeFile"]?.let { rootProject.file(it) }
                storePassword = captainKeystoreProperties["storePassword"] as String?
            }
        }
    }

    defaultConfig {
        applicationId = "com.alghaith.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // تطبيقان من نفس الكود: الغيث (الزبائن) وكابتن الغيث (السائقون والمندوبون).
    //   flutter build appbundle --flavor alghaith -t lib/main.dart
    //   flutter build appbundle --flavor captain -t lib/main_captain.dart
    flavorDimensions += "app"
    productFlavors {
        create("alghaith") {
            dimension = "app"
            applicationId = "com.alghaith.app"
            resValue("string", "app_name", "الغيث")
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
        create("captain") {
            dimension = "app"
            applicationId = "com.alghaith.captain"
            resValue("string", "app_name", "كابتن الغيث")
            signingConfig = if (captainKeystorePropertiesFile.exists()) {
                signingConfigs.getByName("captainRelease")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }

    buildTypes {
        release {
            // التوقيع يُحدَّد لكل تطبيق في productFlavors أعلاه.
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }

    packaging {
        jniLibs {
            // LiveKit + WebRTC both ship libnoise.so — pick one copy at merge time.
            pickFirsts += listOf("**/libnoise.so")
        }
    }
}

configurations.all {
    resolutionStrategy.eachDependency {
        if (requested.group == "androidx.browser" && requested.name == "browser") {
            useVersion("1.8.0")
        }
        if (requested.group == "androidx.core" && requested.name == "core-ktx") {
            useVersion("1.13.1")
        }
        if (requested.group == "androidx.core" && requested.name == "core") {
            useVersion("1.13.1")
        }
    }
}

flutter {
    source = "../.."
}

if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // مطلوب للوصول إلى FirebaseMessagingService من الكود الأصلي (FcmMessagingService).
    implementation("com.google.firebase:firebase-messaging")
}
