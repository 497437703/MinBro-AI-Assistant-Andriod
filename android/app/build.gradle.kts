plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "cn.wumin.clock"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "cn.wumin.clock"
        minSdk = 24
        targetSdk = 28
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        ndk {
            abiFilters.clear()
            abiFilters.addAll(listOf("armeabi-v7a", "arm64-v8a"))
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
            // 16 KB ELF ALIGN on sherpa/onnxruntime SIGSEGVs the 8.1 4 KB linker.
            excludes += listOf(
                "**/libonnxruntime.so",
                "**/libonnxruntime4j_jni.so",
                "**/libsherpa-onnx-jni.so",
                "**/libsherpa-onnx-c-api.so",
                "**/libsherpa-onnx-cxx-api.so",
            )
        }
    }

    lint {
        // Sideload kiosk on API 27; Play target-SDK floor does not apply.
        disable += setOf("ExpiredTargetSdkVersion")
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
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
    // AppCompat theme required by FlutterFragmentActivity.
    implementation("androidx.appcompat:appcompat:1.6.1")
    // Do not package sherpa-onnx.aar. Its 16 KB-aligned JNI SIGSEGVs on
    // Android 8.1 (4 KB pages). Wake uses SpeechRecognizer only.
}
