plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.clothify"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.example.clothify"
        minSdk = 24
        targetSdk = 33
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
    
    // Fix AR Flutter Plugin issues
    configurations.implementation {
        exclude(group = "com.google.ar", module = "core")
    }
    
    // Fix conflicts in libraries
    configurations.all {
        resolutionStrategy.force("com.google.ar:core:1.36.0")
    }
    
    // Add packaging options to resolve conflicts
    packagingOptions {
        resources {
            excludes += listOf(
                "META-INF/services/javax.annotation.processing.Processor",
                "META-INF/*.kotlin_module"
            )
            pickFirsts += listOf(
                "META-INF/proguard/androidx-annotations.pro"
            )
        }
    }
    
    lintOptions {
        disable += listOf("MissingApplicationIcon", "Deprecated", "ObsoleteSdkInt")
    }
}

dependencies {
    // Update AR Core dependency
    implementation("com.google.ar:core:1.36.0")
}

flutter {
    source = "../.."
}

// This is needed to allow Gradle to access the Flutter project cache
allprojects {
    repositories {
        google()
        mavenCentral()
    }
}