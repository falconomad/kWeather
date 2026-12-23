plugins {
    id("com.android.application")
}

// No other libraries in the app: everything is made with what Android itself offers.
android {
    namespace = "com.falconomad.kweather"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.falconomad.kweather"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // The app is in English for now.
    androidResources {
        localeFilters += "en"
    }
}

// Only for the tests, never part of the app. On a computer Android's own JSON classes are empty shells.
dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
}
