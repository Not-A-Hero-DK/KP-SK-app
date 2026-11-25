import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val uploadKeyFile = rootProject.file("key.properties")
val uploadKey = Properties()
if (uploadKeyFile.isFile) {
    uploadKeyFile.inputStream().use { uploadKey.load(it) }
}
val ciUploadKey = providers.environmentVariable("KP_ANDROID_KEYSTORE").orNull

android {
    namespace = "com.example.kp_sk_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = providers.environmentVariable("KP_ANDROID_APPLICATION_ID")
            .getOrElse("com.example.kp_sk_app")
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

    if (ciUploadKey != null || uploadKeyFile.isFile) {
        val uploadSigning = signingConfigs.create("upload") {
            if (ciUploadKey != null) {
                storeFile = rootProject.file(ciUploadKey)
                storePassword = providers.environmentVariable("ANDROID_UPLOAD_STORE_PASSWORD").get()
                keyAlias = providers.environmentVariable("ANDROID_UPLOAD_KEY_ALIAS").get()
                keyPassword = providers.environmentVariable("ANDROID_UPLOAD_KEY_PASSWORD").get()
            } else {
                storeFile = rootProject.file(uploadKey.getProperty("storeFile"))
                storePassword = uploadKey.getProperty("storePassword")
                keyAlias = uploadKey.getProperty("keyAlias")
                keyPassword = uploadKey.getProperty("keyPassword")
            }
        }
        buildTypes.named("release") {
            signingConfig = uploadSigning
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
