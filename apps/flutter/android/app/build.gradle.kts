plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.chengyu.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.chengyu.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // 最低 Android 10（API 29）：存储只需 MediaStore，通知渠道（26+）天然存在。
        // 显式写死，将来 Flutter 抬高下限时会直接构建报错，而不是静默丢掉设备。
        minSdk = 29
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    sourceSets {
        getByName("main") {
            // ffmpeg 产物统一放在 third_party/ffmpeg，构建时由 CI 生成
            jniLibs.srcDirs("../../third_party/ffmpeg/jniLibs")
        }
    }

    packaging {
        jniLibs {
            // libffmpeg.so 实际是可执行文件；必须解压到 nativeLibraryDir 才能 exec
            useLegacyPackaging = true
        }
    }

    signingConfigs {
        getByName("debug") {
            // 仓库内的固定调试 key：本地与 CI 签名一致，release 包才能直接覆盖安装。
            // 只用于侧载，不用于应用商店；`debug.keystore` 由 .gitignore 单独放行。
            storeFile = file("debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }

    buildTypes {
        release {
            // 侧载 release 沿用固定调试签名，避免每次 CI 生成新 key 导致覆盖安装失败。
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // 视频播放器自建 Android Media3 控制层：ExoPlayer / DASH 清单 / 画面滤镜。
    // 版本与 video_player_android 使用的 Media3 保持一致，避免重复打包。
    val media3Version = "1.9.2"
    implementation("androidx.media3:media3-exoplayer:${media3Version}")
    implementation("androidx.media3:media3-exoplayer-dash:${media3Version}")
    implementation("androidx.media3:media3-exoplayer-hls:${media3Version}")
    implementation("androidx.media3:media3-effect:${media3Version}")
    // 原生纯逻辑 JVM 单测；只进测试配置，不打进 APK。
    testImplementation("junit:junit:4.13.2")
}

flutter {
    source = "../.."
}
